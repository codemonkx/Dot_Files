use serde::Serialize;
use std::collections::{HashMap, HashSet};
use std::env;
use std::ffi::CString;
use std::fs;
use std::io::{self, BufWriter, Write};
use std::mem::MaybeUninit;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};

#[derive(Serialize)]
struct SystemInfo {
    cpu_usage: f64,
    mem_usage: f64,
    mem_total_gb: f64,
    mem_used_gb: f64,
    tasks_total: u64,
    cpu_temp: String,
    uptime: String,
    cpu_freq: String,
    load_avg: String,
    cpu_cores: String,
}

#[derive(Serialize)]
struct GpuInfo {
    has_gpu: bool,
    name: String,
    temp: String,
    usage: i64,
    vram: String,
}

#[derive(Serialize)]
struct StorageInfo {
    device: String,
    mount: String,
    total_gib: f64,
    used_gib: f64,
    usage: i64,
}

#[derive(Serialize)]
struct PlayersInfo {
    has_youtube_music: bool,
    has_spotify: bool,
    has_kew: bool,
}

#[derive(Serialize)]
struct ProcessInfo {
    pid: i32,
    name: String,
    cpu: f64,
    mem: f64,
    mem_str: String,
    user: String,
    cmdline: String,
}

#[derive(Serialize)]
struct TelemetryPayload {
    system: SystemInfo,
    gpus: Vec<GpuInfo>,
    storage: Vec<StorageInfo>,
    players: PlayersInfo,
    processes: Vec<ProcessInfo>,
}

#[derive(Clone, Copy, Default)]
struct CpuTimes {
    total: u64,
    idle: u64,
}

#[derive(Clone)]
struct DrmCardMeta {
    card_path: PathBuf,
    vendor: String,
    cached_name: String,
    is_discrete: bool,
}

struct GpuTracker {
    cards: Vec<DrmCardMeta>,
    intel_prev_rc6_ms: HashMap<PathBuf, (u64, Instant)>,
    nvidia_cached_vram_gb: Option<f64>,
    nvidia_cached_name: Option<String>,
}

fn round1(v: f64) -> f64 {
    (v * 10.0).round() / 10.0
}

fn read_cpu_times() -> CpuTimes {
    let Ok(content) = fs::read_to_string("/proc/stat") else {
        return CpuTimes::default();
    };
    let Some(first_line) = content.lines().next() else {
        return CpuTimes::default();
    };
    let cols: Vec<u64> = first_line
        .split_whitespace()
        .skip(1)
        .filter_map(|s| s.parse::<u64>().ok())
        .collect();
    if cols.len() < 4 {
        return CpuTimes::default();
    }
    let total: u64 = cols.iter().sum();
    let idle = cols[3] + cols.get(4).copied().unwrap_or(0);
    CpuTimes { total, idle }
}

fn read_meminfo() -> (f64, f64, f64, u64) {
    let Ok(content) = fs::read_to_string("/proc/meminfo") else {
        return (0.0, 0.0, 0.0, 0);
    };
    let mut total_kb: u64 = 0;
    let mut avail_kb: u64 = 0;
    for line in content.lines() {
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            total_kb = rest
                .split_whitespace()
                .next()
                .and_then(|s| s.parse().ok())
                .unwrap_or(0);
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            avail_kb = rest
                .split_whitespace()
                .next()
                .and_then(|s| s.parse().ok())
                .unwrap_or(0);
        }
        if total_kb > 0 && avail_kb > 0 {
            break;
        }
    }
    if total_kb == 0 {
        return (0.0, 0.0, 0.0, 0);
    }
    let used_kb = total_kb.saturating_sub(avail_kb);
    let usage = round1((used_kb as f64 / total_kb as f64) * 100.0);
    let total_gb = round1(total_kb as f64 / (1024.0 * 1024.0));
    let used_gb = round1(used_kb as f64 / (1024.0 * 1024.0));
    (usage, total_gb, used_gb, total_kb * 1024)
}

