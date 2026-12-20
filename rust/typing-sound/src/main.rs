use evdev::{AbsoluteAxisCode, Device, EventSummary, KeyCode};
use rodio::{Decoder, OutputStream, OutputStreamHandle, Source};
use serde::Deserialize;
use std::collections::{HashMap, HashSet};
use std::env;
use std::ffi::CString;
use std::fs::{self, File};
use std::io::BufReader;
use std::os::unix::io::{AsRawFd, RawFd};
use std::path::{Path, PathBuf};
use std::process;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant, SystemTime};

const CONFIG_SUBDIR: &str = ".config/typing-sound";
const TOUCHPAD_KEYWORDS: &[&str] = &[
    "touchpad",
    "trackpad",
    "glidepoint",
    "synaptics",
    "elan",
    "alps",
    "bcm5974",
];
const HOTKEY_KEYWORDS: &[&str] = &[
    "asus wmi hotkeys",
    "asus wireless radio control",
    "video bus",
    "intel hid events",
];

// Linux keycodes
const CODE_LEFTCTRL: u16 = 29;
const CODE_LEFTMETA: u16 = 125;
const CODE_F24: u16 = 194;
const CODE_P: u16 = 25;
const CODE_TOUCHPAD_TOGGLE: u16 = 530;

const DUPLICATE_WINDOW_MS: u64 = 30;
const COMBO_SUPPRESS_MS: u64 = 50;
const VOLUME_CHECK_MS: u64 = 250;

static RUNNING: AtomicBool = AtomicBool::new(true);

extern "C" fn handle_signal(_sig: libc::c_int) {
    RUNNING.store(false, Ordering::SeqCst);
}

fn install_signal_handlers() {
    unsafe {
        libc::signal(libc::SIGINT, handle_signal as *const () as libc::sighandler_t);
        libc::signal(libc::SIGTERM, handle_signal as *const () as libc::sighandler_t);
    }
}

#[derive(Deserialize)]
struct PackConfig {
    #[serde(default)]
    mappings: HashMap<String, String>,
    #[serde(default)]
    defaults: Vec<String>,
}

#[derive(Clone)]
struct DecodedSound {
    channels: u16,
    sample_rate: u32,
    samples: Arc<Vec<f32>>,
}

struct SharedSoundSource {
    samples: Arc<Vec<f32>>,
    pos: usize,
    channels: u16,
    sample_rate: u32,
    gain: f32,
}

impl Iterator for SharedSoundSource {
    type Item = f32;

    #[inline]
    fn next(&mut self) -> Option<f32> {
        let s = *self.samples.get(self.pos)?;
        self.pos += 1;
        Some(s * self.gain)
    }
}

impl Source for SharedSoundSource {
    fn current_frame_len(&self) -> Option<usize> {
        Some(self.samples.len().saturating_sub(self.pos))
    }

    fn channels(&self) -> u16 {
        self.channels
    }

    fn sample_rate(&self) -> u32 {
        self.sample_rate
    }

    fn total_duration(&self) -> Option<Duration> {
        None
    }
}

struct FastRng(u64);

impl FastRng {
    fn new() -> Self {
        let seed = SystemTime::now()
            .duration_since(SystemTime::UNIX_EPOCH)
            .map(|d| d.as_nanos() as u64)
            .unwrap_or(0x9e37_79b9_7f4a_7c15);
        Self(seed | 1)
    }

    fn next_usize(&mut self, upper: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 as usize) % upper
    }
}

struct SoundPack {
    mappings: HashMap<u16, DecodedSound>,
    defaults: Vec<DecodedSound>,
}

fn load_sound_file(path: &Path) -> Option<DecodedSound> {
    let file = File::open(path).ok()?;
    let decoder = Decoder::new(BufReader::new(file)).ok()?;
    let channels = decoder.channels();
    let sample_rate = decoder.sample_rate();
    let samples: Vec<f32> = decoder.convert_samples::<f32>().collect();
    if samples.is_empty() || channels == 0 || sample_rate == 0 {
        return None;
    }
    Some(DecodedSound {
        channels,
        sample_rate,
        samples: Arc::new(samples),
    })
}

