//! `shellctl camera`: cámaras USB (clase vídeo), quién las usa y apagarlas sin desenchufar.
//!
//!   shellctl camera watch          una línea JSON por cambio: cámaras, si están prendidas y quién las tiene abiertas
//!   shellctl camera set ID on|off  conecta/desconecta solo las interfaces de vídeo (el micrófono sigue); ID = "9-4"
//!   shellctl camera steady-fps ID on|off  on: fps fijos aunque haya poca luz (apaga exposure_dynamic_framerate)
//!   shellctl camera hdr ID on|off  HDR de la Razer Kiyo Pro (con HDR la cámara no pasa de 30 fps)
//!
//! Quién la usa: inotify avisa cada open/close de /dev/videoN (también los de root) y entonces se busca en
//! /proc/*/fd quién lo tiene abierto. Los procesos de otro usuario no dejan leer sus fd: si los open/close
//! dicen que sigue abierta y no aparece nadie, sale como proceso del sistema. Si la tiene PipeWire, la app
//! real se busca en `pw-dump` (enlaces desde el nodo v4l2 de esa cámara).
//! Apagar escribe 0 en `authorized` de cada interfaz de vídeo; la regla packages/udev/70-camera-toggle.rules
//! deja escribirlo al grupo video.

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
    key: String,             // vendor:product, para recordar cuál se apagó
    name: String,
    interfaces: Vec<PathBuf>,
    nodes: Vec<String>,      // /dev/videoN
}

/// Cámaras USB: dispositivos con alguna interfaz de clase vídeo. Siguen apareciendo apagadas (la interfaz
/// existe aunque no tenga driver), solo pierden sus /dev/videoN.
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

/// Prendida = autorizada y con driver (sus /dev/videoN existen). Autorizada sin driver no sirve: cuenta como apagada.
fn enabled(cam: &Camera) -> bool {
    !cam.nodes.is_empty() && cam.interfaces.iter().all(|i| read(&i.join("authorized")).as_deref() != Some("0"))
}

/// Mandando imagen: la interfaz de streaming pasa a un alt setting distinto de 0 (cámaras isócronas).
fn streaming(cam: &Camera) -> bool { cam.interfaces.iter().any(|i| read(&i.join("bAlternateSetting")).is_some_and(|a| a != "0")) }

/// Procesos (legibles) con alguno de `nodes` abierto.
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

/// Apps que reciben la imagen de PipeWire desde el nodo v4l2 de `nodes`.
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
    opens: HashMap<String, i64>,    // open - close por nodo (desde que se vigila)
    ghost: HashMap<String, Instant>, // desde cuándo manda imagen sin que nadie la tenga abierta
}

impl Watcher {
    fn new() -> Result<Self, String> {
        let fd = unsafe { libc::inotify_init1(libc::IN_CLOEXEC | libc::IN_NONBLOCK) };
        if fd < 0 { return Err("inotify_init1 falló".into()); }
        let dev = CString::new("/dev").unwrap();
        unsafe { libc::inotify_add_watch(fd, dev.as_ptr(), libc::IN_CREATE | libc::IN_DELETE); }
        Ok(Self { fd, nodes: HashMap::new(), opens: HashMap::new(), ghost: HashMap::new() })
    }

    /// Vigila los /dev/videoN que existan ahora (los que desaparecen los quita inotify solo: IN_IGNORED).
    fn follow(&mut self, nodes: &[String]) {
        for node in nodes {
            if self.nodes.values().any(|n| n == node) { continue; }
            let Ok(c) = CString::new(node.as_str()) else { continue };
            let wd = unsafe { libc::inotify_add_watch(self.fd, c.as_ptr(), libc::IN_OPEN | libc::IN_CLOSE) };
            if wd >= 0 { self.nodes.insert(wd, node.clone()); }
        }
    }

    /// Espera eventos hasta `timeout`. Devuelve true si hubo alguno que importe.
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

/// Proceso padre (la prueba de Settings la hace un ffmpeg hijo del shell: cuenta como el shell)
fn parent(pid: i32) -> i32 {
    let stat = fs::read_to_string(format!("/proc/{pid}/stat")).unwrap_or_default();
    // "pid (comm) estado ppid ...": el comm puede tener espacios, se corta desde el último ')'
    stat.rsplit_once(')').and_then(|(_, rest)| rest.split_whitespace().nth(1)?.parse().ok()).unwrap_or(0)
}

/// Estado actual. El bool pide volver a mirar pronto (imagen sin dueño que puede ser solo el cierre).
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
        // shellctl mismo (al aplicar HDR o fps fijos la abre un instante) no es un uso de la cámara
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
        // La interfaz sigue mandando ~1 s después del último close: solo cuenta si dura más que eso
        let ghost = if users.is_empty() && streaming(cam) {
            let since = *w.ghost.entry(cam.id.clone()).or_insert_with(Instant::now);
            if since.elapsed() < Duration::from_millis(1500) { recheck = true; false } else { true }
        } else { w.ghost.remove(&cam.id); false };
        // Abierta (según inotify) o mandando imagen y sin nadie visible: proceso de otro usuario (root)
        if users.is_empty() && !ours && (opened > 0 || ghost) {
            users.push(json!({ "pid": 0, "name": "", "system": true }));
        }
        json!({ "id": cam.id, "key": cam.key, "name": cam.name, "enabled": enabled(cam), "nodes": cam.nodes, "users": users,
                "hdr": hdr_unit(cam).is_some(),
                // Cambia en cada reconexión aunque vuelva al mismo puerto: el shell reaplica HDR y fps fijos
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
        // Lo que abre y cierra enseguida (udev, PipeWire enumerando, apps que solo leen los formatos) no avisa:
        // se espera a que pase 0,7 s sin eventos.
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
            if std::io::stdout().flush().is_err() { break; }   // el shell se cerró
            last = text;
        }
    }
    Ok(())
}