fn read_cpu_temp() -> String {
    let priorities = ["coretemp", "k10temp", "zenpower", "cpu_thermal", "acpitz"];
    let mut found: HashMap<String, i64> = HashMap::new();
    if let Ok(entries) = fs::read_dir("/sys/class/hwmon") {
        for entry in entries.flatten() {
            let dir = entry.path();
            let Ok(name_raw) = fs::read_to_string(dir.join("name")) else {
                continue;
            };
            let name = name_raw.trim().to_string();
            if priorities.contains(&name.as_str()) {
                for idx in 1..=6 {
                    let temp_path = dir.join(format!("temp{}_input", idx));
                    if let Ok(val_str) = fs::read_to_string(&temp_path) {
                        if let Ok(millideg) = val_str.trim().parse::<i64>() {
                            if millideg > 0 && millideg < 150_000 {
                                found.entry(name.clone()).or_insert(millideg / 1000);
                                break;
                            }
                        }
                    }
                }
            }
        }
    }
    for p in priorities {
        if let Some(c) = found.get(p) {
            return format!("{}°C", c);
        }
    }
    "0°C".to_string()
}

fn read_uptime() -> String {
    let Ok(content) = fs::read_to_string("/proc/uptime") else {
        return "0m".to_string();
    };
    let secs = content
        .split_whitespace()
        .next()
        .and_then(|s| s.parse::<f64>().ok())
        .unwrap_or(0.0) as u64;
    let days = secs / 86400;
    let hours = (secs % 86400) / 3600;
    let mins = (secs % 3600) / 60;
    if days > 0 {
        format!("{}d {}h", days, hours)
    } else if hours > 0 {
        format!("{}h {}m", hours, mins)
    } else {
        format!("{}m", mins)
    }
}

fn read_cpu_freq() -> String {
    let mut sum_khz: f64 = 0.0;
    let mut count: usize = 0;
    if let Ok(entries) = fs::read_dir("/sys/devices/system/cpu") {
        for entry in entries.flatten() {
            let name = entry.file_name();
            let s = name.to_string_lossy();
            if s.starts_with("cpu") && s[3..].chars().all(|c| c.is_ascii_digit()) {
                let p = entry.path().join("cpufreq/scaling_cur_freq");
                if let Ok(val) = fs::read_to_string(p) {
                    if let Ok(khz) = val.trim().parse::<f64>() {
                        sum_khz += khz;
                        count += 1;
                    }
                }
            }
        }
    }
    if count > 0 {
        return format!("{:.2} GHz", (sum_khz / count as f64) / 1_000_000.0);
    }
    if let Ok(info) = fs::read_to_string("/proc/cpuinfo") {
        let mut sum_mhz = 0.0;
        let mut mhz_n = 0usize;
        for line in info.lines() {
            if let Some(rest) = line.strip_prefix("cpu MHz") {
                if let Some(val) = rest.split(':').nth(1) {
                    if let Ok(mhz) = val.trim().parse::<f64>() {
                        sum_mhz += mhz;
                        mhz_n += 1;
                    }
                }
            }
        }
        if mhz_n > 0 {
            return format!("{:.2} GHz", (sum_mhz / mhz_n as f64) / 1000.0);
        }
    }
    "0.00 GHz".to_string()
}

fn read_load_avg() -> String {
    let Ok(content) = fs::read_to_string("/proc/loadavg") else {
        return "0.00 0.00 0.00".to_string();
    };
    let parts: Vec<&str> = content.split_whitespace().take(3).collect();
    if parts.len() == 3 {
        parts.join(" ")
    } else {
        "0.00 0.00 0.00".to_string()
    }
}

fn simplify_gpu_name(raw: &str, vendor: &str) -> String {
    let clean = raw
        .replace("NVIDIA Corporation ", "")
        .replace("Intel Corporation ", "")
        .replace("Advanced Micro Devices, Inc. ", "")
        .replace("[AMD/ATI] ", "");
    if let Some(start) = clean.find('[') {
        if let Some(end) = clean[start + 1..].find(']') {
            let bracket = &clean[start + 1..start + 1 + end];
            if vendor == "0x8086" && !bracket.starts_with("Intel") {
                return format!("Intel {}", bracket);
            }
            if !bracket.is_empty() {
                return bracket.to_string();
            }
        }
    }
    clean.trim().to_string()
}

