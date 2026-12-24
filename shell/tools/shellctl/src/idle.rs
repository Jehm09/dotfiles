//! `shellctl idle [--config hypridle.conf]`: daemon that keeps hypridle in line with fullscreen and "Keep awake".
//!
//! Since Hyprland 0.56 the idle-inhibit protocol no longer reliably stops hypridle's timeouts
//! (fullscreen games and "Keep awake" didn't keep the screen on). This pauses hypridle (SIGSTOP)
//! while a window is really fullscreen (fullscreen 2; 1 is maximized) or "Keep awake" is on
//! (idle.inhibit in states.json, written by services/Idle.qml), and resumes it (SIGCONT) afterwards.
//! It reacts to Hyprland events and file changes, without polling every few seconds.
//! It also restarts hypridle when its config changes (it doesn't hot reload).

use std::path::{Path, PathBuf};
use std::sync::mpsc;
use std::time::Duration;

use serde_json::Value;

use crate::{hypr, sys};

enum Msg { Hypr, File(PathBuf), Quit }

pub fn run(args: &[String]) -> Result<(), String> {
    let mut config = PathBuf::from(format!("{}/.config/hypr/hypridle.conf", sys::home()));
    let mut it = args.iter();
    while let Some(flag) = it.next() {
        match flag.as_str() {
            "--config" => config = PathBuf::from(it.next().ok_or("missing value for --config")?),
            _ => return Err(format!("unknown argument: {flag}")),
        }
    }
    let states = PathBuf::from(format!("{}/quickshell/states.json", sys::xdg("XDG_STATE_HOME", ".local/state")));

    let Some(lock) = sys::single_instance("idle") else { return Ok(()) };
    sys::catch_stop_signals();

    let (tx, rx) = mpsc::channel::<Msg>();
    let (ftx, frx) = mpsc::channel::<PathBuf>();
    sys::watch_files(vec![config.clone(), states.clone()], ftx)?;
    { let tx = tx.clone(); std::thread::spawn(move || { for p in frx { if tx.send(Msg::File(p)).is_err() { break; } } }); }
    std::thread::spawn(move || hypr_events(tx));

    let mut fullscreen = any_fullscreen();
    let mut keep_awake = keep_awake(&states).unwrap_or(false);
    let mut idle_ticks = 0u32;
    apply(fullscreen || keep_awake);
    loop {
        let msg = rx.recv_timeout(Duration::from_secs(1));
        let timed_out = matches!(msg, Err(mpsc::RecvTimeoutError::Timeout));
        match msg {
            Ok(Msg::Hypr) => fullscreen = any_fullscreen(),
            Ok(Msg::File(p)) if p == states => keep_awake = keep_awake_retry(&states),
            Ok(Msg::File(_)) => {
                std::thread::sleep(Duration::from_millis(150));
                while rx.try_recv().is_ok() {}
                restart_hypridle(&config);
            }
            Ok(Msg::Quit) => break,
            Err(mpsc::RecvTimeoutError::Timeout) => {}
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
        }
        if sys::stop_requested() { break; }
        // With no news, check every 5 s anyway, in case someone relaunched hypridle by hand
        idle_ticks = if timed_out { idle_ticks + 1 } else { 0 };
        if !timed_out || idle_ticks.is_multiple_of(5) { apply(fullscreen || keep_awake); }
    }
    // Nunca dejar hypridle congelado
    for pid in sys::pids_named("hypridle") { sys::signal(pid, libc::SIGCONT); }
    let _ = std::fs::remove_file(lock);
    Ok(())
}

fn any_fullscreen() -> bool {
    hypr::json("clients").ok().and_then(|c| c.as_array().cloned()).unwrap_or_default().iter()
        .any(|c| c.get("fullscreen").and_then(Value::as_i64).unwrap_or(0) >= 2)
}

fn keep_awake(states: &Path) -> Option<bool> {
    let text = std::fs::read_to_string(states).ok()?;
    let json: Value = serde_json::from_str(&text).ok()?;
    Some(json.pointer("/idle/inhibit").and_then(Value::as_bool) == Some(true))
}
/// The file can be read half-written (Idle.qml rewrites it whole): retry for a moment
fn keep_awake_retry(states: &Path) -> bool {
    for _ in 0..5 {
        if let Some(v) = keep_awake(states) { return v; }
        std::thread::sleep(Duration::from_millis(50));
    }
    false
}

fn apply(inhibit: bool) {
    for pid in sys::pids_named("hypridle") {
        let stopped = sys::proc_state(pid) == Some('T');
        if inhibit && !stopped { sys::signal(pid, libc::SIGSTOP); }
        if !inhibit && stopped { sys::signal(pid, libc::SIGCONT); }
    }
}

fn restart_hypridle(config: &Path) {
    if !config.exists() { return; }
    for pid in sys::pids_named("hypridle") {
        // A stopped process ignores SIGTERM until resumed
        sys::signal(pid, libc::SIGCONT);
        sys::signal(pid, libc::SIGTERM);
    }
    for _ in 0..10 {
        if sys::pids_named("hypridle").is_empty() { break; }
        std::thread::sleep(Duration::from_millis(100));
    }
    sys::spawn_detached("hypridle", &["-c", &config.to_string_lossy()]);
    sys::notify("hypridle", "Config reloaded");
    // Give it time to start before pausing it again if needed (the next apply does it)
    std::thread::sleep(Duration::from_millis(300));
}

/// Hyprland events that can change whether something is fullscreen
fn hypr_events(tx: mpsc::Sender<Msg>) {
    use std::io::{BufRead, BufReader};
    let mut failures = 0;
    loop {
        match hypr::events_path().and_then(|p| std::os::unix::net::UnixStream::connect(&p).map_err(|e| e.to_string())) {
            Ok(stream) => {
                failures = 0;
                for line in BufReader::new(stream).lines().map_while(Result::ok) {
                    let event = line.split(">>").next().unwrap_or("");
                    if matches!(event, "fullscreen" | "openwindow" | "closewindow") && tx.send(Msg::Hypr).is_err() { return; }
                }
            }
            Err(_) => failures += 1,
        }
        // Without Hyprland (session closed) there is nothing to watch
        if failures >= 10 { let _ = tx.send(Msg::Quit); return; }
        std::thread::sleep(Duration::from_secs(1));
    }
}
