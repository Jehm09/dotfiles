//! `shellctl tray rescan`: vuelve a registrar en el tray los íconos que quedaron huérfanos.
//!
//! El tray (StatusNotifierWatcher) es el shell que esté corriendo. Al cambiar de shell (`./dev`), el
//! nuevo empieza con la lista vacía: las apps con libayatana (Steam…) se vuelven a registrar solas, pero
//! Electron (Discord, etc.) solo lo hace al arrancar y su ícono desaparece. Este comando busca en el bus
//! de sesión quién publica /StatusNotifierItem y lo registra en el tray actual en su nombre.

use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

const WATCHER: [&str; 3] = ["org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher"];

pub fn run(args: &[String]) -> Result<(), String> {
    if args.first().map(String::as_str) != Some("rescan") { return Err("uso: shellctl tray rescan [--dry-run]".into()); }
    let dry_run = args.iter().any(|a| a == "--dry-run");

    let registered = busctl(&["get-property", WATCHER[0], WATCHER[1], WATCHER[2], "RegisteredStatusNotifierItems"])
        .ok_or("no hay tray corriendo (StatusNotifierWatcher)")?;
    let names: Vec<String> = quoted(&busctl(&["call", "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames"]).unwrap_or_default())
        .into_iter().filter(|n| n.starts_with(':')).collect();
    // Ya registrados como ":1.79" o ":1.79/ruta"
    let known: Vec<String> = quoted(&registered).iter().map(|i| i.split('/').next().unwrap_or("").to_string()).collect();
    let candidates: Vec<String> = names.into_iter().filter(|n| !known.contains(n)).collect();

    // Algunas apps tardan en contestar (o no contestan): se pregunta a todas a la vez, con tope de 1 s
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
        if dry_run { println!("registraría {name}"); continue; }
        if busctl(&["call", WATCHER[0], WATCHER[1], WATCHER[2], "RegisterStatusNotifierItem", "s", &name]).is_none() {
            eprintln!("shellctl: no se pudo registrar {name}");
        }
    }
    Ok(())
}

fn busctl(args: &[&str]) -> Option<String> {
    let out = Command::new("busctl").arg("--user").args(args).stderr(Stdio::null()).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

/// Las cadenas entre comillas de una respuesta de busctl (`as 2 "a" "b"`)
fn quoted(text: &str) -> Vec<String> {
    text.split('"').skip(1).step_by(2).map(str::to_string).collect()
}
