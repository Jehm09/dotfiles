//! Screen share picker (modules/sharePicker). xdg-desktop-portal-hyprland runs it as
//! `screencopy:custom_picker_binary` (hypr/xdph.conf) with no shellctl arguments: it is detected by its env vars.
//!
//! xdph passes what can be shared in XDPH_*_SHARING_LIST and expects `[SELECTION]<flags>/<what>` on stdout
//! (screen:DP-1 | window:<handle> | workspace-id:<id> | region:DP-1@x,y,w,h; flag `r` = remember). This turns
//! it into JSON, asks the shell to open the window (qs ipc) and waits for its answer in a file. Without the
//! shell it falls back to the stock hyprland-share-picker.

use serde_json::{Value, json};
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use crate::sys;

/// Run by xdph (not by someone by hand with a shellctl subcommand)
pub fn launched_by_portal() -> bool { std::env::var_os("XDPH_OUTPUT_SHARING_LIST").is_some() }

pub fn run(args: &[String]) -> Result<(), String> {
    let allow_token = args.iter().any(|a| a == "--allow-token");
    let dir = PathBuf::from(format!("{}/shell-share", sys::runtime_dir()));
    std::fs::create_dir_all(&dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let request = dir.join("request.json");
    let response = dir.join("response");
    let _ = std::fs::remove_file(&response);

    let env = |k: &str| std::env::var(k).unwrap_or_default();
    let req = json!({
        "allowToken": allow_token,
        "outputs": parse_outputs(&env("XDPH_OUTPUT_SHARING_LIST")),
        "windows": parse_windows(&env("XDPH_WINDOW_SHARING_LIST")),
        "workspaces": parse_workspaces(&env("XDPH_WORKSPACE_SHARING_LIST_V3")),
    });
    sys::write_atomic(&request, &req.to_string())?;

    if !ask_shell(&request) {
        let _ = std::fs::remove_file(&request);
        return fallback(args);
    }
    let choice = wait_response(&response);
    let _ = std::fs::remove_file(&request);
    let _ = std::fs::remove_file(&response);
    // Empty = cancelled: without [SELECTION] xdph cancels the request
    if let Some(c) = choice.filter(|c| !c.is_empty()) { println!("[SELECTION]{c}"); }
    Ok(())
}

fn shell_dir() -> String {
    std::env::var("SHELL_DIR").ok().filter(|d| !d.is_empty())
        .unwrap_or_else(|| format!("{}/quickshell/shell", sys::xdg("XDG_CONFIG_HOME", ".config")))
}

fn ask_shell(request: &Path) -> bool {
    std::process::Command::new("qs")
        .args(["ipc", "-p", &shell_dir(), "call", "sharePicker", "open", &request.to_string_lossy()])
        .stderr(std::process::Stdio::null())
        .output()
        .is_ok_and(|o| o.status.success() && String::from_utf8_lossy(&o.stdout).trim() == "ok")
}

/// The shell writes the answer in one go (rename); if it reloads mid-choice it answers empty at startup
fn wait_response(path: &Path) -> Option<String> {
    let start = Instant::now();
    while start.elapsed() < Duration::from_secs(600) {
        if let Ok(text) = std::fs::read_to_string(path) { return Some(text.trim().to_string()); }
        std::thread::sleep(Duration::from_millis(60));
    }
    None
}

fn fallback(args: &[String]) -> Result<(), String> {
    use std::os::unix::process::CommandExt;
    let err = std::process::Command::new("hyprland-share-picker").args(args).exec();
    Err(format!("hyprland-share-picker: {err}"))
}

// ---------- xdph lists (format from src/shared/ScreencopyShared.cpp, v1.5) ----------

/// Reads `<length>:<text>` (length in bytes) and advances
fn take_sized<'a>(s: &mut &'a [u8]) -> Option<&'a [u8]> {
    let colon = s.iter().position(|&b| b == b':')?;
    let len: usize = std::str::from_utf8(&s[..colon]).ok()?.parse().ok()?;
    let rest = &s[colon + 1..];
    if rest.len() < len { return None; }
    let (text, tail) = rest.split_at(len);
    *s = tail;
    Some(text)
}

