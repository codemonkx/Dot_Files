use libc::{c_char, c_int, c_void};
use rustfft::{num_complex::Complex, FftPlanner};
use serde::Deserialize;
use std::env;
use std::ffi::CString;
use std::fs;
use std::path::PathBuf;
use std::ptr;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::{Duration, Instant};

const KBD_DIR: &str = "/sys/class/leds/asus::kbd_backlight";
const SAMPLE_RATE: u32 = 48_000;
const CHANNELS: u8 = 1;
const HOP_SAMPLES: usize = 800; // 48000 / 800 = 60 FPS
const FFT_SIZE: usize = 2048;   // 23.4 Hz per bin
const PA_STREAM_RECORD: c_int = 2;
const PA_SAMPLE_FLOAT32LE: c_int = 5;

#[repr(C)]
struct PaSampleSpec {
    format: c_int,
    rate: u32,
    channels: u8,
}

#[repr(C)]
struct PaBufferAttr {
    maxlength: u32,
    tlength: u32,
    prebuf: u32,
    minreq: u32,
    fragsize: u32,
}

#[repr(C)]
struct PaSimple {
    _private: [u8; 0],
}

extern "C" {
    fn pa_simple_new(
        server: *const c_char,
        name: *const c_char,
        dir: c_int,
        dev: *const c_char,
        stream_name: *const c_char,
        ss: *const PaSampleSpec,
        map: *const c_void,
        attr: *const PaBufferAttr,
        error: *mut c_int,
    ) -> *mut PaSimple;

    fn pa_simple_read(
        s: *mut PaSimple,
        data: *mut c_void,
        bytes: usize,
        error: *mut c_int,
    ) -> c_int;

    fn pa_simple_free(s: *mut PaSimple);
}

struct PulseMonitor {
    handle: *mut PaSimple,
}

impl PulseMonitor {
    fn open() -> Option<Self> {
        let app_name = CString::new("rgb-music-sync").ok()?;
        let dev = CString::new("@DEFAULT_MONITOR@").ok()?;
        let stream_name = CString::new("bass-sync").ok()?;
        let ss = PaSampleSpec {
            format: PA_SAMPLE_FLOAT32LE,
            rate: SAMPLE_RATE,
            channels: CHANNELS,
        };
        let frag = (HOP_SAMPLES * std::mem::size_of::<f32>()) as u32;
        let attr = PaBufferAttr {
            maxlength: frag * 4,
            tlength: u32::MAX,
            prebuf: u32::MAX,
            minreq: u32::MAX,
            fragsize: frag,
        };
        let mut err: c_int = 0;
        let handle = unsafe {
            pa_simple_new(
                ptr::null(),
                app_name.as_ptr(),
                PA_STREAM_RECORD,
                dev.as_ptr(),
                stream_name.as_ptr(),
                &ss,
                ptr::null(),
                &attr,
                &mut err,
            )
        };
        if handle.is_null() {
            None
        } else {
            Some(Self { handle })
        }
    }

    fn read_hop(&mut self, buf: &mut [f32]) -> bool {
        let mut err: c_int = 0;
        let rc = unsafe {
            pa_simple_read(
                self.handle,
                buf.as_mut_ptr() as *mut c_void,
                std::mem::size_of_val(buf),
                &mut err,
            )
        };
        rc >= 0
    }
}

impl Drop for PulseMonitor {
    fn drop(&mut self) {
        if !self.handle.is_null() {
            unsafe { pa_simple_free(self.handle) };
        }
    }
}

#[derive(Deserialize)]
struct RgbStateFile {
    r: Option<i64>,
    g: Option<i64>,
    b: Option<i64>,
}

fn state_file_path() -> PathBuf {
    let home = env::var("HOME").unwrap_or_else(|_| "/tmp".to_string());
    PathBuf::from(home).join(".cache/quickshell/kbd_rgb.json")
}

fn read_base_rgb(path: &PathBuf) -> (u8, u8, u8) {
    if let Ok(text) = fs::read_to_string(path) {
        if let Ok(parsed) = serde_json::from_str::<RgbStateFile>(&text) {
            let r = parsed.r.unwrap_or(122).clamp(0, 255) as u8;
            let g = parsed.g.unwrap_or(162).clamp(0, 255) as u8;
            let b = parsed.b.unwrap_or(247).clamp(0, 255) as u8;
            return (r, g, b);
        }
    }
    (122, 162, 247)
}

fn ensure_max_brightness() {
    let max_path = PathBuf::from(KBD_DIR).join("max_brightness");
    let bri_path = PathBuf::from(KBD_DIR).join("brightness");
    let max_val = fs::read_to_string(max_path)
        .ok()
        .and_then(|s| s.trim().parse::<u32>().ok())
        .unwrap_or(3);
    let _ = fs::write(bri_path, format!("{}\n", max_val));
}

