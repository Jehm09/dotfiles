//! shellctl: what the shell and Hyprland run often or all the time, in a single binary.
//! Talks to the Hyprland socket directly (no hyprctl/jq process per step).
//!
//!   shellctl ws …        per-monitor workspaces (see workspaces.rs)
//!   shellctl display …   Settings → Display applied to Hyprland (see display.rs)
//!   shellctl idle        pauses hypridle on fullscreen or with "Keep awake" (see idle.rs)
//!   shellctl colors …    wallpaper and colors for everything (see colors.rs)
//!   shellctl tray rescan re-adds tray icons lost when switching shells (see tray.rs)
//!   shellctl mic-button  the USB mic's mute button mutes that mic system-wide (see micbutton.rs)
//!   shellctl share-picker screen share picker; xdph runs it with no arguments (see sharepicker.rs)
//!   shellctl camera …    cameras: who uses them, and turning them off without unplugging (see camera.rs)
//!   shellctl cache-clean orphaned or excess thumbnails and old crash reports (see cache.rs)
//!   shellctl bt-player   Bluetooth headphone buttons: a single player for BlueZ (see btplayer.rs)
//!   shellctl usb-watch   USB devices plugged or unplugged, for the shell notice (see usb.rs)

mod btplayer;
mod cache;
mod camera;
mod colors;
mod display;
mod hypr;
mod idle;
mod micbutton;
mod monitors;
mod sharepicker;
mod sys;
mod tray;
mod usb;
mod workspaces;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let result = match args.first().map(String::as_str) {
        Some("share-picker") => sharepicker::run(&args[1..]),
        _ if sharepicker::launched_by_portal() => sharepicker::run(&args),
        Some("colors") => colors::run(&args[1..]),
        Some("ws") => workspaces::run(&args[1..]),
        Some("display") => display::run(&args[1..]),
        Some("idle") => idle::run(&args[1..]),
        Some("tray") => tray::run(&args[1..]),
        Some("mic-button") => micbutton::run(&args[1..]),
        Some("cache-clean") => cache::run(&args[1..]),
        Some("camera") => camera::run(&args[1..]),
        Some("bt-player") => btplayer::run(&args[1..]),
        Some("usb-watch") => usb::run(&args[1..]),
        _ => Err("usage: shellctl colors … | ws … | display … | idle [--config hypridle.conf] | tray rescan | mic-button | share-picker | cache-clean [--apply] [--daily] | camera watch|set | bt-player | usb-watch".into()),
    };
    if let Err(e) = result {
        eprintln!("shellctl: {e}");
        std::process::exit(1);
    }
}