fn take_until<'a>(s: &mut &'a [u8], sep: &[u8]) -> Option<&'a [u8]> {
    let pos = s.windows(sep.len()).position(|w| w == sep)?;
    let head = &s[..pos];
    *s = &s[pos + sep.len()..];
    Some(head)
}

fn text(b: &[u8]) -> String { String::from_utf8_lossy(b).into_owned() }

/// `<length>:<name>:<x>:<y>:<w>:<h>;` per monitor, in logical coordinates
fn parse_outputs(list: &str) -> Vec<Value> {
    let mut s = list.as_bytes();
    let mut out = Vec::new();
    while !s.is_empty() {
        let Some(name) = take_sized(&mut s) else { break };
        let Some(rest) = take_until(&mut s, b";") else { break };
        let n: Vec<i64> = text(rest).trim_start_matches(':').split(':').filter_map(|v| v.parse().ok()).collect();
        if n.len() == 4 { out.push(json!({ "name": text(name), "x": n[0], "y": n[1], "w": n[2], "h": n[3] })); }
    }
    out
}

/// `<handle>[HC>]<class>[HT>]<title>[HE>]<Hyprland address in decimal>[HA>]` per window
fn parse_windows(list: &str) -> Vec<Value> {
    list.split("[HA>]").filter(|e| !e.is_empty()).filter_map(|e| {
        let (handle, rest) = e.split_once("[HC>]")?;
        let (class, rest) = rest.split_once("[HT>]")?;
        let (title, addr) = rest.split_once("[HE>]")?;
        // In hex, as Quickshell gives it (HyprlandToplevel.address), to find its preview
        let address = addr.parse::<u64>().ok().filter(|&a| a != 0).map(|a| format!("{a:x}")).unwrap_or_default();
        Some(json!({ "handle": handle, "class": class, "title": title, "address": address }))
    }).collect()
}

/// `<id>[HN>]<length>:<name>[HM>]<n>:` and n times `<length>:<monitor>`, ending with `[HE>]`
fn parse_workspaces(list: &str) -> Vec<Value> {
    let mut s = list.as_bytes();
    let mut out = Vec::new();
    while !s.is_empty() {
        let Some(id) = take_until(&mut s, b"[HN>]") else { break };
        let Some(name) = take_sized(&mut s) else { break };
        let Some(_) = take_until(&mut s, b"[HM>]") else { break };
        let Some(count) = take_until(&mut s, b":").and_then(|c| text(c).parse::<usize>().ok()) else { break };
        let outputs: Vec<String> = (0..count).filter_map(|_| take_sized(&mut s).map(text)).collect();
        let Some(_) = take_until(&mut s, b"[HE>]") else { break };
        out.push(json!({ "id": text(id), "name": text(name), "outputs": outputs }));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lists() {
        let o = parse_outputs("4:DP-3:0:0:2560:1440;4:DP-2:-2560:0:2560:1440;");
        assert_eq!(o.len(), 2);
        assert_eq!(o[1]["x"], -2560);
        let w = parse_windows("12[HC>]kitty[HT>]~/dev[HE>]94532766150912[HA>]7[HC>]a[HT>]b[HE>]0[HA>]");
        assert_eq!(w[0]["address"], "55fa1ff23100");
        assert_eq!(w[1]["address"], "");
        let ws = parse_workspaces("3[HN>]1:1[HM>]1:4:DP-3[HE>]9[HN>]3:a:b[HM>]0:[HE>]");
        assert_eq!(ws.len(), 2);
        assert_eq!(ws[0]["outputs"][0], "DP-3");
        assert_eq!(ws[1]["name"], "a:b");
    }
}
