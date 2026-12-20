use serde::Deserialize;
use std::collections::{BTreeMap, HashMap};
use std::env;
use std::ffi::CString;
use std::fs;
use std::io::Read;
use std::os::unix::io::AsRawFd;
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::{self, Command};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};

const LOCK_FILE: &str = "/tmp/hypr_workspace_autocollapse.lock";
const DEBOUNCE_MS: u64 = 150;
const COOLDOWN_MS: u64 = 80;

#[derive(Deserialize)]
struct HyprWorkspaceRef {
    id: i64,
}

#[derive(Deserialize)]
struct HyprClient {
    address: String,
    workspace: HyprWorkspaceRef,
}

#[derive(Deserialize)]
struct ActiveWorkspace {
    id: i64,
}

fn acquire_single_instance_lock() -> Option<i32> {
    let c_path = CString::new(LOCK_FILE).ok()?;
    let fd = unsafe {
        libc::open(
            c_path.as_ptr(),
            libc::O_CREAT | libc::O_RDWR | libc::O_CLOEXEC,
            0o600,
        )
    };
    if fd < 0 {
        return None;
    }
    let res = unsafe { libc::flock(fd, libc::LOCK_EX | libc::LOCK_NB) };
    if res != 0 {
        unsafe { libc::close(fd) };
        return None;
    }
    Some(fd)
}

fn find_socket2() -> Option<PathBuf> {
    let runtime_dir = env::var("XDG_RUNTIME_DIR")
        .unwrap_or_else(|_| format!("/run/user/{}", unsafe { libc::geteuid() }));
    let hypr_dir = PathBuf::from(runtime_dir).join("hypr");
    if let Ok(sig) = env::var("HYPRLAND_INSTANCE_SIGNATURE") {
        let candidate = hypr_dir.join(sig).join(".socket2.sock");
        if candidate.exists() {
            return Some(candidate);
        }
    }
    let entries = fs::read_dir(&hypr_dir).ok()?;
    for entry in entries.flatten() {
        let name = entry.file_name();
        let name_str = name.to_string_lossy();
        if name_str.contains('_') {
            let candidate = entry.path().join(".socket2.sock");
            if candidate.exists() {
                return Some(candidate);
            }
        }
    }
    None
}

fn run_hyprctl_json<T: serde::de::DeserializeOwned>(args: &[&str]) -> Option<T> {
    let out = Command::new("hyprctl").args(args).output().ok()?;
    if !out.status.success() {
        return None;
    }
    serde_json::from_slice(&out.stdout).ok()
}

fn consolidate_workspaces() {
    let clients: Vec<HyprClient> = match run_hyprctl_json(&["clients", "-j"]) {
        Some(c) => c,
        None => return,
    };

    let mut grouped: BTreeMap<i64, Vec<String>> = BTreeMap::new();
    for client in clients {
        if client.workspace.id > 0 && !client.address.is_empty() {
            grouped
                .entry(client.workspace.id)
                .or_default()
                .push(client.address);
        }
    }

    if grouped.is_empty() {
        return;
    }

    let occupied: Vec<i64> = grouped.keys().copied().collect();
    let has_gaps = occupied
        .iter()
        .enumerate()
        .any(|(idx, &wid)| wid != (idx as i64) + 1);
    if !has_gaps {
        return;
    }

    let mapping: HashMap<i64, i64> = occupied
        .iter()
        .enumerate()
        .map(|(idx, &wid)| (wid, (idx as i64) + 1))
        .collect();

    let active_ws: Option<ActiveWorkspace> = run_hyprctl_json(&["activeworkspace", "-j"]);

    let mut batch = Vec::new();
    for (old_ws, addrs) in &grouped {
        let target_ws = mapping[old_ws];
        if target_ws != *old_ws {
            for addr in addrs {
                batch.push(format!(
                    "dispatch movetoworkspacesilent {},address:{}",
                    target_ws, addr
                ));
            }
        }
    }

    if let Some(active) = active_ws {
        if let Some(&target_active) = mapping.get(&active.id) {
            if target_active != active.id {
                batch.push(format!("dispatch workspace {}", target_active));
            }
        }
    }

    if !batch.is_empty() {
        let _ = Command::new("hyprctl")
            .args(["--batch", &batch.join(" ; ")])
            .output();
    }
}