fn lookup_lspci_name(pci_slot: &str, vendor: &str) -> String {
    if !pci_slot.is_empty() {
        if let Ok(out) = Command::new("lspci").args(["-s", pci_slot]).output() {
            if out.status.success() {
                let s = String::from_utf8_lossy(&out.stdout);
                if let Some((_, desc)) = s.trim().split_once(": ") {
                    let cleaned = simplify_gpu_name(desc, vendor);
                    if !cleaned.is_empty() {
                        return cleaned;
                    }
                }
            }
        }
    }
    match vendor {
        "0x10de" => "NVIDIA GPU".to_string(),
        "0x1002" => "AMD Radeon Graphics".to_string(),
        "0x8086" => "Intel Integrated Graphics".to_string(),
        _ => "GPU".to_string(),
    }
}

impl GpuTracker {
    fn new() -> Self {
        let mut cards = Vec::new();
        if let Ok(entries) = fs::read_dir("/sys/class/drm") {
            let mut card_dirs: Vec<PathBuf> = entries
                .flatten()
                .map(|e| e.path())
                .filter(|p| {
                    let n = p.file_name().and_then(|s| s.to_str()).unwrap_or("");
                    n.starts_with("card")
                        && !n.contains('-')
                        && n[4..].chars().all(|c| c.is_ascii_digit())
                })
                .collect();
            card_dirs.sort();

            for card_path in card_dirs {
                let Ok(vendor_raw) = fs::read_to_string(card_path.join("device/vendor")) else {
                    continue;
                };
                let vendor = vendor_raw.trim().to_lowercase();
                let mut pci_slot = String::new();
                if let Ok(uevent) = fs::read_to_string(card_path.join("device/uevent")) {
                    for line in uevent.lines() {
                        if let Some(slot) = line.strip_prefix("PCI_SLOT_NAME=") {
                            pci_slot = slot.trim().to_string();
                            break;
                        }
                    }
                }
                let cached_name = lookup_lspci_name(&pci_slot, &vendor);
                let is_discrete = vendor == "0x10de" || vendor == "0x1002";
                cards.push(DrmCardMeta {
                    card_path,
                    vendor,
                    cached_name,
                    is_discrete,
                });
            }
        }
        // Sort discrete GPUs before Intel iGPU to match UI preference
        cards.sort_by_key(|c| (!c.is_discrete, c.card_path.clone()));
        Self {
            cards,
            intel_prev_rc6_ms: HashMap::new(),
            nvidia_cached_vram_gb: None,
            nvidia_cached_name: None,
        }
    }

    fn poll_gpus(&mut self, cpu_temp: &str) -> Vec<GpuInfo> {
        let mut gpus = Vec::new();
        let has_nvidia = self.cards.iter().any(|c| c.vendor == "0x10de");
        let nvidia_stats = if has_nvidia {
            Self::query_nvidia(&mut self.nvidia_cached_name, &mut self.nvidia_cached_vram_gb)
        } else {
            None
        };
        let mut nvidia_consumed = false;

        for card in &self.cards {
            match card.vendor.as_str() {
                "0x10de" => {
                    if !nvidia_consumed {
                        nvidia_consumed = true;
                        if let Some(ref nv) = nvidia_stats {
                            gpus.push(GpuInfo {
                                has_gpu: true,
                                name: nv.name.clone(),
                                temp: nv.temp.clone(),
                                usage: nv.usage,
                                vram: nv.vram.clone(),
                            });
                            continue;
                        }
                    }
                    let vram = match self.nvidia_cached_vram_gb {
                        Some(tot) => format!("0.0 / {:.1} GB", tot),
                        None => "0.0 / 0.0 GB".to_string(),
                    };
                    gpus.push(GpuInfo {
                        has_gpu: true,
                        name: self
                            .nvidia_cached_name
                            .clone()
                            .unwrap_or_else(|| card.cached_name.clone()),
                        temp: "0°C".to_string(),
                        usage: 0,
                        vram,
                    });
                }
                "0x1002" => {
                    let usage = fs::read_to_string(card.card_path.join("device/gpu_busy_percent"))
                        .ok()
                        .and_then(|s| s.trim().parse::<i64>().ok())
                        .unwrap_or(0)
                        .clamp(0, 100);
                    let used_b = fs::read_to_string(card.card_path.join("device/mem_info_vram_used"))
                        .ok()
                        .and_then(|s| s.trim().parse::<f64>().ok())
                        .unwrap_or(0.0);
                    let tot_b = fs::read_to_string(card.card_path.join("device/mem_info_vram_total"))
                        .ok()
                        .and_then(|s| s.trim().parse::<f64>().ok())
                        .unwrap_or(0.0);
                    let vram = if tot_b > 0.0 {
                        format!(
                            "{:.1} / {:.1} GB",
                            used_b / 1073741824.0,
                            tot_b / 1073741824.0
                        )
                    } else {
                        "Shared".to_string()
                    };
                    let mut temp_str = cpu_temp.to_string();
                    if let Ok(hw) = fs::read_dir(card.card_path.join("device/hwmon")) {
                        for entry in hw.flatten() {
                            if let Ok(t) = fs::read_to_string(entry.path().join("temp1_input")) {
                                if let Ok(mdeg) = t.trim().parse::<i64>() {
                                    temp_str = format!("{}°C", mdeg / 1000);
                                    break;
                                }
                            }
                        }
                    }
                    gpus.push(GpuInfo {
                        has_gpu: true,
                        name: card.cached_name.clone(),
                        temp: temp_str,
                        usage,
                        vram,
                    });
                }
                "0x8086" => {
                    let usage =
                        Self::poll_intel_usage(&mut self.intel_prev_rc6_ms, &card.card_path);
                    gpus.push(GpuInfo {
                        has_gpu: true,
                        name: card.cached_name.clone(),
                        temp: cpu_temp.to_string(),
                        usage,
                        vram: "Shared".to_string(),
                    });
                }
                _ => {}
            }
        }
        gpus
    }

