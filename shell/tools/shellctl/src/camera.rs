//! `shellctl camera`: USB cameras (video class), who uses them, and turning them off without unplugging.
//!
//!   shellctl camera watch          one JSON line per change: cameras, whether they're on and who has them open
//!   shellctl camera set ID on|off  binds/unbinds only the video interfaces (the mic keeps working); ID = "9-4"
//!   shellctl camera steady-fps ID on|off  on: steady fps even in low light (turns off exposure_dynamic_framerate)
//!   shellctl camera hdr ID on|off  Razer Kiyo Pro HDR (with HDR the camera tops out at 30 fps)
//!
//! Who uses it: inotify reports every open/close of /dev/videoN (root's too), then /proc/*/fd is searched
//! for who has it open. Other users' processes don't let us read their fds: if open/close say it's still
//! open and nobody shows up, it's reported as a system process. If PipeWire has it, the real app is looked
//! up in `pw-dump` (links from that camera's v4l2 node).
//! Turning off writes 0 to `authorized` on each video interface; packages/udev/70-camera-toggle.rules
//! lets the video group write it.

use std::collections::{BTreeMap, HashMap};
use std::ffi::CString;
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use serde_json::{Value, json};

use crate::sys;

const USB: &str = "/sys/bus/usb/devices";
const VIDEO_CLASS: &str = "0e";

struct Camera {
    id: String,              // dispositivo USB, p. ej. "9-4"
    path: PathBuf,
    key: String,             // vendor:product, to remember which one was turned off
    name: String,
    interfaces: Vec<PathBuf>,
    nodes: Vec<String>,      // /dev/videoN
}

/// USB cameras: devices with some video-class interface. They still show up when off (the interface
/// exists without a driver), they only lose their /dev/videoN.
fn cameras() -> Vec<Camera> {
    let mut by_dev: BTreeMap<String, Camera> = BTreeMap::new();
    let Ok(entries) = fs::read_dir(USB) else { return Vec::new() };
    for entry in entries.flatten() {
        let iface = entry.file_name().to_string_lossy().to_string();
        let Some((dev, _)) = iface.split_once(':') else { continue };
        let path = entry.path();
        if read(&path.join("bInterfaceClass")).as_deref() != Some(VIDEO_CLASS) { continue; }
        let devpath = Path::new(USB).join(dev);
        let cam = by_dev.entry(dev.to_string()).or_insert_with(|| Camera {
            id: dev.to_string(),
            path: devpath.clone(),
            key: format!("{}:{}", read(&devpath.join("idVendor")).unwrap_or_default(), read(&devpath.join("idProduct")).unwrap_or_default()),
            name: read(&devpath.join("product")).unwrap_or_else(|| "Camera".into()),
            interfaces: Vec::new(),
            nodes: Vec::new(),
        });
        if let Ok(nodes) = fs::read_dir(path.join("video4linux")) {
            cam.nodes.extend(nodes.flatten().map(|n| format!("/dev/{}", n.file_name().to_string_lossy())));
        }
        cam.interfaces.push(path);
    }
    let mut out: Vec<Camera> = by_dev.into_values().collect();
    for c in &mut out { c.nodes.sort(); c.interfaces.sort(); }
    out
}

fn read(path: &Path) -> Option<String> { fs::read_to_string(path).ok().map(|s| s.trim().to_string()) }

/// On = authorized and with a driver (its /dev/videoN exist). Authorized without a driver is useless: counts as off.
fn enabled(cam: &Camera) -> bool {
    !cam.nodes.is_empty() && cam.interfaces.iter().all(|i| read(&i.join("authorized")).as_deref() != Some("0"))
}

/// Streaming: the streaming interface moves to an alt setting other than 0 (isochronous cameras).
fn streaming(cam: &Camera) -> bool { cam.interfaces.iter().any(|i| read(&i.join("bAlternateSetting")).is_some_and(|a| a != "0")) }

/// Processes (readable ones) with any of `nodes` open.
fn holders(nodes: &[String]) -> Vec<i32> {
    let Ok(procs) = fs::read_dir("/proc") else { return Vec::new() };
    procs.flatten().filter_map(|p| p.file_name().to_str()?.parse::<i32>().ok()).filter(|&pid| holds(pid, nodes)).collect()
}

