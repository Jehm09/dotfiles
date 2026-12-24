//! Minimal Hyprland socket client: what `hyprctl` does, without spawning processes.

use std::io::{Read, Write};
use std::os::unix::net::UnixStream;

use serde_json::Value;

fn socket_path() -> Result<String, String> { socket("socket") }

/// Event socket (`.socket2.sock`): one `event>>data` line per thing that happens.
pub fn events_path() -> Result<String, String> { socket("socket2") }

fn socket(name: &str) -> Result<String, String> {
    let runtime = std::env::var("XDG_RUNTIME_DIR").map_err(|_| "XDG_RUNTIME_DIR missing")?;
    let instance = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").map_err(|_| "Hyprland is not running (HYPRLAND_INSTANCE_SIGNATURE missing)")?;
    Ok(format!("{runtime}/hypr/{instance}/.{name}.sock"))
}

/// Sends a command (like `hyprctl <command>`) and returns the full reply.
pub fn request(command: &str) -> Result<String, String> {
    let path = socket_path()?;
    let mut stream = UnixStream::connect(&path).map_err(|e| format!("{path}: {e}"))?;
    stream.write_all(command.as_bytes()).map_err(|e| e.to_string())?;
    let mut reply = String::new();
    stream.read_to_string(&mut reply).map_err(|e| e.to_string())?;
    Ok(reply)
}

/// JSON query (`hyprctl -j <query>`).
pub fn json(query: &str) -> Result<Value, String> {
    let reply = request(&format!("j/{query}"))?;
    serde_json::from_str(&reply).map_err(|e| format!("Hyprland reply to {query}: {e}"))
}

/// `hyprctl dispatch <lua>`; Hyprland 0.56+ takes dispatchers as Lua (`hl.dsp.*`).
pub fn dispatch(lua: &str) -> Result<(), String> {
    check(request(&format!("dispatch {lua}"))?)
}

/// `hyprctl eval <lua>`: config functions (`hl.workspace_rule`, `hl.monitor`…).
pub fn eval(lua: &str) -> Result<(), String> {
    check(request(&format!("eval {lua}"))?)
}

fn check(reply: String) -> Result<(), String> {
    let reply = reply.trim();
    if reply.is_empty() || reply == "ok" { Ok(()) } else { Err(reply.to_string()) }
}
