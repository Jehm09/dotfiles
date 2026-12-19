//! Cliente mínimo del socket de Hyprland: lo mismo que hace `hyprctl`, sin lanzar procesos.

use std::io::{Read, Write};
use std::os::unix::net::UnixStream;

use serde_json::Value;

fn socket_path() -> Result<String, String> { socket("socket") }

/// Socket de eventos (`.socket2.sock`): una línea `evento>>datos` por cada cosa que pasa.
pub fn events_path() -> Result<String, String> { socket("socket2") }

fn socket(name: &str) -> Result<String, String> {
    let runtime = std::env::var("XDG_RUNTIME_DIR").map_err(|_| "falta XDG_RUNTIME_DIR")?;
    let instance = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").map_err(|_| "Hyprland no está corriendo (falta HYPRLAND_INSTANCE_SIGNATURE)")?;
    Ok(format!("{runtime}/hypr/{instance}/.{name}.sock"))
}

/// Manda un comando (como `hyprctl <comando>`) y devuelve la respuesta completa.
pub fn request(command: &str) -> Result<String, String> {
    let path = socket_path()?;
    let mut stream = UnixStream::connect(&path).map_err(|e| format!("{path}: {e}"))?;
    stream.write_all(command.as_bytes()).map_err(|e| e.to_string())?;
    let mut reply = String::new();
    stream.read_to_string(&mut reply).map_err(|e| e.to_string())?;
    Ok(reply)
}

/// Consulta en JSON (`hyprctl -j <consulta>`).
pub fn json(query: &str) -> Result<Value, String> {
    let reply = request(&format!("j/{query}"))?;
    serde_json::from_str(&reply).map_err(|e| format!("respuesta de Hyprland a {query}: {e}"))
}

/// `hyprctl dispatch <lua>`; Hyprland 0.56+ recibe los dispatchers como Lua (`hl.dsp.*`).
pub fn dispatch(lua: &str) -> Result<(), String> {
    check(request(&format!("dispatch {lua}"))?)
}

/// `hyprctl eval <lua>`: funciones de config (`hl.workspace_rule`, `hl.monitor`…).
pub fn eval(lua: &str) -> Result<(), String> {
    check(request(&format!("eval {lua}"))?)
}

fn check(reply: String) -> Result<(), String> {
    let reply = reply.trim();
    if reply.is_empty() || reply == "ok" { Ok(()) } else { Err(reply.to_string()) }
}