fn resolve_default_pack_dir() -> PathBuf {
    let home = env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
    let base = PathBuf::from(home).join(CONFIG_SUBDIR);
    if let Ok(active) = fs::read_to_string(base.join("active_pack")) {
        let trimmed = active.trim();
        if !trimmed.is_empty() {
            let candidate = base.join(trimmed);
            if candidate.is_dir() {
                return candidate;
            }
        }
    }
    base.join("audio_pack_1")
}

fn load_pack(pack_dir: &Path, debug: bool) -> Result<SoundPack, String> {
    let cfg_path = pack_dir.join("config.json");
    let raw = fs::read_to_string(&cfg_path)
        .map_err(|e| format!("Failed to read {}: {}", cfg_path.display(), e))?;
    let cfg: PackConfig = serde_json::from_str(&raw)
        .map_err(|e| format!("Failed to parse {}: {}", cfg_path.display(), e))?;

    let mut cache: HashMap<String, DecodedSound> = HashMap::new();
    let mut load_cached = |rel: &str| -> Option<DecodedSound> {
        if let Some(s) = cache.get(rel) {
            return Some(s.clone());
        }
        let full = pack_dir.join(rel);
        let decoded = load_sound_file(&full)?;
        cache.insert(rel.to_string(), decoded.clone());
        Some(decoded)
    };

    let mut mappings = HashMap::new();
    for (k_str, file_rel) in cfg.mappings {
        if let Ok(code) = k_str.parse::<u16>() {
            if let Some(sound) = load_cached(&file_rel) {
                mappings.insert(code, sound);
            }
        }
    }

    let mut defaults = Vec::new();
    for file_rel in cfg.defaults {
        if let Some(sound) = load_cached(&file_rel) {
            defaults.push(sound);
        }
    }

    if defaults.is_empty() && !mappings.is_empty() {
        defaults.extend(mappings.values().take(6).cloned());
    }

    if debug {
        eprintln!(
            "Loaded pack '{}': {} mapped keys, {} defaults, {} unique decoded buffers",
            pack_dir.display(),
            mappings.len(),
            defaults.len(),
            cache.len()
        );
    }

    Ok(SoundPack { mappings, defaults })
}

fn read_volume(vol_path: &Path, last_mtime: &mut Option<SystemTime>, current: &mut f32) {
    let Ok(meta) = fs::metadata(vol_path) else {
        return;
    };
    let Ok(mtime) = meta.modified() else {
        return;
    };
    if last_mtime.as_ref() == Some(&mtime) {
        return;
    }
    *last_mtime = Some(mtime);
    if let Ok(raw) = fs::read_to_string(vol_path) {
        if let Ok(val) = raw.trim().parse::<f32>() {
            *current = (val / 100.0).clamp(0.0, 1.0);
        }
    }
}

fn is_keyboard_device(dev: &Device) -> bool {
    let name = dev.name().unwrap_or("").to_lowercase();
    if TOUCHPAD_KEYWORDS.iter().any(|kw| name.contains(kw)) {
        return false;
    }
    if let (Some(abs), Some(keys)) = (dev.supported_absolute_axes(), dev.supported_keys()) {
        if abs.contains(AbsoluteAxisCode::ABS_MT_POSITION_X)
            && keys.contains(KeyCode::BTN_TOOL_FINGER)
        {
            return false;
        }
    }
    let Some(keys) = dev.supported_keys() else {
        return false;
    };
    if !keys.contains(KeyCode::KEY_SPACE) {
        return false;
    }
    let alpha_codes = [
        KeyCode::KEY_Q, KeyCode::KEY_W, KeyCode::KEY_E, KeyCode::KEY_R,
        KeyCode::KEY_T, KeyCode::KEY_Y, KeyCode::KEY_U, KeyCode::KEY_I,
        KeyCode::KEY_O, KeyCode::KEY_P, KeyCode::KEY_A, KeyCode::KEY_S,
        KeyCode::KEY_D, KeyCode::KEY_F, KeyCode::KEY_G, KeyCode::KEY_H,
        KeyCode::KEY_J, KeyCode::KEY_K, KeyCode::KEY_L, KeyCode::KEY_Z,
        KeyCode::KEY_X, KeyCode::KEY_C, KeyCode::KEY_V, KeyCode::KEY_B,
        KeyCode::KEY_N, KeyCode::KEY_M,
    ];
    let count = alpha_codes.iter().filter(|k| keys.contains(**k)).count();
    count >= 8
}