fn holds(pid: i32, nodes: &[String]) -> bool {
    fs::read_dir(format!("/proc/{pid}/fd")).ok().into_iter().flatten().flatten()
        .any(|fd| fs::read_link(fd.path()).is_ok_and(|t| nodes.iter().any(|n| t.as_os_str() == n.as_str())))
}

fn comm(pid: i32) -> String { read(Path::new(&format!("/proc/{pid}/comm"))).unwrap_or_default() }

fn exe(pid: i32) -> String {
    fs::read_link(format!("/proc/{pid}/exe")).ok()
        .and_then(|p| p.file_name().map(|n| n.to_string_lossy().to_string()))
        .unwrap_or_default()
}

/// Apps getting the image from PipeWire through the v4l2 node of `nodes`.
fn pipewire_consumers(nodes: &[String]) -> Vec<Value> {
    let Ok(out) = std::process::Command::new("pw-dump").output() else { return Vec::new() };
    let Ok(Value::Array(objs)) = serde_json::from_slice::<Value>(&out.stdout) else { return Vec::new() };
    let props = |o: &Value| o["info"]["props"].clone();
    let by_id: HashMap<i64, &Value> = objs.iter().filter_map(|o| Some((o["id"].as_i64()?, o))).collect();
    let sources: Vec<i64> = objs.iter()
        .filter(|o| o["type"] == "PipeWire:Interface:Node")
        .filter(|o| props(o)["api.v4l2.path"].as_str().is_some_and(|p| nodes.iter().any(|n| n == p)))
        .filter_map(|o| o["id"].as_i64()).collect();
    let mut users: Vec<Value> = Vec::new();
    for link in objs.iter().filter(|o| o["type"] == "PipeWire:Interface:Link") {
        let info = &link["info"];
        if !info["output-node-id"].as_i64().is_some_and(|id| sources.contains(&id)) { continue; }
        let Some(node) = info["input-node-id"].as_i64().and_then(|id| by_id.get(&id)) else { continue };
        let np = props(node);
        let cp = np["client.id"].as_i64().and_then(|id| by_id.get(&id)).map(|c| props(c)).unwrap_or(Value::Null);
        let pick = |k: &str| np[k].as_str().or(cp[k].as_str()).map(str::to_string);
        let pid = pick("application.process.id").and_then(|p| p.parse::<i64>().ok())
            .or(cp["pipewire.sec.pid"].as_i64()).unwrap_or(0);
        let user = json!({
            "pid": pid,
            "name": pick("application.process.binary").or(pick("application.name")).unwrap_or_else(|| "PipeWire".into()),
            "title": pick("application.name").unwrap_or_default(),
            "system": false,
            "via": "pipewire",
        });
        if !users.iter().any(|u| u["pid"] == user["pid"] && u["name"] == user["name"]) { users.push(user); }
    }
    users
}

struct Watcher {
    fd: i32,
    nodes: HashMap<i32, String>,    // wd → /dev/videoN
    opens: HashMap<String, i64>,    // open - close per node (since watching started)
    ghost: HashMap<String, Instant>, // since when it streams with nobody holding it open
}

impl Watcher {
    fn new() -> Result<Self, String> {
        let fd = unsafe { libc::inotify_init1(libc::IN_CLOEXEC | libc::IN_NONBLOCK) };
        if fd < 0 { return Err("inotify_init1 failed".into()); }
        let dev = CString::new("/dev").unwrap();
        unsafe { libc::inotify_add_watch(fd, dev.as_ptr(), libc::IN_CREATE | libc::IN_DELETE); }
        Ok(Self { fd, nodes: HashMap::new(), opens: HashMap::new(), ghost: HashMap::new() })
    }

