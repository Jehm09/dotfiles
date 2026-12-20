//! `shellctl mic-button`: el botón de mute de los micrófonos USB que lo mandan como tecla (Razer Seiren X: BTN_0
//! en su interfaz "Consumer Control") alterna el mute de ESE micrófono en PipeWire. El botón no mutea nada por sí
//! solo; su LED sigue al interruptor de captura ALSA, que PipeWire mueve al mutear, así que quedan siempre a la par.
//!
//! El botón y el micrófono se emparejan porque cuelgan del mismo dispositivo USB (sysfs). Si no hay ninguno, o se
//! desconecta, vuelve a buscar cada 5 s. `--list` muestra los botones encontrados y sale.

use std::fs;
use std::os::fd::AsRawFd;
use std::path::{Path, PathBuf};
use std::time::Duration;

use serde_json::Value;

use crate::sys;

const BTN_0: u16 = 0x100;
const EV_KEY: u16 = 1;

/// Botones encontrados: (dispositivo de entrada, número de tarjeta ALSA del micrófono).
fn find_buttons() -> Vec<(PathBuf, String)> {
    let mut out = Vec::new();
    let Ok(entries) = fs::read_dir("/sys/class/input") else { return out };
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().to_string();
        if !name.starts_with("event") { continue; }
        let dev = entry.path().join("device");
        if !has_key(&dev, BTN_0) { continue; }
        if let Some(card) = usb_parent(&dev).and_then(|usb| sound_card(&usb)) {
            out.push((PathBuf::from(format!("/dev/input/{name}")), card));
        }
    }
    out
}

/// Bit `code` del mapa de teclas del dispositivo (palabras hexadecimales, la última = bits 0-63).
fn has_key(dev: &Path, code: u16) -> bool {
    let Ok(text) = fs::read_to_string(dev.join("capabilities/key")) else { return false };
    let words: Vec<&str> = text.split_whitespace().rev().collect();
    let (word, bit) = (code as usize / 64, code as usize % 64);
    words.get(word).and_then(|w| u64::from_str_radix(w, 16).ok()).is_some_and(|w| w & (1 << bit) != 0)
}

/// Sube por sysfs hasta el dispositivo USB (el que tiene idVendor).
fn usb_parent(dev: &Path) -> Option<PathBuf> {
    let mut path = fs::canonicalize(dev).ok()?;
    while path.pop() {
        if path.join("idVendor").exists() { return Some(path); }
    }
    None
}

/// Tarjeta de sonido del mismo dispositivo USB: <usb>/<interfaz>/sound/cardN.
fn sound_card(usb: &Path) -> Option<String> {
    for iface in fs::read_dir(usb).ok()?.flatten() {
        let Ok(cards) = fs::read_dir(iface.path().join("sound")) else { continue };
        for card in cards.flatten() {
            let name = card.file_name().to_string_lossy().to_string();
            if let Some(n) = name.strip_prefix("card") { return Some(n.to_string()); }
        }
    }
    None
}

/// Alterna el mute de la entrada (no monitor) de la tarjeta ALSA `card`.
fn toggle(card: &str) {
    let Ok(out) = std::process::Command::new("pactl").args(["-f", "json", "list", "sources"]).output() else { return };
    let Ok(sources) = serde_json::from_slice::<Value>(&out.stdout) else { return };
    let source = sources.as_array().into_iter().flatten().find(|s| {
        let p = &s["properties"];
        p["alsa.card"].as_str() == Some(card) && p["device.class"].as_str() != Some("monitor")
    });
    match source.and_then(|s| s["name"].as_str()) {
        Some(name) => { let _ = std::process::Command::new("pactl").args(["set-source-mute", name, "toggle"]).status(); }
        None => eprintln!("shellctl mic-button: no hay entrada de PipeWire para la tarjeta {card}"),
    }
}

pub fn run(args: &[String]) -> Result<(), String> {
    if args.first().map(String::as_str) == Some("--list") {
        for (path, card) in find_buttons() { println!("{} → tarjeta {card}", path.display()); }
        return Ok(());
    }
    if !args.is_empty() { return Err("uso: shellctl mic-button [--list]".into()); }
    let Some(pidfile) = sys::single_instance("mic-button") else { return Ok(()) };
    sys::catch_stop_signals();
    while !sys::stop_requested() {
        let files: Vec<(fs::File, String)> = find_buttons().into_iter()
            .filter_map(|(path, card)| fs::File::open(&path).map_err(|e| eprintln!("shellctl mic-button: {}: {e}", path.display())).ok().map(|f| (f, card)))
            .collect();
        if files.is_empty() {
            std::thread::sleep(Duration::from_secs(5));
            continue;
        }
        listen(&files);
    }
    let _ = fs::remove_file(pidfile);
    Ok(())
}

/// Lee los botones hasta que uno se desconecte (error de lectura) o pidan salir.
fn listen(files: &[(fs::File, String)]) {
    let mut fds: Vec<libc::pollfd> = files.iter().map(|(f, _)| libc::pollfd { fd: f.as_raw_fd(), events: libc::POLLIN, revents: 0 }).collect();
    let size = std::mem::size_of::<libc::input_event>();
    let mut buf = vec![0u8; size * 64];
    while !sys::stop_requested() {
        // Cada 5 s se vuelve a buscar: así entra un micrófono que se enchufe mientras tanto
        let n = unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, 5000) };
        if n == 0 { if find_buttons().len() != files.len() { return; } continue; }
        if n < 0 { continue; }   // EINTR (señal)
        for (i, pfd) in fds.iter_mut().enumerate() {
            if pfd.revents == 0 { continue; }
            if pfd.revents & (libc::POLLERR | libc::POLLHUP | libc::POLLNVAL) != 0 { return; }
            let read = unsafe { libc::read(pfd.fd, buf.as_mut_ptr().cast(), buf.len()) };
            if read <= 0 { return; }
            for chunk in buf[..read as usize].chunks_exact(size) {
                let ev: libc::input_event = unsafe { std::ptr::read_unaligned(chunk.as_ptr().cast()) };
                if ev.type_ == EV_KEY && ev.code == BTN_0 && ev.value == 1 { toggle(&files[i].1); }
            }
        }
    }
}
