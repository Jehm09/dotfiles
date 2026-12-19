//! `shellctl idle [--config hypridle.conf]`: demonio que reemplaza a idle-inhibit-guard.sh y hypridle-watch.sh.
//!
//! Desde Hyprland 0.56 el protocolo idle-inhibit ya no frena los timeouts de hypridle de forma fiable
//! (juegos a pantalla completa y "Keep awake" no evitaban que se apague la pantalla). Este puente pausa
//! hypridle (SIGSTOP) mientras haya una ventana en pantalla completa real (fullscreen 2; el 1 es
//! maximizado) o "Keep awake" esté prendido (idle.inhibit en states.json, lo escribe services/Idle.qml),
//! y lo reanuda (SIGCONT) al terminar. Reacciona a los eventos de Hyprland y a los cambios de archivos, sin sondear cada pocos segundos.
//! Además reinicia hypridle cuando cambia su config (no se recarga en caliente).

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
            "--config" => config = PathBuf::from(it.next().ok_or("falta el valor de --config")?),
            _ => return Err(format!("argumento desconocido: {flag}")),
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
        // Sin novedades se revisa cada 5 s igual, por si alguien relanzó hypridle por su cuenta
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
/// El archivo puede leerse a medio escribir (Idle.qml lo reescribe entero): se reintenta un momento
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
        // Uno detenido no atiende SIGTERM hasta que se reanuda
        sys::signal(pid, libc::SIGCONT);
        sys::signal(pid, libc::SIGTERM);
    }
    for _ in 0..10 {
        if sys::pids_named("hypridle").is_empty() { break; }
        std::thread::sleep(Duration::from_millis(100));
    }
    sys::spawn_detached("hypridle", &["-c", &config.to_string_lossy()]);
    sys::notify("hypridle", "Configuración recargada");
    // Le da tiempo a arrancar antes de volver a pausarlo si corresponde (lo hace el próximo apply)
    std::thread::sleep(Duration::from_millis(300));
}

/// Eventos de Hyprland que pueden cambiar si hay algo en pantalla completa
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
        // Sin Hyprland (se cerró la sesión) no hay nada que cuidar
        if failures >= 10 { let _ = tx.send(Msg::Quit); return; }
        std::thread::sleep(Duration::from_secs(1));
    }
}