fn set(id: &str, on: bool) -> Result<(), String> {
    let cam = cameras().into_iter().find(|c| c.id == id || c.key == id).ok_or(format!("no hay cámara {id}"))?;
    let needs_rule = |file: &Path, e: std::io::Error| format!("{}: {e} (falta la regla de udev: setup post --only hwfix)", file.display());
    for iface in &cam.interfaces {
        let file = iface.join("authorized");
        if read(&file).as_deref() == Some(if on { "1" } else { "0" }) { continue; }
        fs::write(&file, if on { "1" } else { "0" }).map_err(|e| needs_rule(&file, e))?;
    }
    if !on { return Ok(()); }
    // Volver a autorizar no engancha el driver solo: se le pide a uvcvideo la interfaz de control (la primera);
    // él toma la de streaming. Esperar un poco por si el kernel lo hace por su cuenta.
    std::thread::sleep(Duration::from_millis(300));
    let Some(control) = cam.interfaces.first() else { return Ok(()) };
    if control.join("driver").exists() { return Ok(()); }
    let bind = Path::new("/sys/bus/usb/drivers/uvcvideo/bind");
    let name = control.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default();
    fs::write(bind, &name).map_err(|e| needs_rule(bind, e))
}

// VIDIOC_S_CTRL = _IOWR('V', 28, struct v4l2_control { u32 id; s32 value }) y el control "Exposure, Dynamic
// Framerate" (V4L2_CID_EXPOSURE_AUTO_PRIORITY): en 1 la cámara alarga la exposición con poca luz y baja los fps.
const VIDIOC_S_CTRL: libc::c_ulong = 0xC008_561C;
const CID_EXPOSURE_AUTO_PRIORITY: u32 = 0x009a_0903;

fn steady_fps(id: &str, on: bool) -> Result<(), String> {
    use std::os::fd::AsRawFd;
    let cam = cameras().into_iter().find(|c| c.id == id || c.key == id).ok_or(format!("no hay cámara {id}"))?;
    // El nodo de metadatos (el segundo /dev/videoN) no tiene el control: alcanza con que uno lo acepte
    let mut done = false;
    for node in &cam.nodes {
        let Ok(file) = fs::OpenOptions::new().read(true).write(true).open(node) else { continue };
        let mut ctrl: [u32; 2] = [CID_EXPOSURE_AUTO_PRIORITY, if on { 0 } else { 1 }];
        if unsafe { libc::ioctl(file.as_raw_fd(), VIDIOC_S_CTRL, ctrl.as_mut_ptr()) } == 0 { done = true; }
    }
    if done { Ok(()) } else { Err(format!("{}: la cámara no tiene ese ajuste o no está prendida", cam.name)) }
}

// HDR de la Kiyo Pro: unidad de extensión de Razer (GUID 23e49ed0-1178-4f31-ae52-d2fb8a8d3b48), selector 1, 8 bytes
// "ff 02 <0|1>". Mismo comando que kiyoproctrls/cameractrls; no se guarda en la cámara (se reaplica al aparecer).
const KIYO_XU_GUID: [u8; 16] = [0xd0, 0x9e, 0xe4, 0x23, 0x78, 0x11, 0x31, 0x4f, 0xae, 0x52, 0xd2, 0xfb, 0x8a, 0x8d, 0x3b, 0x48];
const UVCIOC_CTRL_QUERY: libc::c_ulong = 0xC010_7521;
const UVC_SET_CUR: u16 = 0x01;
const UVC_GET_LEN: u16 = 0x85;

#[repr(C)]
struct XuQuery { unit: u8, selector: u8, query: u16, size: u16, data: *mut u8 }

/// Id de la unidad de extensión de Razer: el byte anterior a su GUID en los descriptores USB.
fn hdr_unit(cam: &Camera) -> Option<u8> {
    let desc = fs::read(cam.path.join("descriptors")).ok()?;
    let at = desc.windows(16).position(|w| w == KIYO_XU_GUID)?;
    desc.get(at.checked_sub(1)?).copied()
}

fn hdr(id: &str, on: bool) -> Result<(), String> {
    use std::os::fd::AsRawFd;
    let cam = cameras().into_iter().find(|c| c.id == id || c.key == id).ok_or(format!("no hay cámara {id}"))?;
    let unit = hdr_unit(&cam).ok_or(format!("{}: no tiene HDR configurable", cam.name))?;
    let node = cam.nodes.first().ok_or(format!("{}: está apagada", cam.name))?;
    let file = fs::OpenOptions::new().read(true).write(true).open(node).map_err(|e| format!("{node}: {e}"))?;
    let xu = |query: u16, buf: &mut [u8]| {
        let mut q = XuQuery { unit, selector: 1, query, size: buf.len() as u16, data: buf.as_mut_ptr() };
        unsafe { libc::ioctl(file.as_raw_fd(), UVCIOC_CTRL_QUERY, &mut q) == 0 }
    };
    let mut len = [0u8; 2];
    if !xu(UVC_GET_LEN, &mut len) { return Err(format!("{node}: no responde al control de HDR")); }
    let mut payload = vec![0u8; u16::from_le_bytes(len).max(3) as usize];
    payload[..3].copy_from_slice(&[0xff, 0x02, on as u8]);
    if xu(UVC_SET_CUR, &mut payload) { Ok(()) } else { Err(format!("{node}: no aceptó el cambio de HDR")) }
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
        _ => Err("uso: shellctl camera watch | camera set ID on|off | camera steady-fps ID on|off | camera hdr ID on|off".into()),
    }
}