    /// Watches the /dev/videoN that exist now (inotify drops the ones that vanish: IN_IGNORED).
    fn follow(&mut self, nodes: &[String]) {
        for node in nodes {
            if self.nodes.values().any(|n| n == node) { continue; }
            let Ok(c) = CString::new(node.as_str()) else { continue };
            let wd = unsafe { libc::inotify_add_watch(self.fd, c.as_ptr(), libc::IN_OPEN | libc::IN_CLOSE) };
            if wd >= 0 { self.nodes.insert(wd, node.clone()); }
        }
    }

    /// Waits for events until `timeout`. Returns true if any of them matters.
    fn wait(&mut self, timeout: Duration) -> bool {
        let mut pfd = libc::pollfd { fd: self.fd, events: libc::POLLIN, revents: 0 };
        if unsafe { libc::poll(&mut pfd, 1, timeout.as_millis() as i32) } <= 0 { return false; }
        let mut buf = [0u8; 8192];
        let mut relevant = false;
        loop {
            let n = unsafe { libc::read(self.fd, buf.as_mut_ptr().cast(), buf.len()) };
            if n <= 0 { break; }
            let mut off = 0usize;
            while off + 16 <= n as usize {
                let wd = i32::from_ne_bytes(buf[off..off + 4].try_into().unwrap());
                let mask = u32::from_ne_bytes(buf[off + 4..off + 8].try_into().unwrap());
                let len = u32::from_ne_bytes(buf[off + 12..off + 16].try_into().unwrap()) as usize;
                let raw = &buf[off + 16..off + 16 + len];
                let name = String::from_utf8_lossy(&raw[..raw.iter().position(|&b| b == 0).unwrap_or(len)]).into_owned();
                off += 16 + len;
                if mask & libc::IN_Q_OVERFLOW != 0 { self.opens.clear(); relevant = true; continue; }
                if let Some(node) = self.nodes.get(&wd).cloned() {
                    let count = self.opens.entry(node.clone()).or_insert(0);
                    if mask & libc::IN_OPEN != 0 { *count += 1; relevant = true; }
                    if mask & libc::IN_CLOSE != 0 { *count = (*count - 1).max(0); relevant = true; }
                    if mask & libc::IN_IGNORED != 0 { self.nodes.remove(&wd); self.opens.remove(&node); }
                } else if name.starts_with("video") {
                    relevant = true;
                }
            }
        }
        relevant
    }
}

/// Parent process (the Settings test is an ffmpeg child of the shell: it counts as the shell)
fn parent(pid: i32) -> i32 {
    let stat = fs::read_to_string(format!("/proc/{pid}/stat")).unwrap_or_default();
    // "pid (comm) state ppid ...": comm can contain spaces, so cut from the last ')'
    stat.rsplit_once(')').and_then(|(_, rest)| rest.split_whitespace().nth(1)?.parse().ok()).unwrap_or(0)
}

/// Current state. The bool asks to look again soon (an ownerless stream may just be the close).
fn snapshot(w: &mut Watcher) -> (Value, bool) {
    let me = unsafe { libc::getppid() };
    let cams = cameras();
    let all: Vec<String> = cams.iter().flat_map(|c| c.nodes.clone()).collect();
    w.follow(&all);
    let pids = if all.is_empty() { Vec::new() } else { holders(&all) };
    let mut recheck = false;
    let list: Vec<Value> = cams.iter().map(|cam| {
        let mine: Vec<i32> = pids.iter().copied().filter(|&p| holds(p, &cam.nodes)).collect();
        let mut users: Vec<Value> = Vec::new();
        // shellctl itself (opens it briefly to apply HDR or steady fps) is not a camera use
        let mut ours = false;
        for pid in &mine {
            let (c, e) = (comm(*pid), exe(*pid));
            if c == "shellctl" { ours = true; continue; }
            if matches!(c.as_str(), "pipewire" | "wireplumber") {
                let via = pipewire_consumers(&cam.nodes);
                if via.is_empty() { users.push(json!({ "pid": pid, "name": "PipeWire", "system": false, "via": "pipewire" })); }
                users.extend(via);
            } else {
                users.push(json!({ "pid": pid, "name": if e.is_empty() { c } else { e }, "system": false, "shell": *pid == me || parent(*pid) == me }));
            }
        }
        let opened = cam.nodes.iter().map(|n| w.opens.get(n).copied().unwrap_or(0)).sum::<i64>();
        // The interface keeps streaming ~1 s after the last close: only count it if it lasts longer
        let ghost = if users.is_empty() && streaming(cam) {
            let since = *w.ghost.entry(cam.id.clone()).or_insert_with(Instant::now);
            if since.elapsed() < Duration::from_millis(1500) { recheck = true; false } else { true }
        } else { w.ghost.remove(&cam.id); false };
        // Open (per inotify) or streaming with nobody visible: another user's process (root)
        if users.is_empty() && !ours && (opened > 0 || ghost) {
            users.push(json!({ "pid": 0, "name": "", "system": true }));
        }
        json!({ "id": cam.id, "key": cam.key, "name": cam.name, "enabled": enabled(cam), "nodes": cam.nodes, "users": users,
                "hdr": hdr_unit(cam).is_some(),
                // Changes on every reconnect even on the same port: the shell reapplies HDR and steady fps
                "devnum": fs::read_to_string(cam.path.join("devnum")).map(|s| s.trim().to_string()).unwrap_or_default() })
    }).collect();
    (json!({ "cameras": list }), recheck)
}

