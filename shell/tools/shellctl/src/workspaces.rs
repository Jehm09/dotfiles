//! `shellctl ws`: workspaces in groups PER MONITOR.
//!
//! Each monitor has groups of `display.workspaces.perMonitor` slots (5 by default). With N monitors,
//! the workspace for (monitor m, group g, slot s) is g·(N·size) + m·size + s.
//!
//!   shellctl ws --action focus|move|movefollow [--key N | --slot S | --slot-dir ±1 | --group-dir ±1] [--monitor-idx N]
//!
//! --key N        key 1..size·N: picks monitor and slot following display.order
//! --slot S       slot inside the monitor's current group (focused monitor by default)
//! --slot-dir ±1  previous/next slot, wrapping
//! --group-dir ±1 another group on the monitor (not when display.workspaces.cycle is true)
//! --dry-run      prints what it would send to Hyprland, without doing it

use serde_json::Value;

use crate::{hypr, monitors};

#[derive(Default)]
struct Args { dry_run: bool, action: String, key: Option<i64>, slot: Option<i64>, slot_dir: Option<i64>, group_dir: Option<i64>, monitor_idx: Option<i64> }

fn parse(args: &[String]) -> Result<Args, String> {
    let mut out = Args { action: "focus".into(), ..Default::default() };
    let mut it = args.iter();
    while let Some(flag) = it.next() {
        let mut value = || it.next().ok_or(format!("missing value for {flag}"));
        let number = |v: &String| v.trim_start_matches('+').parse::<i64>().map_err(|_| format!("{flag}: {v} is not a number"));
        match flag.as_str() {
            "--dry-run" => out.dry_run = true,
            "--action" => out.action = value()?.clone(),
            "--key" => out.key = Some(number(value()?)?),
            "--slot" => out.slot = Some(number(value()?)?),
            "--slot-dir" => out.slot_dir = Some(number(value()?)?),
            "--group-dir" => out.group_dir = Some(number(value()?)?),
            "--monitor-idx" => out.monitor_idx = Some(number(value()?)?),
            _ => return Err(format!("unknown argument: {flag}")),
        }
    }
    Ok(out)
}

pub fn run(args: &[String]) -> Result<(), String> {
    let args = parse(args)?;
    let config = monitors::load_config()?;
    let settings = config.pointer("/display/workspaces");
    let size = settings.and_then(|w| w.get("perMonitor")).and_then(Value::as_i64).unwrap_or(5).max(1);
    let cycle_only = settings.and_then(|w| w.get("cycle")).and_then(Value::as_bool).unwrap_or(false);

    let live = hypr::json("monitors all")?;
    let live = live.as_array().cloned().unwrap_or_default();
    let names = monitors::ordered_names(&config, &live);
    if names.is_empty() { return Err("no enabled monitors".into()); }
    let count = names.len() as i64;
    let block = size * count;

    let ws_id = |m: i64, g: i64, s: i64| g * block + m * size + s;
    let monitor_of = |ws: i64| ((ws - 1) / size) % count;

    // Target monitor: the key's, the requested one or the focused one
    let focused = live.iter().find(|m| m.get("focused").and_then(Value::as_bool) == Some(true))
        .and_then(|m| m.get("name")).and_then(Value::as_str)
        .and_then(|n| names.iter().position(|x| x == n)).map(|i| i as i64);
    let (mut target_monitor, mut slot) = (args.monitor_idx, args.slot);
    if let Some(key) = args.key {
        if key < 1 || key > block { return Ok(()); }
        target_monitor = Some((key - 1) / size);
        slot = Some((key - 1) % size + 1);
    }
    let target_monitor = target_monitor.or(focused).unwrap_or(0);
    if !(0..count).contains(&target_monitor) { return Ok(()); }
    let monitor_name = &names[target_monitor as usize];

    // Where that monitor is now (if its workspace isn't from its group, start at slot 1)
    let active = live.iter().find(|m| m.get("name").and_then(Value::as_str) == Some(monitor_name))
        .and_then(|m| m.pointer("/activeWorkspace/id")).and_then(Value::as_i64).unwrap_or(0);
    let (group, current_slot) = if active > 0 && monitor_of(active) == target_monitor {
        ((active - 1) / block, (active - 1) % size + 1)
    } else { (0, 1) };

    let mut target_group = group;
    let mut target_slot = slot.unwrap_or(current_slot);
    if let Some(dir) = args.slot_dir { target_slot = (current_slot - 1 + dir).rem_euclid(size) + 1; }
    if let Some(dir) = args.group_dir { if !cycle_only { target_group = (group + dir).max(0); } }
    let target = ws_id(target_monitor, target_group, target_slot);

    // The group's workspaces stay pinned to their monitor
    let slots: Vec<i64> = if target_group != group { (1..=size).collect() } else { vec![target_slot] };
    for s in slots {
        let ws = ws_id(target_monitor, target_group, s);
        send(args.dry_run, "eval", &format!(r#"hl.workspace_rule({{workspace = "{ws}", monitor = "{monitor_name}", persistent = true}})"#)).ok();
    }

    // Pin the window before moving: if something steals focus meanwhile, the right one still moves
    let window = hypr::json("activewindow").ok()
        .and_then(|w| w.get("address").and_then(Value::as_str).map(str::to_string))
        .filter(|a| !a.is_empty())
        .map(|a| format!(r#", window = "address:{a}""#)).unwrap_or_default();
    let lua = match args.action.as_str() {
        "focus" => format!(r#"hl.dsp.focus({{workspace = "{target}"}})"#),
        "move" => format!(r#"hl.dsp.window.move({{workspace = "{target}", follow = false{window}}})"#),
        "movefollow" => format!(r#"hl.dsp.window.move({{workspace = "{target}", follow = true{window}}})"#),
        other => return Err(format!("unknown action: {other}")),
    };
    send(args.dry_run, "dispatch", &lua)
}

fn send(dry_run: bool, kind: &str, lua: &str) -> Result<(), String> {
    if dry_run { println!("{kind} {lua}"); return Ok(()); }
    if kind == "eval" { hypr::eval(lua) } else { hypr::dispatch(lua) }
}
