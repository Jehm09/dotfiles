//! `shellctl display …`: aplica Settings → Display (display.* del config.json compartido) a Hyprland.
//! Reemplaza a scripts/display/*.sh y lib/env.sh.
//!
//!   watch                       demonio: aplica solo lo que cambió cada vez que se guarda el config.json
//!   apply-monitors [--dry-run]  modos, posiciones, escala, HDR y FreeSync → monitors.lua + Hyprland
//!   apply-workspaces [--reset-focus] [--dry-run]
//!                               workspaces fijos por monitor → workspaces.lua + Hyprland
//!   primary                     primario de XWayland = primero de display.order (Steam/juegos X11 abren ahí)
//!   sync-greeter                display.order → /etc/greetd/greeter-output (el greeter no puede leer $HOME)
//!
//! Los monitores se identifican por la descripción del EDID (`desc:`), no por el conector: DP-3 y compañía
//! cambian al actualizar el driver o mover el cable. Ver monitors.rs.
//! monitors.lua y workspaces.lua (en ~/.config/hypr, propios de cada equipo) guardan la última config para
//! que Hyprland la cargue al arrancar, sin pasar por el modo "preferred" (eso hacía parpadear la pantalla).

use std::path::{Path, PathBuf};
use std::sync::mpsc;
use std::time::Duration;

use serde_json::{Value, json};

use crate::monitors::{self, str_of};
use crate::{hypr, sys};

const HEADER: &str = "-- Auto-generado por shellctl display (shell/tools/shellctl/src/display.rs)\n\
-- Fuente: ~/.config/settings/quickshell/config.json\n\
-- NO EDITAR A MANO: cualquier cambio se sobreescribe al guardar Settings → Display.\n\n";

fn machine_dir() -> PathBuf { PathBuf::from(format!("{}/hypr", sys::xdg("XDG_CONFIG_HOME", ".config"))) }

pub fn run(args: &[String]) -> Result<(), String> {
    let flag = |f: &str| args.iter().any(|a| a == f);
    let out = Out { dry_run: flag("--dry-run") };
    match args.first().map(String::as_str) {
        Some("watch") => watch(),
        Some("apply-monitors") => apply_monitors(&out),
        Some("apply-workspaces") => apply_workspaces(&out, flag("--reset-focus")),
        Some("primary") => set_primary(),
        Some("sync-greeter") => { sync_greeter(&monitors::load_config()?); Ok(()) }
        _ => Err("uso: shellctl display watch | apply-monitors | apply-workspaces [--reset-focus] | primary | sync-greeter  [--dry-run]".into()),
    }
}

/// Con --dry-run muestra lo que haría en vez de escribir archivos o mandarlo a Hyprland.
struct Out { dry_run: bool }
impl Out {
    fn write(&self, path: &Path, text: &str) -> Result<(), String> {
        if self.dry_run { println!("--- {} ---\n{text}", path.display()); Ok(()) } else { sys::write_atomic(path, text) }
    }
    fn eval(&self, lua: &str) {
        if self.dry_run { println!("eval {lua}"); } else if let Err(e) = hypr::eval(lua) { eprintln!("shellctl: eval {lua}: {e}"); }
    }
    fn dispatch(&self, lua: &str) {
        if self.dry_run { println!("dispatch {lua}"); } else if let Err(e) = hypr::dispatch(lua) { eprintln!("shellctl: dispatch {lua}: {e}"); }
    }
}

fn live_monitors() -> Vec<Value> {
    hypr::json("monitors all").ok().and_then(|v| v.as_array().cloned()).unwrap_or_default()
}

fn num(v: &Value, key: &str, default: f64) -> f64 { v.get(key).and_then(Value::as_f64).unwrap_or(default) }
/// Como lo escribiría jq: 144 y no 144.0, 143.998 tal cual
fn fmt(x: f64) -> String { if x.fract() == 0.0 && x.abs() < 1e15 { format!("{}", x as i64) } else { format!("{x}") } }

// ---------- monitores ----------

struct Rec { sel: String, name: String, w: f64, h: f64, hz: f64, x: f64, y: f64, scale: f64, on: bool, hdr: bool, sdrb: f64, sdrs: f64 }

