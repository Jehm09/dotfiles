//! shellctl usb-watch: USB devices plugged or unplugged, for the shell notice (services/UsbDevices.qml).
//! Listens on the udev netlink group directly, like `udevadm monitor --udev`, without the extra process.
//! Prints one line per notice: "add\t<name>" or "remove\t<name>". Hubs are skipped (including the ones inside
//! monitors and keyboards), and each device notifies once every 10 s (phones reconnect when switching modes).

use std::collections::HashMap;
use std::io::Write;
use std::time::{Duration, Instant};

const UDEV_GROUP: u32 = 2;
const UDEV_MAGIC: u32 = 0xfeed_cafe;
const REPEAT_GAP: Duration = Duration::from_secs(10);

pub fn run(_args: &[String]) -> Result<(), String> {
    let fd = socket()?;
    let mut buf = vec![0u8; 64 * 1024];
    let mut last: HashMap<String, Instant> = HashMap::new();
    let mut out = std::io::stdout();
    loop {
        let n = unsafe { libc::recv(fd, buf.as_mut_ptr().cast(), buf.len(), 0) };
        if n < 0 {
            let e = std::io::Error::last_os_error();
            if e.kind() == std::io::ErrorKind::Interrupted { continue; }
            return Err(format!("netlink: {e}"));
        }
        let Some(props) = properties(&buf[..n as usize]) else { continue };
        let Some(line) = notice(&props, &mut last) else { continue };
        if writeln!(out, "{line}").and_then(|_| out.flush()).is_err() { return Ok(()); }   // the shell quit
    }
}

fn socket() -> Result<i32, String> {
    let fd = unsafe { libc::socket(libc::AF_NETLINK, libc::SOCK_DGRAM | libc::SOCK_CLOEXEC, libc::NETLINK_KOBJECT_UEVENT) };
    if fd < 0 { return Err(format!("netlink: {}", std::io::Error::last_os_error())); }
    let mut addr: libc::sockaddr_nl = unsafe { std::mem::zeroed() };
    addr.nl_family = libc::AF_NETLINK as u16;
    addr.nl_groups = UDEV_GROUP;
    let size = std::mem::size_of::<libc::sockaddr_nl>() as libc::socklen_t;
    if unsafe { libc::bind(fd, (&addr as *const libc::sockaddr_nl).cast(), size) } < 0 {
        return Err(format!("netlink bind: {}", std::io::Error::last_os_error()));
    }
    Ok(fd)
}

/// udev message: "libudev\0", magic (big endian), header size, properties offset and length (native endian),
/// then NUL-separated KEY=VALUE.
fn properties(msg: &[u8]) -> Option<HashMap<String, String>> {
    if msg.len() < 40 || &msg[..8] != b"libudev\0" { return None; }
    let word = |i: usize| -> Option<[u8; 4]> { msg.get(i..i + 4)?.try_into().ok() };
    if u32::from_be_bytes(word(8)?) != UDEV_MAGIC { return None; }
    let offset = u32::from_ne_bytes(word(16)?) as usize;
    let len = u32::from_ne_bytes(word(20)?) as usize;
    let body = msg.get(offset..offset.checked_add(len)?)?;
    Some(body.split(|&b| b == 0)
        .filter_map(|kv| std::str::from_utf8(kv).ok()?.split_once('='))
        .map(|(k, v)| (k.to_string(), v.to_string()))
        .collect())
}

fn notice(e: &HashMap<String, String>, last: &mut HashMap<String, Instant>) -> Option<String> {
    let get = |k: &str| e.get(k).map(String::as_str).unwrap_or("");
    let action = get("ACTION");
    if !matches!(action, "add" | "remove") || get("DEVTYPE") != "usb_device" { return None; }
    if get("ID_USB_INTERFACES").contains(":09") { return None; }   // hubs
    let key = format!("{action}{}", get("PRODUCT"));
    let now = Instant::now();
    if last.get(&key).is_some_and(|t| now.duration_since(*t) < REPEAT_GAP) { return None; }
    last.insert(key, now);

    let model = Some(decode(get("ID_MODEL_ENC"))).filter(|m| !m.is_empty())
        .or_else(|| Some(get("ID_MODEL_FROM_DATABASE").trim().to_string()).filter(|m| !m.is_empty()))
        .unwrap_or_else(|| "USB device".into());
    let vendor = decode(get("ID_VENDOR_ENC")).split([' ', ',']).next().unwrap_or("").to_string();
    let name = if !vendor.is_empty() && !model.to_lowercase().contains(&vendor.to_lowercase()) {
        format!("{vendor} {model}")
    } else {
        model
    };
    let name: String = name.chars().filter(|c| !c.is_control()).collect();
    Some(format!("{action}\t{name}"))
}

/// "Razer\x20Kiyo\x20Pro" → "Razer Kiyo Pro"
fn decode(text: &str) -> String {
    let b = text.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'\\' && b.get(i + 1) == Some(&b'x') {
            if let Some(v) = text.get(i + 2..i + 4).and_then(|h| u8::from_str_radix(h, 16).ok()) {
                out.push(v);
                i += 4;
                continue;
            }
        }
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).trim().to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decodes_escapes() {
        assert_eq!(decode("Razer\\x20Kiyo\\x20Pro\\x20"), "Razer Kiyo Pro");
    }

    #[test]
    fn names_and_filters() {
        let mut last = HashMap::new();
        let ev = |pairs: &[(&str, &str)]| pairs.iter().map(|(k, v)| (k.to_string(), v.to_string())).collect::<HashMap<_, _>>();
        let kiyo = ev(&[("ACTION", "add"), ("DEVTYPE", "usb_device"), ("PRODUCT", "1532/e"), ("ID_USB_INTERFACES", ":0e0100:"),
                        ("ID_MODEL_ENC", "Kiyo\\x20Pro"), ("ID_VENDOR_ENC", "Razer\\x20Inc")]);
        assert_eq!(notice(&kiyo, &mut last).as_deref(), Some("add\tRazer Kiyo Pro"));
        assert_eq!(notice(&kiyo, &mut last), None);   // repeated within 10 s
        let hub = ev(&[("ACTION", "add"), ("DEVTYPE", "usb_device"), ("ID_USB_INTERFACES", ":090000:")]);
        assert_eq!(notice(&hub, &mut last), None);
        let iface = ev(&[("ACTION", "add"), ("DEVTYPE", "usb_interface")]);
        assert_eq!(notice(&iface, &mut last), None);
    }
}