fn wait_for_hyprland(running: &AtomicBool) {
    for _ in 0..30 {
        if !running.load(Ordering::Relaxed) {
            return;
        }
        if let Ok(out) = Command::new("hyprctl").args(["workspaces", "-j"]).output() {
            if out.status.success() {
                return;
            }
        }
        thread::sleep(Duration::from_millis(250));
    }
}

fn drain_socket(stream: &mut UnixStream, leftover: &mut String) {
    if stream.set_nonblocking(true).is_err() {
        return;
    }
    let mut buf = [0u8; 4096];
    loop {
        match stream.read(&mut buf) {
            Ok(0) => break,
            Ok(_) => continue,
            Err(_) => break,
        }
    }
    leftover.clear();
    let _ = stream.set_nonblocking(false);
}

fn is_relevant_event(line: &str) -> bool {
    line.starts_with("closewindow>>")
        || line.starts_with("movewindow>>")
        || line.starts_with("destroyworkspace>>")
}

fn main() {
    let _lock_fd = match acquire_single_instance_lock() {
        Some(fd) => fd,
        None => process::exit(0),
    };

    let running = Arc::new(AtomicBool::new(true));
    {
        let r = Arc::clone(&running);
        let _ = ctrlc::set_handler(move || {
            r.store(false, Ordering::SeqCst);
        });
    }

    wait_for_hyprland(&running);
    consolidate_workspaces();

    while running.load(Ordering::Relaxed) {
        let socket_path = match find_socket2() {
            Some(p) => p,
            None => {
                thread::sleep(Duration::from_secs(1));
                continue;
            }
        };

        let mut stream = match UnixStream::connect(&socket_path) {
            Ok(s) => s,
            Err(_) => {
                thread::sleep(Duration::from_secs(1));
                continue;
            }
        };

        let mut buffer = String::with_capacity(4096);
        let mut raw = [0u8; 4096];
        let mut deadline: Option<Instant> = None;

        while running.load(Ordering::Relaxed) {
            let timeout_ms: i32 = match deadline {
                Some(dl) => {
                    let rem = dl.saturating_duration_since(Instant::now());
                    rem.as_millis().min(200) as i32
                }
                None => 250,
            };

            let mut pfd = libc::pollfd {
                fd: stream.as_raw_fd(),
                events: libc::POLLIN,
                revents: 0,
            };
            let ret = unsafe { libc::poll(&mut pfd, 1, timeout_ms) };
            if ret < 0 {
                let err = std::io::Error::last_os_error();
                if err.kind() == std::io::ErrorKind::Interrupted {
                    continue;
                }
                break;
            }

            if (pfd.revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL)) != 0
                && (pfd.revents & libc::POLLIN) == 0
            {
                break;
            }

            if (pfd.revents & libc::POLLIN) != 0 {
                match stream.read(&mut raw) {
                    Ok(0) => break,
                    Ok(n) => {
                        buffer.push_str(&String::from_utf8_lossy(&raw[..n]));
                        while let Some(pos) = buffer.find('\n') {
                            let line = buffer[..pos].trim_end_matches('\r');
                            if is_relevant_event(line) {
                                deadline =
                                    Some(Instant::now() + Duration::from_millis(DEBOUNCE_MS));
                            }
                            buffer.drain(..=pos);
                        }
                    }
                    Err(e) if e.kind() == std::io::ErrorKind::Interrupted => continue,
                    Err(_) => break,
                }
            }

            if let Some(dl) = deadline {
                if Instant::now() >= dl {
                    deadline = None;
                    consolidate_workspaces();
                    thread::sleep(Duration::from_millis(COOLDOWN_MS));
                    drain_socket(&mut stream, &mut buffer);
                }
            }
        }

        if running.load(Ordering::Relaxed) {
            thread::sleep(Duration::from_secs(1));
        }
    }
}