impl Rec {
    /// Sin resolución guardada (solo se cambió la escala) va "preferred": "0x0@0" Hyprland lo rechaza en
    /// silencio y con él se perdía también la escala.
    fn mode(&self) -> String {
        if self.w == 0.0 || self.h == 0.0 { "preferred".into() } else { format!("{}x{}@{}", fmt(self.w), fmt(self.h), fmt(self.hz)) }
    }
    /// HDR: cm "hdr" + 10 bits y brillo/saturación del contenido normal. Apagado no se escribe nada.
    fn hdr_fields(&self) -> String {
        if self.hdr { format!(r#", cm = "hdr", bitdepth = 10, sdrbrightness = {}, sdrsaturation = {}"#, fmt(self.sdrb), fmt(self.sdrs)) } else { String::new() }
    }
    fn position(&self) -> String { format!("{}x{}", fmt(self.x), fmt(self.y)) }
}

/// Regla del monitor único: si queda una sola pantalla encendida va a 0,0 aunque tenga otra posición
/// guardada (una pantalla sola lejos del origen deja ventanas y juegos en coordenadas que no se ven).
/// El JSON conserva la posición real: vuelve sola al prender la segunda.
fn records(config: &Value, live: &[Value]) -> Vec<Rec> {
    let entries = monitors::entries(config);
    let on_count = entries.iter().filter(|e| monitors::enabled(e) && monitors::live_of(e, live).is_some()).count();
    entries.iter().map(|e| {
        let on = monitors::enabled(e);
        let solo = on && on_count == 1 && monitors::live_of(e, live).is_some();
        Rec {
            sel: monitors::selector_of(e, live), name: monitors::name_of(e, live),
            w: num(e, "width", 0.0), h: num(e, "height", 0.0), hz: num(e, "refreshRate", 0.0),
            x: if solo { 0.0 } else { num(e, "x", 0.0) }, y: if solo { 0.0 } else { num(e, "y", 0.0) },
            scale: num(e, "scale", 1.0), on,
            hdr: e.get("hdr").and_then(Value::as_bool) == Some(true),
            sdrb: num(e, "sdrBrightness", 1.0), sdrs: num(e, "sdrSaturation", 1.0),
        }
    }).filter(|r| !r.sel.is_empty()).collect()
}

fn needs_change(r: &Rec, live: &[Value]) -> bool {
    let Some(m) = live.iter().find(|m| str_of(m, "name") == r.name) else { return true };
    let disabled = m.get("disabled").and_then(Value::as_bool).unwrap_or(false);
    if !r.on { return !disabled; }
    if disabled { return true; }
    let differs = |key: &str, want: f64, eps: f64| (num(m, key, 0.0) - want).abs() > eps;
    if r.w != 0.0 && r.h != 0.0 && (differs("width", r.w, 0.0) || differs("height", r.h, 0.0) || differs("refreshRate", r.hz, 0.1)) { return true; }
    if differs("x", r.x, 0.0) || differs("y", r.y, 0.0) || differs("scale", r.scale, 0.001) { return true; }
    let cm_hdr = m.get("colorManagementPreset").and_then(Value::as_str).unwrap_or("srgb") == "hdr";
    r.hdr != cm_hdr || (r.hdr && differs("sdrBrightness", r.sdrb, 0.001))
}

fn apply_monitors(out: &Out) -> Result<(), String> {
    let config = monitors::load_config()?;
    let live = live_monitors();
    let recs = records(&config, &live);
    let vrr = config.pointer("/display/vrr").and_then(Value::as_i64).filter(|v| (0..=3).contains(v)).unwrap_or(0);

    let mut lua = String::from(HEADER);
    for r in &recs {
        lua += &if r.on {
            format!("hl.monitor({{ output = \"{}\", mode = \"{}\", position = \"{}\", scale = {}{} }})\n", r.sel, r.mode(), r.position(), fmt(r.scale), r.hdr_fields())
        } else {
            format!("hl.monitor({{ output = \"{}\", disabled = true }})\n", r.sel)
        };
    }
    lua += &format!("\nhl.config({{ misc = {{ vrr = {vrr} }} }})\n");
    out.write(&machine_dir().join("monitors.lua"), &lua)?;
    if !out.dry_run { sync_greeter(&config); }

    // Solo lo que difiere de lo actual, en tres pasadas: apagar, reubicar los que ya estaban prendidos y
    // recién entonces prender los nuevos. Así al salir del modo monitor único nunca quedan superpuestos.
    let live_on = |name: &str| live.iter().any(|m| str_of(m, "name") == name && !m.get("disabled").and_then(Value::as_bool).unwrap_or(false));
    for phase in ["disable", "move", "enable"] {
        for r in &recs {
            let wanted = match phase { "disable" => !r.on, "move" => r.on && live_on(&r.name), _ => r.on && !live_on(&r.name) };
            if !wanted || !needs_change(r, &live) { continue; }
            if r.on {
                out.eval(&format!(r#"hl.monitor({{output = "{}", mode = "{}", position = "{}", scale = {:.6}{}, disabled = false}})"#, r.sel, r.mode(), r.position(), r.scale, r.hdr_fields()));
            } else {
                out.eval(&format!(r#"hl.monitor({{output = "{}", disabled = true}})"#, r.sel));
            }
        }
    }
    // FreeSync es global (Hyprland 0.57 ignora el vrr por monitor) y no hace modeset: va siempre
    out.eval(&format!("hl.config({{ misc = {{ vrr = {vrr} }} }})"));
    Ok(())
}

// ---------- workspaces ----------

/// Cada monitor (en el orden de Settings) tiene fijos sus `perMonitor` workspaces: 1-5 el primero, 6-10 el
/// segundo… Las ventanas de workspaces que quedan fuera (se bajó perMonitor, se apagó o reordenó un
/// monitor) van al 1, y esos workspaces dejan de ser persistentes. Con --reset-focus cada monitor vuelve
/// a su primer workspace y el foco queda en el monitor que lo tenía.
fn apply_workspaces(out: &Out, reset_focus: bool) -> Result<(), String> {
    const FALLBACK: i64 = 1;
    let config = monitors::load_config()?;
    let size = config.pointer("/display/workspaces/perMonitor").and_then(Value::as_i64).unwrap_or(5).max(1);
    let live = live_monitors();
    let placed = monitors::ordered(&config, &live);
    if placed.is_empty() { return Err("no hay monitores habilitados".into()); }
    // Antes de tocar reglas: al cambiarlas un workspace puede viajar de monitor y arrastrar el foco
    let focused_monitor = hypr::json("activeworkspace").ok().and_then(|w| w.get("monitor").and_then(Value::as_str).map(str::to_string));

    let ws_of = |m: usize, s: i64| m as i64 * size + s;
    let mut lua = String::from(HEADER);
    let mut target = Vec::new();
    for (m, p) in placed.iter().enumerate() {
        for s in 1..=size {
            let ws = ws_of(m, s);
            lua += &format!("hl.workspace_rule({{ workspace = \"{ws}\", monitor = \"{}\", persistent = true }})\n", p.selector);
            target.push(ws);
        }
    }
    out.write(&machine_dir().join("workspaces.lua"), &lua)?;
    for (m, p) in placed.iter().enumerate() {
        for s in 1..=size {
            out.eval(&format!(r#"hl.workspace_rule({{workspace = "{}", monitor = "{}", persistent = true}})"#, ws_of(m, s), p.selector));
        }
    }

    let clients = hypr::json("clients").ok().and_then(|v| v.as_array().cloned()).unwrap_or_default();
    for c in &clients {
        let ws = c.pointer("/workspace/id").and_then(Value::as_i64).unwrap_or(0);
        if ws <= 0 || ws == FALLBACK || target.contains(&ws) { continue; }
        out.dispatch(&format!(r#"hl.dsp.window.move({{window = "address:{}", workspace = "{FALLBACK}", follow = false}})"#, str_of(c, "address")));
    }
    let rules = hypr::json("workspacerules").ok().and_then(|v| v.as_array().cloned()).unwrap_or_default();
    for r in &rules {
        let Ok(ws) = str_of(r, "workspaceString").parse::<i64>() else { continue };
        if r.get("persistent").and_then(Value::as_bool) != Some(true) || ws == FALLBACK || target.contains(&ws) { continue; }
        out.eval(&format!(r#"hl.workspace_rule({{workspace = "{ws}", persistent = false}})"#));
    }

    if reset_focus {
        for m in 0..placed.len() { out.dispatch(&format!(r#"hl.dsp.focus({{workspace = "{}"}})"#, ws_of(m, 1))); }
        if let Some(m) = focused_monitor.and_then(|f| placed.iter().position(|p| p.name == f)) {
            out.dispatch(&format!(r#"hl.dsp.focus({{workspace = "{}"}})"#, ws_of(m, 1)));
        }
    }
    Ok(())
}

// ---------- XWayland y greeter ----------

fn set_primary() -> Result<(), String> {
    let config = monitors::load_config()?;
    let mut output = String::new();
    // Tras un hotplug XWayland tarda un instante en publicar la salida nueva
    for _ in 0..5 {
        output = monitors::ordered_names(&config, &live_monitors()).into_iter().next().unwrap_or_default();
        let ok = !output.is_empty() && std::process::Command::new("xrandr").args(["--output", &output, "--primary"])
            .stderr(std::process::Stdio::null()).status().is_ok_and(|s| s.success());
        if ok { return Ok(()); }
        std::thread::sleep(Duration::from_millis(500));
    }
    Err(format!("no se pudo marcar '{output}' como primario de XWayland"))
}

/// Solo escribe si el archivo es tuyo: `setup greeter apply` te lo cede cuando el greeter sigue el orden,
/// y lo deja de root cuando hay un GREETER_OUTPUT fijo.
fn sync_greeter(config: &Value) {
    const FILE: &str = "/etc/greetd/greeter-output";
    let Ok(c) = std::ffi::CString::new(FILE) else { return };
    if unsafe { libc::access(c.as_ptr(), libc::W_OK) } != 0 { return; }
    let entries = monitors::entries(config);
    let descs: Vec<&str> = config.pointer("/display/order").and_then(Value::as_array).into_iter().flatten()
        .filter_map(Value::as_str)
        .filter(|d| entries.iter().any(|e| str_of(e, "desc") == *d && monitors::enabled(e)))
        .collect();
    if descs.is_empty() { return; }
    let text = format!("# Monitors the greeter prefers, most wanted first.\n\
        # Synced from display.order in ~/.config/settings/quickshell/config.json\n\
        # by shellctl display sync-greeter — do not edit.\n{}\n", descs.join("\n"));
    if let Err(e) = std::fs::write(FILE, text) { eprintln!("shellctl: {FILE}: {e}"); }
}

// ---------- watch ----------

/// Las partes del config.json que importan, por separado, para saber qué aplicar.
#[derive(PartialEq)]
struct Snapshot { monitors: String, order: String, enabled: String, per_monitor: i64, workspaces: String }

fn snapshot(config: &Value) -> Snapshot {
    let d = config.get("display").cloned().unwrap_or(Value::Null);
    let get = |k: &str| d.get(k).cloned().unwrap_or(Value::Null);
    let mut enabled: Vec<String> = monitors::entries(config).iter().filter(|e| monitors::enabled(e)).map(|e| str_of(e, "name").to_string()).collect();
    enabled.sort();
    Snapshot {
        monitors: json!({ "m": get("monitors"), "o": get("order"), "v": get("vrr") }).to_string(),
        order: get("order").to_string(),
        enabled: json!(enabled).to_string(),
        per_monitor: d.pointer("/workspaces/perMonitor").and_then(Value::as_i64).unwrap_or(5),
        workspaces: get("workspaces").to_string(),
    }
}

fn watch() -> Result<(), String> {
    let Some(_lock) = sys::single_instance("display-watch") else { return Ok(()) };
    let out = Out { dry_run: false };
    let report = |r: Result<(), String>| if let Err(e) = r { eprintln!("shellctl: {e}"); };

    // Equipo recién instalado: los .lua no existen hasta el primer cambio en Settings → Display
    if !machine_dir().join("monitors.lua").exists() { report(apply_monitors(&out)); }
    if !machine_dir().join("workspaces.lua").exists() { report(apply_workspaces(&out, false)); }

    let (tx, rx) = mpsc::channel();
    sys::watch_files(vec![PathBuf::from(monitors::config_path())], tx)?;
    let mut prev = monitors::load_config().map(|c| snapshot(&c)).ok();
    while rx.recv().is_ok() {
        std::thread::sleep(Duration::from_millis(150));
        while rx.try_recv().is_ok() {}
        let Ok(config) = monitors::load_config() else { continue };
        let cur = snapshot(&config);
        let Some(old) = prev.replace(cur) else { continue };
        let cur = prev.as_ref().unwrap();
        if *cur == old { continue; }

        if cur.monitors != old.monitors {
            report(apply_monitors(&out));
            report(set_primary());   // el primario sigue a display.order
        }
        // Si cambia qué workspace va en qué monitor, cada monitor vuelve a su primer slot
        let reassigned = cur.per_monitor != old.per_monitor || cur.enabled != old.enabled || cur.order != old.order;
        if cur.workspaces != old.workspaces || cur.enabled != old.enabled || cur.order != old.order {
            report(apply_workspaces(&out, reassigned));
        }
    }
    Ok(())
}
