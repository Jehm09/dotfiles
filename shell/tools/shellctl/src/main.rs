//! shellctl: lo que el shell y Hyprland ejecutan muchas veces o todo el tiempo, en un solo binario.
//! Habla directo con el socket de Hyprland (sin lanzar hyprctl/jq por cada paso).
//!
//!   shellctl ws …        workspaces por monitor (ver workspaces.rs)
//!   shellctl display …   Settings → Display aplicado a Hyprland (ver display.rs)
//!   shellctl idle        pausa hypridle en pantalla completa o con "Keep awake" (ver idle.rs)
//!   shellctl colors …    fondo y colores de todo (ver colors.rs; antes scripts/colors/switchwall.sh)
//!   shellctl tray rescan vuelve a poner en el tray los íconos que se perdieron al cambiar de shell (ver tray.rs)
//!   shellctl mic-button  el botón de mute del micrófono USB mutea ese micrófono en el sistema (ver micbutton.rs)
//!   shellctl share-picker selector para compartir pantalla; xdph lo lanza sin argumentos (ver sharepicker.rs)
//!   shellctl camera …    cámaras: quién las usa y apagarlas sin desenchufar (ver camera.rs)
//!   shellctl cache-clean miniaturas huérfanas o de más y reportes de fallos viejos (ver cache.rs)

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
        _ => Err("uso: shellctl colors … | ws … | display … | idle [--config hypridle.conf] | tray rescan | mic-button | share-picker | cache-clean [--apply] [--daily] | camera watch|set".into()),
    };
    if let Err(e) = result {
        eprintln!("shellctl: {e}");
        std::process::exit(1);
    }
}