    fn query_nvidia(
        cached_name: &mut Option<String>,
        cached_vram_gb: &mut Option<f64>,
    ) -> Option<GpuInfo> {
        let out = Command::new("nvidia-smi")
            .args([
                "--query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total",
                "--format=csv,noheader,nounits",
            ])
            .output()
            .ok()?;
        if !out.status.success() {
            return None;
        }
        let line = String::from_utf8_lossy(&out.stdout);
        let first = line.lines().next()?.trim();
        let parts: Vec<&str> = first.split(',').map(|s| s.trim()).collect();
        if parts.len() < 5 {
            return None;
        }
        let name = parts[0].replace("Laptop GPU", "Mobile");
        let temp = format!("{}°C", parts[1].parse::<i64>().unwrap_or(0));
        let usage = parts[2].parse::<i64>().unwrap_or(0).clamp(0, 100);
        let used_mib = parts[3].parse::<f64>().unwrap_or(0.0);
        let tot_mib = parts[4].parse::<f64>().unwrap_or(0.0);
        let tot_gb = tot_mib / 1024.0;
        *cached_name = Some(name.clone());
        *cached_vram_gb = Some(tot_gb);
        Some(GpuInfo {
            has_gpu: true,
            name,
            temp,
            usage,
            vram: format!("{:.1} / {:.1} GB", used_mib / 1024.0, tot_gb),
        })
    }

    fn poll_intel_usage(
        prev_rc6_ms: &mut HashMap<PathBuf, (u64, Instant)>,
        card_path: &Path,
    ) -> i64 {
        let rc6_path = card_path.join("gt/gt0/rc6_residency_ms");
        if let Ok(rc6_str) = fs::read_to_string(&rc6_path) {
            if let Ok(rc6_ms) = rc6_str.trim().parse::<u64>() {
                let now = Instant::now();
                if let Some((prev_rc6, prev_time)) = prev_rc6_ms.get(card_path).copied() {
                    let elapsed_ms = now.duration_since(prev_time).as_secs_f64() * 1000.0;
                    prev_rc6_ms.insert(card_path.to_path_buf(), (rc6_ms, now));
                    if elapsed_ms > 50.0 {
                        let delta_rc6 = rc6_ms.saturating_sub(prev_rc6) as f64;
                        let busy = ((1.0 - (delta_rc6 / elapsed_ms)) * 100.0).round() as i64;
                        return busy.clamp(0, 100);
                    }
                } else {
                    prev_rc6_ms.insert(card_path.to_path_buf(), (rc6_ms, now));
                }
            }
        }
        let act = fs::read_to_string(card_path.join("gt/gt0/rps_act_freq_mhz"))
            .ok()
            .and_then(|s| s.trim().parse::<f64>().ok())
            .unwrap_or(0.0);
        let max = fs::read_to_string(card_path.join("gt_max_freq_mhz"))
            .ok()
            .and_then(|s| s.trim().parse::<f64>().ok())
            .unwrap_or(1200.0)
            .max(1.0);
        ((act / max) * 100.0).round() as i64
    }
}

