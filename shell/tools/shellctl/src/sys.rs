//! System helpers for the daemons: XDG paths, watched files (inotify), processes by name,
//! signals and single instance.

use std::collections::HashMap;
use std::ffi::CString;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::Sender;

pub fn home() -> String { std::env::var("HOME").unwrap_or_default() }

pub fn xdg(var: &str, fallback: &str) -> String {
    std::env::var(var).ok().filter(|v| !v.is_empty()).unwrap_or_else(|| format!("{}/{fallback}", home()))
}

pub fn runtime_dir() -> String {
    std::env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| format!("/run/user/{}", unsafe { libc::getuid() }))
}

/// Atomic write: to a .tmp, then rename.
pub fn write_atomic(path: &Path, text: &str) -> Result<(), String> {
    let tmp = path.with_extension("tmp");
    std::fs::write(&tmp, text).map_err(|e| format!("{}: {e}", tmp.display()))?;
    std::fs::rename(&tmp, path).map_err(|e| format!("{}: {e}", path.display()))
}

// ---------- watched files ----------

/// Sends on `tx` whenever one of `files` is written, created or replaced (rename). Their folders are
/// watched because editors and `jq > tmp && mv` replace the file instead of writing it.
pub fn watch_files(files: Vec<PathBuf>, tx: Sender<PathBuf>) -> Result<(), String> {
    let fd = unsafe { libc::inotify_init1(libc::IN_CLOEXEC) };
    if fd < 0 { return Err("inotify_init1 failed".into()); }
    let mut dirs: HashMap<i32, PathBuf> = HashMap::new();
    for dir in files.iter().filter_map(|f| f.parent()) {
        if dirs.values().any(|d| d == dir) { continue; }
        let Ok(c) = CString::new(dir.as_os_str().as_encoded_bytes()) else { continue };
        let wd = unsafe { libc::inotify_add_watch(fd, c.as_ptr(), libc::IN_CLOSE_WRITE | libc::IN_MOVED_TO | libc::IN_CREATE) };
        if wd < 0 { eprintln!("shellctl: cannot watch {}", dir.display()); continue; }
        dirs.insert(wd, dir.to_path_buf());
    }
    std::thread::spawn(move || {
        let mut buf = [0u8; 8192];
        loop {
            let n = unsafe { libc::read(fd, buf.as_mut_ptr().cast(), buf.len()) };
            if n <= 0 { break; }
            let mut off = 0usize;
            while off + 16 <= n as usize {
                let wd = i32::from_ne_bytes(buf[off..off + 4].try_into().unwrap());
                let len = u32::from_ne_bytes(buf[off + 12..off + 16].try_into().unwrap()) as usize;
                let raw = &buf[off + 16..off + 16 + len];
                let name = String::from_utf8_lossy(&raw[..raw.iter().position(|&b| b == 0).unwrap_or(len)]).into_owned();
                off += 16 + len;
                if let Some(dir) = dirs.get(&wd) {
                    let path = dir.join(&name);
                    if files.contains(&path) && tx.send(path).is_err() { return; }
                }
            }
        }
    });
    Ok(())
}

// ---------- processes ----------

pub fn pids_named(name: &str) -> Vec<i32> {
    let Ok(entries) = std::fs::read_dir("/proc") else { return Vec::new() };
    entries.filter_map(|e| e.ok()?.file_name().to_str()?.parse::<i32>().ok())
        .filter(|pid| std::fs::read_to_string(format!("/proc/{pid}/comm")).is_ok_and(|c| c.trim_end() == name))
        .collect()
}

/// Process state (R, S, T = stopped…), from /proc/<pid>/stat.
pub fn proc_state(pid: i32) -> Option<char> {
    let stat = std::fs::read_to_string(format!("/proc/{pid}/stat")).ok()?;
    stat[stat.rfind(')')? + 1..].trim_start().chars().next()
}

pub fn signal(pid: i32, sig: i32) { unsafe { libc::kill(pid, sig); } }

// ---------- signals and single instance ----------

static STOP: AtomicBool = AtomicBool::new(false);
extern "C" fn on_signal(_: libc::c_int) { STOP.store(true, Ordering::SeqCst); }

/// SIGTERM/SIGINT/SIGHUP don't kill the process: they set `stop_requested()` so it can clean up and exit.
pub fn catch_stop_signals() {
    for sig in [libc::SIGTERM, libc::SIGINT, libc::SIGHUP] {
        unsafe { libc::signal(sig, on_signal as *const () as libc::sighandler_t); }
    }
}
pub fn stop_requested() -> bool { STOP.load(Ordering::SeqCst) }

/// Pid file in XDG_RUNTIME_DIR. Returns None if another shellctl with the same name is already running.
pub fn single_instance(name: &str) -> Option<PathBuf> {
    let path = PathBuf::from(format!("{}/shellctl-{name}.pid", runtime_dir()));
    let me = std::process::id() as i32;
    if let Some(pid) = std::fs::read_to_string(&path).ok().and_then(|s| s.trim().parse::<i32>().ok()) {
        let alive = std::fs::read_to_string(format!("/proc/{pid}/comm")).is_ok_and(|c| c.trim_end() == "shellctl");
        if alive && pid != me { return None; }
    }
    std::fs::write(&path, me.to_string()).ok()?;
    Some(path)
}

/// Runs a program detached from this process (own session, no terminal), like `setsid cmd &`.
pub fn spawn_detached(program: &str, args: &[&str]) {
    use std::os::unix::process::CommandExt;
    let mut cmd = std::process::Command::new(program);
    cmd.args(args).stdin(std::process::Stdio::null()).stdout(std::process::Stdio::null()).stderr(std::process::Stdio::null());
    unsafe { cmd.pre_exec(|| { libc::setsid(); Ok(()) }); }
    if let Err(e) = cmd.spawn() { eprintln!("shellctl: {program}: {e}"); }
}

pub fn notify(title: &str, body: &str) {
    let _ = std::process::Command::new("notify-send").args([title, body, "-t", "2000"]).status();
}