fn watch() -> Result<(), String> {
    sys::catch_stop_signals();
    let mut w = Watcher::new()?;
    let mut last = String::new();
    let mut due: Option<Instant> = Some(Instant::now());
    let mut periodic = Instant::now();
    while !sys::stop_requested() {
        let timeout = due.map(|d| d.saturating_duration_since(Instant::now())).unwrap_or(Duration::from_secs(5));
        // Things that open and close right away (udev, PipeWire enumerating, apps reading formats) don't
        // notify: wait for 0.7 s without events.
        if w.wait(timeout) { due = Some(Instant::now() + Duration::from_millis(700)); continue; }
        let now = Instant::now();
        let ready = due.is_some_and(|d| now >= d);
        if !ready && now.duration_since(periodic) < Duration::from_secs(5) { continue; }
        due = None;
        periodic = now;

        let (state, recheck) = snapshot(&mut w);
        if recheck { due = Some(now + Duration::from_millis(600)); }
        let text = state.to_string();
        if text != last {
            println!("{text}");
            use std::io::Write;
            if std::io::stdout().flush().is_err() { break; }   // the shell quit
            last = text;
        }
    }
    Ok(())
}

fn set(id: &str, on: bool) -> Result<(), String> {
    let cam = cameras().into_iter().find(|c| c.id == id || c.key == id).ok_or(format!("no camera {id}"))?;
    let needs_rule = |file: &Path, e: std::io::Error| format!("{}: {e} (udev rule missing: setup post --only hwfix)", file.display());
    for iface in &cam.interfaces {
        let file = iface.join("authorized");
        if read(&file).as_deref() == Some(if on { "1" } else { "0" }) { continue; }
        fs::write(&file, if on { "1" } else { "0" }).map_err(|e| needs_rule(&file, e))?;
    }
    if !on { return Ok(()); }
    // Re-authorizing doesn't bind the driver by itself: ask uvcvideo for the control interface (the first);
    // it takes the streaming one. Wait a bit in case the kernel does it on its own.
    std::thread::sleep(Duration::from_millis(300));
    let Some(control) = cam.interfaces.first() else { return Ok(()) };
    if control.join("driver").exists() { return Ok(()); }
    let bind = Path::new("/sys/bus/usb/drivers/uvcvideo/bind");
    let name = control.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default();
    fs::write(bind, &name).map_err(|e| needs_rule(bind, e))
}

// VIDIOC_S_CTRL = _IOWR('V', 28, struct v4l2_control { u32 id; s32 value }) and the "Exposure, Dynamic
// Framerate" control (V4L2_CID_EXPOSURE_AUTO_PRIORITY): at 1 the camera lengthens exposure in low light and drops fps.
const VIDIOC_S_CTRL: libc::c_ulong = 0xC008_561C;
const CID_EXPOSURE_AUTO_PRIORITY: u32 = 0x009a_0903;

