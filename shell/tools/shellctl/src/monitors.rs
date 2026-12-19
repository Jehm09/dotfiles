//! Monitores en el orden de Settings → Display (display.order del config.json compartido).
//! Mismo criterio que `scripts/lib/env.sh`: se identifican por la descripción del EDID, que no
//! cambia con el driver ni con el puerto; el nombre de conector (DP-3…) queda de respaldo.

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

/// El monitor conectado que corresponde a una entrada de la config: por EDID y si no, por nombre.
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

/// Un monitor encendido en el orden de Settings: su conector actual (para comparar con Hyprland) y su
/// selector para hl.monitor/hl.workspace_rule (`desc:<EDID>`, o el conector si no hay EDID).
pub struct Placed { pub name: String, pub selector: String }

pub fn entries(config: &Value) -> Vec<Value> {
    config.pointer("/display/monitors").and_then(Value::as_array).cloned().unwrap_or_default()
}

/// Selector estable de una entrada: su EDID guardado, si no el del monitor conectado, si no el conector.
pub fn selector_of(entry: &Value, live: &[Value]) -> String {
    let desc = match str_of(entry, "desc") {
        "" => live_of(entry, live).map(|m| str_of(m, "description")).unwrap_or(""),
        d => d,
    };
    if desc.is_empty() { str_of(entry, "name").to_string() } else { format!("desc:{desc}") }
}
/// Conector actual de una entrada (el del monitor conectado, o el último que se vio).
pub fn name_of(entry: &Value, live: &[Value]) -> String {
    live_of(entry, live).map(|m| str_of(m, "name")).unwrap_or(str_of(entry, "name")).to_string()
}

/// Los habilitados y conectados, en el orden de display.order; al final, los conectados que la config
/// no conoce (un monitor nuevo, otro equipo con el mismo config.json).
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