fn is_hotkey_device(dev: &Device) -> bool {
    let name = dev.name().unwrap_or("").to_lowercase();
    HOTKEY_KEYWORDS.iter().any(|kw| name.contains(kw))
}

struct OpenInput {
    dev: Device,
    is_hotkey: bool,
}

fn set_nonblocking(fd: RawFd) {
    unsafe {
        let flags = libc::fcntl(fd, libc::F_GETFL, 0);
        if flags >= 0 {
            libc::fcntl(fd, libc::F_SETFL, flags | libc::O_NONBLOCK);
        }
    }
}

fn scan_devices(open_devs: &mut HashMap<PathBuf, OpenInput>, debug: bool) {
    let Ok(entries) = fs::read_dir("/dev/input") else {
        return;
    };
    let mut paths: Vec<PathBuf> = entries
        .flatten()
        .map(|e| e.path())
        .filter(|p| {
            p.file_name()
                .and_then(|s| s.to_str())
                .map(|s| s.starts_with("event"))
                .unwrap_or(false)
        })
        .collect();
    paths.sort();

    for path in paths {
        if open_devs.contains_key(&path) {
            continue;
        }
        let Ok(dev) = Device::open(&path) else {
            continue;
        };
        let is_hotkey = is_hotkey_device(&dev);
        if !is_hotkey && !is_keyboard_device(&dev) {
            continue;
        }
        set_nonblocking(dev.as_raw_fd());
        if debug {
            eprintln!(
                "Opened input device {}: '{}' (hotkey={})",
                path.display(),
                dev.name().unwrap_or("unknown"),
                is_hotkey
            );
        }
        open_devs.insert(
            path,
            OpenInput {
                dev,
                is_hotkey,
            },
        );
    }
}

fn init_inotify() -> Option<RawFd> {
    let fd = unsafe { libc::inotify_init1(libc::IN_NONBLOCK | libc::IN_CLOEXEC) };
    if fd < 0 {
        return None;
    }
    let dir = CString::new("/dev/input").ok()?;
    let wd = unsafe {
        libc::inotify_add_watch(
            fd,
            dir.as_ptr(),
            libc::IN_CREATE | libc::IN_ATTRIB | libc::IN_DELETE,
        )
    };
    if wd < 0 {
        unsafe { libc::close(fd) };
        return None;
    }
    Some(fd)
}

fn drain_inotify(fd: RawFd) -> bool {
    let mut buf = [0u8; 4096];
    let mut had_events = false;
    loop {
        let n = unsafe { libc::read(fd, buf.as_mut_ptr() as *mut libc::c_void, buf.len()) };
        if n > 0 {
            had_events = true;
        } else {
            break;
        }
    }
    had_events
}

fn write_ready_file(path: &Path) {
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let tmp = path.with_extension("tmp");
    if fs::write(&tmp, format!("ready {}\n", process::id())).is_ok() {
        let _ = fs::rename(&tmp, path);
    }
}

struct PlayState {
    rng: FastRng,
    last_trigger: HashMap<u16, Instant>,
    suppress_until: Option<Instant>,
    fn_f9_armed_until: Option<Instant>,
    suppressed_codes: HashSet<u16>,
}

impl PlayState {
    fn new() -> Self {
        let mut suppressed_codes = HashSet::new();
        suppressed_codes.insert(CODE_LEFTCTRL);
        suppressed_codes.insert(CODE_LEFTMETA);
        suppressed_codes.insert(CODE_F24);
        Self {
            rng: FastRng::new(),
            last_trigger: HashMap::new(),
            suppress_until: None,
            fn_f9_armed_until: None,
            suppressed_codes,
        }
    }

