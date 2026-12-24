//! Monitors in Settings → Display order (display.order in the shared config.json).
//! They are identified by EDID description, which doesn't change with the driver or the port;
//! the connector name (DP-3…) is the fallback.

use serde_json::Value;

pub fn config_path() -> String {
    let base = std::env::var("XDG_CONFIG_HOME").unwrap_or_else(|_| format!("{}/.config", std::env::var("HOME").unwrap_or_default()));
    format!("{base}/settings/quickshell/config.json")
}

pub fn load_config() -> Result<Value, String> {
    let path = config_path();
    let text = std::fs::read_to_string(&path).map_err(|e| format!("{path}: {e}"))?;
    serde_json::from_str(&text).map_err(|e| format!("{path}: {e}"))
}

pub fn str_of<'a>(v: &'a Value, key: &str) -> &'a str { v.get(key).and_then(Value::as_str).unwrap_or("") }

/// The connected monitor matching a config entry: by EDID, else by name.
pub fn live_of<'a>(entry: &Value, live: &'a [Value]) -> Option<&'a Value> {
    let desc = str_of(entry, "desc");
    (!desc.is_empty()).then(|| live.iter().find(|m| str_of(m, "description") == desc)).flatten()
        .or_else(|| live.iter().find(|m| str_of(m, "name") == str_of(entry, "name")))
}

fn entry_of<'a>(key: &str, entries: &'a [Value]) -> Option<&'a Value> {
    (!key.is_empty()).then(|| entries.iter().find(|e| str_of(e, "desc") == key)).flatten()
        .or_else(|| entries.iter().find(|e| str_of(e, "name") == key))
}

pub fn enabled(entry: &Value) -> bool { entry.get("enabled").and_then(Value::as_bool) != Some(false) }

/// A monitor that is on, in Settings order: its current connector (to compare with Hyprland) and its
/// selector for hl.monitor/hl.workspace_rule (`desc:<EDID>`, or the connector without EDID).
pub struct Placed { pub name: String, pub selector: String }

pub fn entries(config: &Value) -> Vec<Value> {
    config.pointer("/display/monitors").and_then(Value::as_array).cloned().unwrap_or_default()
}

/// Stable selector for an entry: its saved EDID, else the connected monitor's, else the connector.
pub fn selector_of(entry: &Value, live: &[Value]) -> String {
    let desc = match str_of(entry, "desc") {
        "" => live_of(entry, live).map(|m| str_of(m, "description")).unwrap_or(""),
        d => d,
    };
    if desc.is_empty() { str_of(entry, "name").to_string() } else { format!("desc:{desc}") }
}
/// Current connector of an entry (the connected monitor's, or the last one seen).
pub fn name_of(entry: &Value, live: &[Value]) -> String {
    live_of(entry, live).map(|m| str_of(m, "name")).unwrap_or(str_of(entry, "name")).to_string()
}

/// Enabled and connected ones, in display.order; at the end, connected ones the config doesn't
/// know (a new monitor, another machine with the same config.json).
pub fn ordered(config: &Value, live: &[Value]) -> Vec<Placed> {
    let display = config.get("display");
    let empty = Vec::new();
    let entries = display.and_then(|d| d.get("monitors")).and_then(Value::as_array).unwrap_or(&empty);
    let order = display.and_then(|d| d.get("order")).and_then(Value::as_array).unwrap_or(&empty);

    let mut out: Vec<Placed> = order.iter()
        .filter_map(|k| entry_of(k.as_str().unwrap_or(""), entries))
        .filter(|e| enabled(e) && live_of(e, live).is_some())
        .map(|e| Placed { name: name_of(e, live), selector: selector_of(e, live) })
        .collect();
    let off: Vec<&str> = entries.iter().filter(|e| !enabled(e)).filter_map(|e| live_of(e, live)).map(|m| str_of(m, "name")).collect();
    let extra: Vec<Placed> = live.iter()
        .filter(|m| !m.get("disabled").and_then(Value::as_bool).unwrap_or(false))
        .filter(|m| !out.iter().any(|p| p.name == str_of(m, "name")) && !off.contains(&str_of(m, "name")))
        .map(|m| {
            let desc = str_of(m, "description");
            Placed { name: str_of(m, "name").to_string(), selector: if desc.is_empty() { str_of(m, "name").to_string() } else { format!("desc:{desc}") } }
        })
        .collect();
    out.extend(extra);
    out
}

pub fn ordered_names(config: &Value, live: &[Value]) -> Vec<String> {
    ordered(config, live).into_iter().map(|p| p.name).collect()
}