fn read_storage() -> Vec<StorageInfo> {
    let mut storage = Vec::new();
    let Ok(mounts) = fs::read_to_string("/proc/mounts") else {
        return storage;
    };
    let mut seen_devs = HashSet::new();
    let allowed_fs = ["ext4", "btrfs", "xfs", "f2fs", "ntfs", "ntfs3", "exfat", "vfat"];
    for line in mounts.lines() {
        let cols: Vec<&str> = line.split_whitespace().collect();
        if cols.len() < 3 {
            continue;
        }
        let dev = cols[0];
        let mount = cols[1];
        let fstype = cols[2];
        if !dev.starts_with("/dev/") || !allowed_fs.contains(&fstype) {
            continue;
        }
        if mount.starts_with("/boot") || mount.starts_with("/var/") || mount == "/.snapshots" {
            continue;
        }
        let dev_short = dev.trim_start_matches("/dev/").to_string();
        if !seen_devs.insert(dev_short.clone()) {
            continue;
        }
        let Ok(c_mount) = CString::new(mount) else {
            continue;
        };
        let mut vfs = MaybeUninit::<libc::statvfs>::uninit();
        let rc = unsafe { libc::statvfs(c_mount.as_ptr(), vfs.as_mut_ptr()) };
        if rc != 0 {
            continue;
        }
        let vfs = unsafe { vfs.assume_init() };
        let frsize = vfs.f_frsize as f64;
        let total = (vfs.f_blocks as f64) * frsize;
        let avail = (vfs.f_bavail as f64) * frsize;
        let free = (vfs.f_bfree as f64) * frsize;
        if total <= 0.0 {
            continue;
        }
        let used = total - free;
        let avail_plus_used = (used + avail).max(1.0);
        let pct = ((used / avail_plus_used) * 100.0).round() as i64;
        storage.push(StorageInfo {
            device: dev_short,
            mount: mount.to_string(),
            total_gib: round1(total / 1073741824.0),
            used_gib: round1(used / 1073741824.0),
            usage: pct.clamp(0, 100),
        });
    }
    storage
}

fn load_passwd_map() -> HashMap<u32, String> {
    let mut map = HashMap::new();
    if let Ok(content) = fs::read_to_string("/etc/passwd") {
        for line in content.lines() {
            let mut cols = line.split(':');
            if let (Some(user), Some(_), Some(uid_str)) = (cols.next(), cols.next(), cols.next()) {
                if let Ok(uid) = uid_str.parse::<u32>() {
                    map.insert(uid, user.to_string());
                }
            }
        }
    }
    map
}

fn format_mem_str(bytes: u64) -> String {
    let mb = bytes as f64 / (1024.0 * 1024.0);
    if mb >= 1024.0 {
        format!("{:.1} GB", mb / 1024.0)
    } else {
        format!("{:.0} MB", mb)
    }
}

struct ProcScanResult {
    tasks_total: u64,
    players: PlayersInfo,
    processes: Vec<ProcessInfo>,
}