    fn handle_keypress(
        &mut self,
        code: u16,
        is_hotkey: bool,
        pack: &SoundPack,
        stream: &OutputStreamHandle,
        volume: f32,
        debug: bool,
    ) {
        if is_hotkey {
            if debug {
                eprintln!("Hotkey event keycode={} suppressed", code);
            }
            return;
        }

        let now = Instant::now();

        if code == CODE_TOUCHPAD_TOGGLE {
            self.suppress_until = Some(now + Duration::from_millis(COMBO_SUPPRESS_MS));
            return;
        }

        if let Some(until) = self.suppress_until {
            if now <= until && self.suppressed_codes.contains(&code) {
                return;
            }
        }

        // ASUS Fn+F9 generates LeftMeta followed quickly by P
        if code == CODE_LEFTMETA {
            self.fn_f9_armed_until = Some(now + Duration::from_millis(COMBO_SUPPRESS_MS));
        } else if code == CODE_P {
            if let Some(armed) = self.fn_f9_armed_until.take() {
                if now <= armed {
                    return;
                }
            }
        } else {
            self.fn_f9_armed_until = None;
        }

        if let Some(&prev) = self.last_trigger.get(&code) {
            if now.duration_since(prev) < Duration::from_millis(DUPLICATE_WINDOW_MS) {
                return;
            }
        }
        self.last_trigger.insert(code, now);

        if volume <= 0.001 {
            return;
        }

        let sound = pack.mappings.get(&code).or_else(|| {
            if pack.defaults.is_empty() {
                None
            } else {
                let idx = self.rng.next_usize(pack.defaults.len());
                pack.defaults.get(idx)
            }
        });

        if let Some(s) = sound {
            let src = SharedSoundSource {
                samples: Arc::clone(&s.samples),
                pos: 0,
                channels: s.channels,
                sample_rate: s.sample_rate,
                gain: volume,
            };
            let _ = stream.play_raw(src);
        }
    }
}

