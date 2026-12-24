//! `shellctl tray rescan`: re-registers orphaned tray icons.
//!
//! The tray (StatusNotifierWatcher) is whichever shell is running. After switching shells (`./dev`) the
//! new one starts with an empty list: libayatana apps (Steam…) re-register on their own, but Electron
//! (Discord, etc.) only does it at startup and its icon disappears. This finds who publishes
//! /StatusNotifierItem on the session bus and registers it with the current tray on its behalf.

use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

const WATCHER: [&str; 3] = ["org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher"];

pub fn run(args: &[String]) -> Result<(), String> {
    if args.first().map(String::as_str) != Some("rescan") { return Err("usage: shellctl tray rescan [--dry-run]".into()); }
    let dry_run = args.iter().any(|a| a == "--dry-run");

    let registered = busctl(&["get-property", WATCHER[0], WATCHER[1], WATCHER[2], "RegisteredStatusNotifierItems"])
        .ok_or("no tray running (StatusNotifierWatcher)")?;
    let names: Vec<String> = quoted(&busctl(&["call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames"]).unwrap_or_default())
        .into_iter().filter(|n| n.starts_with(':')).collect();
    // Already registered as ":1.79" or ":1.79/path"
    let known: Vec<String> = quoted(&registered).iter().map(|i| i.split('/').next().unwrap_or("").to_string()).collect();
    let candidates: Vec<String> = names.into_iter().filter(|n| !known.contains(n)).collect();

    // Some apps answer slowly (or never): ask all of them at once, with a 1 s cap
    let probes: Vec<_> = candidates.iter().map(|name| {
        let child = Command::new("busctl").args(["--user", "get-property", name, "/StatusNotifierItem", "org.kde.StatusNotifierItem", "Id"])
            .stdout(Stdio::piped()).stderr(Stdio::null()).spawn();
        (name.clone(), child)
    }).collect();
    let deadline = Instant::now() + Duration::from_secs(1);
    for (name, child) in probes {
        let Ok(mut child) = child else { continue };
        let ok = loop {
            match child.try_wait() {
                Ok(Some(status)) => break status.success(),
                Ok(None) if Instant::now() < deadline => std::thread::sleep(Duration::from_millis(10)),
                _ => { let _ = child.kill(); let _ = child.wait(); break false; }
            }
        };
        if !ok { continue; }
        if dry_run { println!("would register {name}"); continue; }
        if busctl(&["call", WATCHER[0], WATCHER[1], WATCHER[2], "RegisterStatusNotifierItem", "s", &name]).is_none() {
            eprintln!("shellctl: could not register {name}");
        }
    }
    Ok(())
}

fn busctl(args: &[&str]) -> Option<String> {
    let out = Command::new("busctl").arg("--user").args(args).stderr(Stdio::null()).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

/// Quoted strings from a busctl reply (`as 2 "a" "b"`)
fn quoted(text: &str) -> Vec<String> {
    text.split('"').skip(1).step_by(2).map(str::to_string).collect()
}