fn steady_fps(id: &str, on: bool) -> Result<(), String> {
    use std::os::fd::AsRawFd;
    let cam = cameras().into_iter().find(|c| c.id == id || c.key == id).ok_or(format!("no camera {id}"))?;
    // The metadata node (the second /dev/videoN) lacks the control: one accepting it is enough
    let mut done = false;
    for node in &cam.nodes {
        let Ok(file) = fs::OpenOptions::new().read(true).write(true).open(node) else { continue };
        let mut ctrl: [u32; 2] = [CID_EXPOSURE_AUTO_PRIORITY, if on { 0 } else { 1 }];
        if unsafe { libc::ioctl(file.as_raw_fd(), VIDIOC_S_CTRL, ctrl.as_mut_ptr()) } == 0 { done = true; }
    }
    if done { Ok(()) } else { Err(format!("{}: the camera lacks that setting or is off", cam.name)) }
}

// Kiyo Pro HDR: Razer extension unit (GUID 23e49ed0-1178-4f31-ae52-d2fb8a8d3b48), selector 1, 8 bytes
// "ff 02 <0|1>". Same command as kiyoproctrls/cameractrls; not stored in the camera (reapplied when it shows up).
const KIYO_XU_GUID: [u8; 16] = [0xd0, 0x9e, 0xe4, 0x23, 0x78, 0x11, 0x31, 0x4f, 0xae, 0x52, 0xd2, 0xfb, 0x8a, 0x8d, 0x3b, 0x48];
const UVCIOC_CTRL_QUERY: libc::c_ulong = 0xC010_7521;
const UVC_SET_CUR: u16 = 0x01;
const UVC_GET_LEN: u16 = 0x85;

#[repr(C)]
struct XuQuery { unit: u8, selector: u8, query: u16, size: u16, data: *mut u8 }

/// Razer extension unit id: the byte before its GUID in the USB descriptors.
fn hdr_unit(cam: &Camera) -> Option<u8> {
    let desc = fs::read(cam.path.join("descriptors")).ok()?;
    let at = desc.windows(16).position(|w| w == KIYO_XU_GUID)?;
    desc.get(at.checked_sub(1)?).copied()
}

fn hdr(id: &str, on: bool) -> Result<(), String> {
    use std::os::fd::AsRawFd;
    let cam = cameras().into_iter().find(|c| c.id == id || c.key == id).ok_or(format!("no camera {id}"))?;
    let unit = hdr_unit(&cam).ok_or(format!("{}: no configurable HDR", cam.name))?;
    let node = cam.nodes.first().ok_or(format!("{}: it is off", cam.name))?;
    let file = fs::OpenOptions::new().read(true).write(true).open(node).map_err(|e| format!("{node}: {e}"))?;
    let xu = |query: u16, buf: &mut [u8]| {
        let mut q = XuQuery { unit, selector: 1, query, size: buf.len() as u16, data: buf.as_mut_ptr() };
        unsafe { libc::ioctl(file.as_raw_fd(), UVCIOC_CTRL_QUERY, &mut q) == 0 }
    };
    let mut len = [0u8; 2];
    if !xu(UVC_GET_LEN, &mut len) { return Err(format!("{node}: no answer to the HDR control")); }
    let mut payload = vec![0u8; u16::from_le_bytes(len).max(3) as usize];
    payload[..3].copy_from_slice(&[0xff, 0x02, on as u8]);
    if xu(UVC_SET_CUR, &mut payload) { Ok(()) } else { Err(format!("{node}: HDR change rejected")) }
}

pub fn run(args: &[String]) -> Result<(), String> {
    match args.iter().map(String::as_str).collect::<Vec<_>>().as_slice() {
        ["watch"] => watch(),
        ["set", id, "on"] => set(id, true),
        ["set", id, "off"] => set(id, false),
        ["steady-fps", id, "on"] => steady_fps(id, true),
        ["steady-fps", id, "off"] => steady_fps(id, false),
        ["hdr", id, "on"] => hdr(id, true),
        ["hdr", id, "off"] => hdr(id, false),
        _ => Err("usage: shellctl camera watch | camera set ID on|off | camera steady-fps ID on|off | camera hdr ID on|off".into()),
    }
}