fn scan_processes(
    no_processes: bool,
    sort_by: &str,
    delta_total_cpu: u64,
    mem_total_bytes: u64,
    page_size: u64,
    users: &HashMap<u32, String>,
    prev_proc_ticks: &mut HashMap<i32, u64>,
) -> ProcScanResult {
    let mut tasks_total: u64 = 0;
    let mut players = PlayersInfo {
        has_youtube_music: false,
        has_spotify: false,
        has_kew: false,
    };
    let mut next_ticks: HashMap<i32, u64> = HashMap::with_capacity(512);
    let mut procs = Vec::new();

    if let Ok(entries) = fs::read_dir("/proc") {
        for entry in entries.flatten() {
            let fname = entry.file_name();
            let s = fname.to_string_lossy();
            let Ok(pid) = s.parse::<i32>() else {
                continue;
            };
            let pdir = entry.path();

            let Ok(stat_str) = fs::read_to_string(pdir.join("stat")) else {
                continue;
            };
            let Some(rparen) = stat_str.rfind(')') else {
                continue;
            };
            let Some(lparen) = stat_str.find('(') else {
                continue;
            };
            let comm = &stat_str[lparen + 1..rparen];
            let rest: Vec<&str> = stat_str[rparen + 2..].split_whitespace().collect();
            if rest.len() < 22 {
                continue;
            }
            // rest[0]=state, rest[11]=utime, rest[12]=stime, rest[17]=num_threads, rest[21]=rss
            let num_threads = rest[17].parse::<u64>().unwrap_or(1);
            tasks_total += num_threads;

            // Player detection works in both --no-processes and full mode
            let comm_lc = comm.to_lowercase();
            if comm_lc == "spotify" {
                players.has_spotify = true;
            } else if comm_lc == "kew" {
                players.has_kew = true;
            } else if comm_lc.contains("youtube-music") || comm_lc.contains("pear-desktop") {
                players.has_youtube_music = true;
            }

            let cmdline_raw = fs::read(pdir.join("cmdline")).unwrap_or_default();
            let cmdline = String::from_utf8_lossy(&cmdline_raw)
                .replace('\0', " ")
                .trim()
                .to_string();
            let cmd_lc = cmdline.to_lowercase();
            if !players.has_youtube_music
                && (cmd_lc.contains("youtube-music")
                    || cmd_lc.contains("pear-desktop")
                    || cmd_lc.contains("youtube music"))
            {
                players.has_youtube_music = true;
            }
            if !players.has_spotify && (cmd_lc.ends_with("/spotify") || cmd_lc.contains("spotify ")) {
                players.has_spotify = true;
            }
            if !players.has_kew && (cmd_lc == "kew" || cmd_lc.ends_with("/kew")) {
                players.has_kew = true;
            }

            if no_processes {
                continue;
            }

            let utime = rest[11].parse::<u64>().unwrap_or(0);
            let stime = rest[12].parse::<u64>().unwrap_or(0);
            let proc_ticks = utime + stime;
            next_ticks.insert(pid, proc_ticks);

            let cpu_pct = if delta_total_cpu > 0 {
                if let Some(&prev) = prev_proc_ticks.get(&pid) {
                    let delta = proc_ticks.saturating_sub(prev);
                    round1((delta as f64 / delta_total_cpu as f64) * 100.0)
                } else {
                    0.0
                }
            } else {
                0.0
            };

            let rss_pages = rest[21].parse::<u64>().unwrap_or(0);
            let rss_bytes = rss_pages * page_size;
            let mem_pct = if mem_total_bytes > 0 {
                round1((rss_bytes as f64 / mem_total_bytes as f64) * 100.0)
            } else {
                0.0
            };

            let mut uid_str = String::from("0");
            if let Ok(status) = fs::read_to_string(pdir.join("status")) {
                for l in status.lines() {
                    if let Some(u) = l.strip_prefix("Uid:") {
                        if let Some(real_uid) = u.split_whitespace().next() {
                            uid_str = real_uid.to_string();
                        }
                        break;
                    }
                }
            }
            let uid = uid_str.parse::<u32>().unwrap_or(0);
            let user = users.get(&uid).cloned().unwrap_or(uid_str);

            procs.push(ProcessInfo {
                pid,
                name: comm.to_string(),
                cpu: cpu_pct,
                mem: mem_pct,
                mem_str: format_mem_str(rss_bytes),
                user,
                cmdline: if cmdline.is_empty() {
                    format!("[{}]", comm)
                } else {
                    cmdline
                },
            });
        }
    }

    if !no_processes {
        *prev_proc_ticks = next_ticks;
        if sort_by == "mem" {
            procs.sort_by(|a, b| {
                b.mem
                    .partial_cmp(&a.mem)
                    .unwrap_or(std::cmp::Ordering::Equal)
            });
        } else {
            procs.sort_by(|a, b| {
                b.cpu
                    .partial_cmp(&a.cpu)
                    .unwrap_or(std::cmp::Ordering::Equal)
                    .then_with(|| b.mem.partial_cmp(&a.mem).unwrap_or(std::cmp::Ordering::Equal))
            });
        }
        procs.truncate(40);
    }

    ProcScanResult {
        tasks_total,
        players,
        processes: procs,
    }
}