fn write_kbd_rgb(r: u8, g: u8, b: u8) {
    let mode_path = PathBuf::from(KBD_DIR).join("kbd_rgb_mode");
    let _ = fs::write(mode_path, format!("1 0 {} {} {} 1\n", r, g, b));
}

fn main() {
    let running = Arc::new(AtomicBool::new(true));
    {
        let r = Arc::clone(&running);
        let _ = ctrlc::set_handler(move || {
            r.store(false, Ordering::SeqCst);
        });
    }

    ensure_max_brightness();

    let state_path = state_file_path();
    let mut base_rgb = read_base_rgb(&state_path);
    let mut last_state_check = Instant::now();
    let mut last_written: Option<(u8, u8, u8)> = None;

    let mut planner = FftPlanner::<f32>::new();
    let fft = planner.plan_fft_forward(FFT_SIZE);

    let hann: Vec<f32> = (0..FFT_SIZE)
        .map(|i| {
            let phase = 2.0 * std::f32::consts::PI * (i as f32) / ((FFT_SIZE - 1) as f32);
            0.5 * (1.0 - phase.cos())
        })
        .collect();

    let mut ring = vec![0.0_f32; FFT_SIZE];
    let mut hop = vec![0.0_f32; HOP_SAMPLES];
    let mut spectrum = vec![Complex { re: 0.0_f32, im: 0.0_f32 }; FFT_SIZE];

    let mut smooth_pct: f32 = 0.0;
    // Adaptive reference peak decays slowly so quiet tracks still react nicely without clipping
    let mut running_ref: f32 = 0.18;

    while running.load(Ordering::Relaxed) {
        let Some(mut monitor) = PulseMonitor::open() else {
            thread::sleep(Duration::from_millis(500));
            continue;
        };

        while running.load(Ordering::Relaxed) {
            if !monitor.read_hop(&mut hop) {
                break;
            }

            if last_state_check.elapsed() >= Duration::from_millis(500) {
                base_rgb = read_base_rgb(&state_path);
                last_state_check = Instant::now();
            }

            ring.copy_within(HOP_SAMPLES..FFT_SIZE, 0);
            ring[FFT_SIZE - HOP_SAMPLES..].copy_from_slice(&hop);

            let mut max_abs: f32 = 0.0;
            for &s in &hop {
                let a = s.abs();
                if a > max_abs {
                    max_abs = a;
                }
            }

            if max_abs < 1e-4 {
                smooth_pct *= 0.55;
                if smooth_pct < 0.015 {
                    smooth_pct = 0.0;
                }
            } else {
                for i in 0..FFT_SIZE {
                    spectrum[i] = Complex {
                        re: ring[i] * hann[i],
                        im: 0.0,
                    };
                }
                fft.process(&mut spectrum);

                // Bass bins 1..=8 (~23 Hz .. ~187 Hz) normalised per window
                let scale = 2.0 / (FFT_SIZE as f32 * 0.5);
                let mut bass_energy: f32 = 0.0;
                for bin in &spectrum[1..=8] {
                    let mag = bin.norm() * scale;
                    bass_energy += mag;
                }
                // Average weighted + peak emphasis across sub-bass/bass
                let level = bass_energy * 0.35;

                if level > running_ref {
                    running_ref = running_ref * 0.65 + level * 0.35;
                } else {
                    running_ref = (running_ref * 0.996).max(0.08);
                }

                let norm = (level / running_ref).clamp(0.0, 1.0);
                let bass_pct = norm * 100.0;

                if bass_pct >= 2.0 {
                    let target = (bass_pct / 100.0).powf(1.15);
                    if target > smooth_pct {
                        smooth_pct = target;
                    } else {
                        smooth_pct = 0.45 * smooth_pct + 0.55 * target;
                    }
                } else {
                    smooth_pct *= 0.55;
                    if smooth_pct < 0.015 {
                        smooth_pct = 0.0;
                    }
                }
            }

            let out_r = ((base_rgb.0 as f32) * smooth_pct).round().clamp(0.0, 255.0) as u8;
            let out_g = ((base_rgb.1 as f32) * smooth_pct).round().clamp(0.0, 255.0) as u8;
            let out_b = ((base_rgb.2 as f32) * smooth_pct).round().clamp(0.0, 255.0) as u8;

            if last_written != Some((out_r, out_g, out_b)) {
                write_kbd_rgb(out_r, out_g, out_b);
                last_written = Some((out_r, out_g, out_b));
            }
        }

        if running.load(Ordering::Relaxed) {
            thread::sleep(Duration::from_millis(500));
        }
    }
}