fn main() {
    if env::var_os("PULSE_PROP").is_none() {
        env::set_var("PULSE_PROP", "application.name=typing-sound");
    }
    install_signal_handlers();

    let mut ready_file: Option<PathBuf> = None;
    let mut debug = false;
    let mut pack_arg: Option<PathBuf> = None;

    let mut args = env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--ready-file" => {
                if let Some(p) = args.next() {
                    ready_file = Some(PathBuf::from(p));
                }
            }
            "--debug" => debug = true,
            other => {
                if !other.starts_with('-') {
                    pack_arg = Some(PathBuf::from(other));
                }
            }
        }
    }

    let pack_dir = pack_arg.unwrap_or_else(resolve_default_pack_dir);
    let pack = match load_pack(&pack_dir, debug) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("typing-sound error: {}", e);
            process::exit(1);
        }
    };

    let (_stream, stream_handle) = match OutputStream::try_default() {
        Ok(s) => s,
        Err(e) => {
            eprintln!("typing-sound audio init error: {}", e);
            process::exit(1);
        }
    };

    let home = env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
    let vol_path = PathBuf::from(home).join(CONFIG_SUBDIR).join("volume");
    let mut vol_mtime: Option<SystemTime> = None;
    let mut volume: f32 = 1.0;
    read_volume(&vol_path, &mut vol_mtime, &mut volume);
    let mut last_vol_check = Instant::now();

    let mut open_devs: HashMap<PathBuf, OpenInput> = HashMap::new();
    scan_devices(&mut open_devs, debug);

    let inotify_fd = init_inotify();
    let mut ready_written = false;
    if !open_devs.is_empty() {
        if let Some(ref rf) = ready_file {
            write_ready_file(rf);
            ready_written = true;
        }
    }

    let mut play_state = PlayState::new();
    let mut rescan_at: Option<Instant> = if open_devs.is_empty() {
        Some(Instant::now() + Duration::from_millis(500))
    } else {
        None
    };

    while RUNNING.load(Ordering::Relaxed) {
        let mut poll_fds: Vec<libc::pollfd> = Vec::with_capacity(open_devs.len() + 1);
        let mut dev_keys: Vec<PathBuf> = Vec::with_capacity(open_devs.len());

        for (path, inp) in &open_devs {
            poll_fds.push(libc::pollfd {
                fd: inp.dev.as_raw_fd(),
                events: libc::POLLIN,
                revents: 0,
            });
            dev_keys.push(path.clone());
        }

        let inotify_idx = if let Some(ifd) = inotify_fd {
            poll_fds.push(libc::pollfd {
                fd: ifd,
                events: libc::POLLIN,
                revents: 0,
            });
            Some(poll_fds.len() - 1)
        } else {
            None
        };

        let ret = unsafe {
            libc::poll(
                poll_fds.as_mut_ptr(),
                poll_fds.len() as libc::nfds_t,
                VOLUME_CHECK_MS as libc::c_int,
            )
        };

        if ret < 0 {
            let err = std::io::Error::last_os_error();
            if err.kind() == std::io::ErrorKind::Interrupted {
                continue;
            }
            break;
        }

        let mut remove_paths = Vec::new();
        let mut collected: Vec<(std::time::SystemTime, u16, bool)> = Vec::new();

        for (idx, path) in dev_keys.iter().enumerate() {
            let revents = poll_fds[idx].revents;
            if (revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL)) != 0 {
                remove_paths.push(path.clone());
                continue;
            }
            if (revents & libc::POLLIN) == 0 {
                continue;
            }
            if let Some(inp) = open_devs.get_mut(path) {
                let is_hotkey = inp.is_hotkey;
                match inp.dev.fetch_events() {
                    Ok(events) => {
                        for ev in events {
                            if let EventSummary::Key(_, key, 1) = ev.destructure() {
                                collected.push((ev.timestamp(), key.code(), is_hotkey));
                            }
                        }
                    }
                    Err(e) => {
                        if e.kind() != std::io::ErrorKind::WouldBlock
                            && e.kind() != std::io::ErrorKind::Interrupted
                        {
                            remove_paths.push(path.clone());
                        }
                    }
                }
            }
        }

        for p in remove_paths {
            if debug {
                eprintln!("Closed disconnected device {}", p.display());
            }
            open_devs.remove(&p);
        }

        if !collected.is_empty() {
            collected.sort_by_key(|(ts, _, _)| *ts);
            for (_, code, is_hotkey) in collected {
                play_state.handle_keypress(
                    code,
                    is_hotkey,
                    &pack,
                    &stream_handle,
                    volume,
                    debug,
                );
            }
        }

        if let Some(idx) = inotify_idx {
            if (poll_fds[idx].revents & libc::POLLIN) != 0 {
                if let Some(ifd) = inotify_fd {
                    if drain_inotify(ifd) {
                        scan_devices(&mut open_devs, debug);
                        rescan_at = Some(Instant::now() + Duration::from_millis(250));
                    }
                }
            }
        }

        if let Some(at) = rescan_at {
            if Instant::now() >= at {
                scan_devices(&mut open_devs, debug);
                rescan_at = if open_devs.is_empty() {
                    Some(Instant::now() + Duration::from_millis(500))
                } else {
                    None
                };
            }
        }

        if !ready_written && !open_devs.is_empty() {
            if let Some(ref rf) = ready_file {
                write_ready_file(rf);
                ready_written = true;
            }
        }

        if last_vol_check.elapsed() >= Duration::from_millis(VOLUME_CHECK_MS) {
            read_volume(&vol_path, &mut vol_mtime, &mut volume);
            last_vol_check = Instant::now();
        }
    }

    if let Some(ifd) = inotify_fd {
        unsafe { libc::close(ifd) };
    }
    if let Some(ref rf) = ready_file {
        let _ = fs::remove_file(rf);
    }
}