fn main() {
    let mut daemon = false;
    let mut no_processes = false;
    let mut sort_by = String::from("cpu");
    let mut interval_ms: u64 = 4000;

    for arg in env::args().skip(1) {
        match arg.as_str() {
            "--daemon" => daemon = true,
            "--no-processes" => no_processes = true,
            "cpu" | "mem" => sort_by = arg,
            other => {
                if let Ok(ms) = other.parse::<u64>() {
                    interval_ms = ms.max(250);
                }
            }
        }
    }

    let running = Arc::new(AtomicBool::new(true));
    {
        let r = Arc::clone(&running);
        let _ = ctrlc::set_handler(move || {
            r.store(false, Ordering::SeqCst);
        });
    }

    let page_size = unsafe { libc::sysconf(libc::_SC_PAGESIZE) }.max(4096) as u64;
    let n_cores = unsafe { libc::sysconf(libc::_SC_NPROCESSORS_ONLN) }.max(1);
    let cpu_cores_str = format!("{} Cores", n_cores);
    let users = load_passwd_map();
    let mut gpu_tracker = GpuTracker::new();
    let mut prev_proc_ticks: HashMap<i32, u64> = HashMap::new();

    // Baseline sample for accurate first-emission CPU & GPU deltas
    let mut prev_cpu = read_cpu_times();
    if !no_processes {
        let _ = scan_processes(true, &sort_by, 0, 1, page_size, &users, &mut prev_proc_ticks);
        // Populate initial proc ticks for accurate one-shot delta
        if !daemon {
            let _ = scan_processes(
                false,
                &sort_by,
                0,
                1,
                page_size,
                &users,
                &mut prev_proc_ticks,
            );
        }
    }
    let _ = gpu_tracker.poll_gpus("0°C");
    thread::sleep(Duration::from_millis(180));

    let stdout = io::stdout();
    let mut out = BufWriter::new(stdout.lock());

    loop {
        if !running.load(Ordering::Relaxed) {
            break;
        }
        let tick_start = Instant::now();

        let cur_cpu = read_cpu_times();
        let delta_total = cur_cpu.total.saturating_sub(prev_cpu.total);
        let delta_idle = cur_cpu.idle.saturating_sub(prev_cpu.idle);
        let cpu_usage = if delta_total > 0 {
            round1(((delta_total.saturating_sub(delta_idle)) as f64 / delta_total as f64) * 100.0)
        } else {
            0.0
        };
        prev_cpu = cur_cpu;

        let (mem_usage, mem_total_gb, mem_used_gb, mem_total_bytes) = read_meminfo();
        let cpu_temp = read_cpu_temp();
        let scan = scan_processes(
            no_processes,
            &sort_by,
            delta_total,
            mem_total_bytes,
            page_size,
            &users,
            &mut prev_proc_ticks,
        );

        let payload = TelemetryPayload {
            system: SystemInfo {
                cpu_usage,
                mem_usage,
                mem_total_gb,
                mem_used_gb,
                tasks_total: scan.tasks_total,
                cpu_temp: cpu_temp.clone(),
                uptime: read_uptime(),
                cpu_freq: read_cpu_freq(),
                load_avg: read_load_avg(),
                cpu_cores: cpu_cores_str.clone(),
            },
            gpus: gpu_tracker.poll_gpus(&cpu_temp),
            storage: read_storage(),
            players: scan.players,
            processes: scan.processes,
        };

        if serde_json::to_writer(&mut out, &payload).is_err() {
            break;
        }
        if out.write_all(b"\n").is_err() || out.flush().is_err() {
            break;
        }

        if !daemon {
            break;
        }

        let elapsed = tick_start.elapsed();
        let target = Duration::from_millis(interval_ms);
        if elapsed < target {
            let mut remaining = target - elapsed;
            while remaining > Duration::ZERO && running.load(Ordering::Relaxed) {
                let step = remaining.min(Duration::from_millis(200));
                thread::sleep(step);
                remaining = remaining.saturating_sub(step);
            }
        }
    }
}
