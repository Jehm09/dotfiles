//! shellctl colors: changes the wallpaper and/or the colors of everything (shell, Hyprland, GTK, Qt, terminal, Zed, VS Code).
//! It is the common path of scripts/colors/switchwall.sh in a single process: reads the config once,
//! talks to Hyprland through the socket, computes the terminal palette in-process and applies the Qt
//! scheme BEFORE revealing the screen. The rare cases (video wallpapers, eyedropper accent, no image)
//! still go through switchwall.sh: the run is handed over as is.
//!
//!   shellctl colors [--image PATH] [--mode dark|light] [--type scheme-…] [--output MONITOR] [--noswitch]
//!   shellctl colors --prewarm PATH      precomputes the expensive parts of a wallpaper (thumbnail, scheme type)
//!
//! Step timings in $XDG_RUNTIME_DIR/switchwall-trace.log (scripts/colors/trace.sh shows them).

use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Instant, SystemTime, UNIX_EPOCH};

use material_colors::color::Rgb;
use material_colors::dynamic_color::{DynamicScheme, Variant};
use material_colors::hct::Hct;
use material_colors::utils::math::{difference_degrees, sanitize_degrees_double};
use serde_json::{Value, json};

use crate::{hypr, sys};

const SCHEME_TYPES: [&str; 9] = ["scheme-content", "scheme-expressive", "scheme-fidelity", "scheme-fruit-salad",
    "scheme-monochrome", "scheme-neutral", "scheme-rainbow", "scheme-tonal-spot", "scheme-vibrant"];
const VIDEO: [&str; 5] = ["mp4", "webm", "mkv", "avi", "mov"];

struct Ctx {
    shell: PathBuf,         // dotfiles/shell
    colors: PathBuf,        // dotfiles/shell/scripts/colors
    config_file: PathBuf,   // ~/.config/settings/quickshell/config.json
    generated: PathBuf,     // ~/.local/state/quickshell/user/generated
    cache: PathBuf,         // ~/.cache/quickshell
    trace: Trace,
}

pub fn run(args: &[String]) -> Result<(), String> {
    let ctx = Ctx::new();
    let mut image = String::new();
    let (mut mode, mut typ, mut output) = (String::new(), String::new(), String::new());
    let mut noswitch = false;
    let mut i = 0;
    while i < args.len() {
        let next = args.get(i + 1).cloned().unwrap_or_default();
        match args[i].as_str() {
            "--prewarm" => { prewarm(&ctx, &next); return Ok(()); }
            // Debug: the terminal palette it would produce (seed mode type [darken]), applying nothing
            "--print-terminal" => {
                let (mode, typ) = (args.get(i + 2).cloned().unwrap_or_default(), args.get(i + 3).cloned().unwrap_or_default());
                let p = TermProps { harmony: 0.6, threshold: 100.0, fg_boost: 0.35, darken: args.get(i + 4).and_then(|d| d.parse().ok()).unwrap_or(0.0) };
                print!("{}", terminal_scss(&next, mode == "dark", &typ, &read_json(&ctx.colors.join("terminal/scheme-base.json")), &p));
                return Ok(());
            }
            "--image" => { image = next; i += 1; }
            "--mode" => { mode = next; i += 1; }
            "--type" => { typ = next; i += 1; }
            "--output" => { output = next; i += 1; }
            "--noswitch" => noswitch = true,
            "--color" => return legacy(&ctx, args),     // accent: eyedropper or hex, rare
            a if image.is_empty() && !a.starts_with("--") => image = a.to_string(),
            _ => {}
        }
        i += 1;
    }
    ctx.trace.mark(&format!("start {}", args.join(" ")));

    let mut cfg = read_json(&ctx.config_file);
    if noswitch { image = str_at(&cfg, &["background", "wallpaperPath"]).to_string(); }
    if image.is_empty() || is_video(&image) || str_at(&cfg, &["appearance", "wallpaperTheming", "enableAppsAndShell"]) == "false" {
        return legacy(&ctx, args);
    }

    // Fixed accent (Settings → Colors): wins over the wallpaper until a new wallpaper is picked, which clears it
    let saved_accent = str_at(&cfg, &["appearance", "palette", "accentColor"]).to_string();
    let accent = if noswitch && is_hex(&saved_accent) { saved_accent.clone() } else { String::new() };
    if !noswitch && !saved_accent.is_empty() { set(&mut cfg, &["appearance", "palette", "accentColor"], json!("")); }

    // Scheme type: the one from Settings or, with "auto", the one that fits the image (cached per image)
    if typ.is_empty() { typ = str_at(&cfg, &["appearance", "palette", "type"]).to_string(); }
    if !SCHEME_TYPES.contains(&typ.as_str()) && typ != "auto" { typ = "auto".into(); }
    if typ == "auto" {
        let detected = scheme_type(&ctx, &cfg, &image);
        ctx.trace.mark(&format!("scheme type ({detected})"));
        typ = if SCHEME_TYPES.contains(&detected.as_str()) { detected } else { "scheme-tonal-spot".into() };
    }
    // Wallpaper with a -dark/-light version next to it: use the one for the requested mode
    if mode == "dark" || mode == "light" { image = mode_variant(&image, &mode); }
    if !noswitch { sys::spawn_detached(&ctx.colors.join("switchwall.sh").to_string_lossy(), &["--check-upscale", &image]); }

    switch(&ctx, &mut cfg, &image, mode, &typ, &accent, &output, noswitch)
}

// ---------------------------------------------------------------- the change

#[allow(clippy::too_many_arguments)]
fn switch(ctx: &Ctx, cfg: &mut Value, image: &str, mut mode: String, typ: &str, accent: &str, output: &str, noswitch: bool) -> Result<(), String> {
    let source_theme = str_at(cfg, &["appearance", "palette", "source"]) == "theme";
    // Only the wallpaper changes (colors come from a fixed theme): the wallpaper animates itself, no freeze
    let freeze = if noswitch || !accent.is_empty() || !source_theme { Freeze::start(ctx) } else {
        settle();
        None
    };

    for pid in sys::pids_named("mpvpaper") { sys::signal(pid, libc::SIGKILL); }
    let monitors = hypr::json("monitors").ok().and_then(|v| v.as_array().cloned()).unwrap_or_default();
    set_wallpaper(cfg, image, output, noswitch, &monitors);
    write_json(&ctx.config_file, cfg)?;
    remove_video_restore();
    ctx.trace.mark("config written");

    if mode != "dark" && mode != "light" {
        let out = capture("gsettings", &["get", "org.gnome.desktop.interface", "color-scheme"]);
        mode = if out.contains("prefer-dark") { "dark".into() } else { "light".into() };
    }
    let dark = mode == "dark";
    // GTK light/dark: a visible change, done once the capture covers the screen
    let wait = freeze.as_ref().map(|f| f.at);
    let gtk = std::thread::spawn(move || {
        wait_capture(wait);
        let (scheme, theme) = if dark { ("prefer-dark", "adw-gtk3-dark") } else { ("prefer-light", "adw-gtk3") };
        let _ = Command::new("gsettings").args(["set", "org.gnome.desktop.interface", "color-scheme", scheme]).status();
        let _ = Command::new("gsettings").args(["set", "org.gnome.desktop.interface", "gtk-theme", theme]).status();
    });
    let _ = fs::create_dir_all(&ctx.generated);

    let props = |k: &str| at(cfg, &["appearance", "wallpaperTheming", "terminalGenerationProps", k]).cloned();
    let force_dark_term = props("forceDarkMode").and_then(|v| v.as_bool()).unwrap_or(false);
    let term_dark = dark || force_dark_term;
    let qt = str_at(cfg, &["appearance", "wallpaperTheming", "enableQtApps"]) != "false";
    let terminal = str_at(cfg, &["appearance", "wallpaperTheming", "enableTerminal"]) != "false";
    let darken = if dark { num_at(cfg, &["appearance", "darkModeSurfaces"]).unwrap_or(0.0) } else { 0.0 };
    let term_alpha = (props("opacity").and_then(|v| v.as_f64()).unwrap_or(1.0) * 100.0).round();

    if source_theme {
        apply_theme(ctx, cfg, &mode, term_dark, qt, terminal, term_alpha, wait)?;
    } else {
        // Shell, Hyprland, GTK, Zed, Qt (matugen templates)
        let src = if accent.is_empty() { colorgen_source(ctx, cfg, image, &monitors) } else { String::new() };
        ctx.trace.mark("colorgen image");
        let mut m = Command::new("matugen");
        m.arg("-c").arg(ctx.shell.join("matugen/config.toml")).args(["--source-color-index", "0"]);
        if accent.is_empty() { m.args(["image", &src]); } else { m.args(["color", "hex", accent]); }
        m.args(["--mode", &mode, "--type", typ]);
        wait_capture(wait);
        run_quiet(&mut m);
        ctx.trace.mark("matugen");
        let _ = fs::create_dir_all(ctx.generated.join("wallpaper"));
        let _ = fs::write(ctx.generated.join("wallpaper/path.txt"), format!("{image}\n"));
        sys::spawn_detached(&ctx.colors.join("wallpaper_preview.sh").to_string_lossy(), &[image]);

        // Terminal: from the same seed as the shell (its primary)
        let colors = read_json(&ctx.generated.join("colors.json"));
        let seed = if accent.is_empty() { str_at(&colors, &["primary"]).to_string() } else { accent.to_string() };
        let term = TermProps {
            harmony: props("harmony").and_then(|v| v.as_f64()).unwrap_or(0.8),
            threshold: props("harmonizeThreshold").and_then(|v| v.as_f64()).unwrap_or(100.0),
            fg_boost: props("termFgBoost").and_then(|v| v.as_f64()).unwrap_or(0.35),
            darken: if term_dark { num_at(cfg, &["appearance", "darkModeSurfaces"]).unwrap_or(0.0) } else { 0.0 },
        };
        let scheme_base = read_json(&ctx.colors.join("terminal/scheme-base.json"));
        let scss = terminal_scss(&seed, term_dark, typ, &scheme_base, &term);
        let _ = sys::write_atomic(&ctx.generated.join("material_colors.scss"), &scss);
        ctx.trace.mark("terminal palette");
        if darken > 0.0 { darken_gtk(darken); }
        if terminal { apply_kitty(ctx, &scss, term_alpha); }
        ctx.trace.mark("kitty");
        if qt {
            let path = PathBuf::from(sys::xdg("XDG_DATA_HOME", ".local/share")).join("color-schemes/MaterialYouShell.colors");
            apply_kde(&path, darken, &[]);
            ctx.trace.mark("qt colors");
        }
    }
    let _ = gtk.join();
    // The icon theme's version for this mode (Papirus-Dark / Papirus-Light). After the Qt colors: both write kdeglobals
    sys::spawn_detached(&ctx.colors.with_file_name("apps").join("icon_themes.py").to_string_lossy(), &["mode", &mode]);
    drop(freeze);   // reveals
    if !source_theme { sys::spawn_detached(&ctx.colors.join("code/material-code-set-color.sh").to_string_lossy(), &[]); }
    ctx.trace.mark("end");
    Ok(())
}

/// Fixed theme (Catppuccin, Tokyo Night…): themes/build_theme.py builds what matugen would get from the wallpaper.
#[allow(clippy::too_many_arguments)]
fn apply_theme(ctx: &Ctx, cfg: &Value, mode: &str, term_dark: bool, qt: bool, terminal: bool, term_alpha: f64, wait: Option<Instant>) -> Result<(), String> {
    let tmp = ctx.generated.join("theme-matugen.json");
    let scss_path = ctx.generated.join("material_colors.scss");
    let kde_dir = PathBuf::from(sys::xdg("XDG_DATA_HOME", ".local/share")).join("color-schemes");
    let ok = Command::new("python3").arg(ctx.colors.join("themes/build_theme.py"))
        .args(["--dark", str_at(cfg, &["appearance", "palette", "theme", "dark"]), "--light", str_at(cfg, &["appearance", "palette", "theme", "light"])])
        .args(["--mode", mode, "--term-mode", if term_dark { "dark" } else { mode }])
        .arg("--matugen").arg(&tmp).arg("--scss").arg(&scss_path)
        .args(["--image", str_at(cfg, &["background", "wallpaperPath"])]).arg("--kde-dir").arg(&kde_dir)
        .stdout(Stdio::null()).status().is_ok_and(|s| s.success());
    if !ok { return Err("build_theme.py failed".into()); }
    ctx.trace.mark("theme built");
    wait_capture(wait);
    // matugen (templates) in parallel with kitty and Qt
    let mut m = Command::new("matugen");
    m.arg("-c").arg(ctx.shell.join("matugen/config.toml")).arg("json").arg(&tmp).args(["-m", mode]);
    let child = m.stdout(Stdio::null()).stderr(Stdio::null()).spawn();
    let scss = fs::read_to_string(&scss_path).unwrap_or_default();
    if terminal { apply_kitty(ctx, &scss, term_alpha); }
    if qt { apply_kde(&kde_dir.join("ThemePreset.colors"), 0.0, &["AccentColor", "LastUsedCustomAccentColor", "accentColorFromWallpaper"]); }
    if let Ok(mut c) = child { let _ = c.wait(); }
    ctx.trace.mark("theme preset: matugen + kitty + qt");
    // Zed: exact theme colors if it has an official version (not critical: after the reveal)
    sys::spawn_detached("python3", &[&ctx.colors.join("themes/zed_official.py").to_string_lossy(), "--dark",
        str_at(cfg, &["appearance", "palette", "theme", "dark"]), "--light", str_at(cfg, &["appearance", "palette", "theme", "light"])]);
    Ok(())
}

/// What this command doesn't do is still done by switchwall.sh (SWITCHWALL_LEGACY avoids a call back)
fn legacy(ctx: &Ctx, args: &[String]) -> Result<(), String> {
    use std::os::unix::process::CommandExt;
    let err = Command::new(ctx.colors.join("switchwall.sh")).args(args).env("SWITCHWALL_LEGACY", "1").exec();
    Err(format!("switchwall.sh: {err}"))
}

// ---------------------------------------------------------------- transition

/// Freezes the screen (the shell covers it with a capture) and reveals it when dropped, however it ends.
/// Without Hyprland (or the shell) there's nothing to freeze: None, and no waiting for the capture.
struct Freeze { at: Instant }
impl Freeze {
    fn start(ctx: &Ctx) -> Option<Self> {
        settle();
        hypr::dispatch("hl.dsp.global(\"quickshell:themeTransitionFreeze\")").ok()?;
        ctx.trace.mark("freeze");
        Some(Freeze { at: Instant::now() })
    }
}
impl Drop for Freeze {
    fn drop(&mut self) {
        // Colors are already written: the bar re-reads them if they didn't exist at startup (new machine)
        let _ = hypr::dispatch("hl.dsp.global(\"quickshell:themeReload\")");
        let _ = hypr::dispatch("hl.dsp.global(\"quickshell:themeTransitionReveal\")");
        Trace::new().mark("reveal");
    }
}
/// If it comes from a picker that is closing, let its animation finish before the capture
fn settle() {
    if let Some(s) = std::env::var("SWITCHWALL_SETTLE").ok().and_then(|v| v.parse::<f64>().ok()) {
        std::thread::sleep(std::time::Duration::from_secs_f64(s.max(0.0)));
    }
}
/// The capture takes a couple of frames to be on screen: the first visible change waits ~40 ms after freeze
fn wait_capture(at: Option<Instant>) {
    if let Some(left) = at.and_then(|a| std::time::Duration::from_millis(40).checked_sub(a.elapsed())) {
        std::thread::sleep(left);
    }
}

// ---------------------------------------------------------------- wallpaper and caches

/// With --output: every monitor is pinned to the wallpaper it already shows and the chosen one to the new one;
/// without --output the pins are cleared; with --noswitch (light/dark) they're left alone.
fn set_wallpaper(cfg: &mut Value, path: &str, output: &str, keep: bool, monitors: &[Value]) {
    let own = at(cfg, &["background", "monitorWallpapers"]).and_then(Value::as_array).cloned().unwrap_or_default();
    let old = str_at(cfg, &["background", "wallpaperPath"]).to_string();
    set(cfg, &["background", "wallpaperPath"], json!(path));
    if keep { return; }
    let list: Vec<Value> = if output.is_empty() { Vec::new() } else {
        monitors.iter().filter_map(|m| m.get("name").and_then(Value::as_str)).map(|o| {
            let p = if o == output { path.to_string() } else {
                own.iter().find(|e| e.get("output").and_then(Value::as_str) == Some(o))
                    .and_then(|e| e.get("path").and_then(Value::as_str)).unwrap_or(&old).to_string()
            };
            json!({ "output": o, "path": p })
        }).collect()
    };
    set(cfg, &["background", "monitorWallpapers"], Value::Array(list));
}

fn remove_video_restore() {
    let dir = PathBuf::from(sys::xdg("XDG_STATE_HOME", ".local/state")).join("shell");
    let _ = fs::create_dir_all(&dir);
    let _ = sys::write_atomic(&dir.join("restore-video-wallpaper.sh"),
        "#!/bin/bash\n# The content of this script will be generated by switchwall.sh - Don't modify it by yourself.\n");
}

/// Key for the per-image caches (same as switchwall.sh): sha1("path:mtime"), 16 characters
fn image_key(img: &str) -> String {
    let mtime = fs::metadata(img).ok().and_then(|m| m.modified().ok())
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok()).map(|d| d.as_secs()).unwrap_or(0);
    sha1_smol::Sha1::from(format!("{img}:{mtime}")).digest().to_string()[..16].to_string()
}

/// ≤512 px copy of the wallpaper to pick colors from: matugen reads a 4K PNG in ~170 ms and the thumbnail in ~27 ms
fn colorgen_image(ctx: &Ctx, img: &str) -> String {
    let dir = ctx.cache.join("colorgen");
    let thumb = dir.join(format!("{}.png", image_key(img)));
    if !thumb.exists() {
        let _ = fs::create_dir_all(&dir);
        let ok = Command::new("magick").arg(img).args(["-resize", "512x512>"]).arg(&thumb)
            .stderr(Stdio::null()).status().is_ok_and(|s| s.success());
        if !ok { return img.to_string(); }
        // Only the last 60 wallpapers (~125 KB each): older ones are recomputed if they come back
        prune(&dir, 60);
        prune(&ctx.cache.join("scheme-type"), 60);
    }
    thumb.to_string_lossy().into_owned()
}

/// With different wallpapers per monitor, colors come from an image with a slice of each one (in order)
fn colorgen_source(ctx: &Ctx, cfg: &Value, img: &str, monitors: &[Value]) -> String {
    let own = at(cfg, &["background", "monitorWallpapers"]).and_then(Value::as_array).cloned().unwrap_or_default();
    let global = str_at(cfg, &["background", "wallpaperPath"]);
    let mut mons: Vec<&Value> = monitors.iter().collect();
    mons.sort_by_key(|m| m.get("x").and_then(Value::as_i64).unwrap_or(0));
    let mut paths: Vec<String> = Vec::new();
    for m in mons {
        let name = m.get("name").and_then(Value::as_str).unwrap_or("");
        let p = own.iter().find(|e| e.get("output").and_then(Value::as_str) == Some(name))
            .and_then(|e| e.get("path").and_then(Value::as_str)).unwrap_or(global).to_string();
        if !paths.contains(&p) { paths.push(p); }
    }
    if paths.len() < 2 || paths.iter().any(|p| !Path::new(p).is_file() || is_video(p)) { return colorgen_image(ctx, img); }
    let key: String = paths.iter().map(|p| format!("{p}:{};", image_key(p))).collect();
    let out = ctx.cache.join("colorgen").join(format!("composite-{}.png", &sha1_smol::Sha1::from(key).digest().to_string()[..16]));
    if !out.exists() {
        let _ = fs::create_dir_all(out.parent().unwrap());
        let w = 1024 / paths.len();
        let mut cmd = Command::new("magick");
        for p in &paths {
            cmd.args(["(", &format!("{p}[0]"), "-resize", &format!("{w}x512^"), "-gravity", "center", "-extent", &format!("{w}x512"), ")"]);
        }
        if !cmd.args(["+append", "+repage"]).arg(&out).stderr(Stdio::null()).status().is_ok_and(|s| s.success()) {
            return colorgen_image(ctx, img);
        }
    }
    out.to_string_lossy().into_owned()
}

/// Scheme type for "auto" (~130 ms of Python analyzing the image): once per image
fn scheme_type(ctx: &Ctx, cfg: &Value, img: &str) -> String {
    if str_at(cfg, &["appearance", "palette", "source"]) == "theme" { return "auto".into(); }
    let file = ctx.cache.join("scheme-type").join(image_key(img));
    if let Ok(t) = fs::read_to_string(&file) && !t.trim().is_empty() { return t.trim().to_string(); }
    let venv = std::env::var("ILLOGICAL_IMPULSE_VIRTUAL_ENV").ok().filter(|v| !v.contains('$') && !v.is_empty())
        .unwrap_or_else(|| sys::xdg("XDG_STATE_HOME", ".local/state") + "/quickshell/.venv");
    let detected = capture(&format!("{venv}/bin/python3"), &[&ctx.colors.join("scheme_for_image.py").to_string_lossy(), img]);
    let detected = detected.trim().to_string();
    if !detected.is_empty() {
        let _ = fs::create_dir_all(file.parent().unwrap());
        let _ = fs::write(&file, &detected);
    }
    detected
}

/// The expensive parts of a wallpaper, ahead of time (the picker asks on hover): applying it later is instant
fn prewarm(ctx: &Ctx, img: &str) {
    if img.is_empty() || is_video(img) || !Path::new(img).is_file() { return; }
    let cfg = read_json(&ctx.config_file);
    colorgen_image(ctx, img);
    if !SCHEME_TYPES.contains(&str_at(&cfg, &["appearance", "palette", "type"])) { scheme_type(ctx, &cfg, img); }
}

fn mode_variant(img: &str, mode: &str) -> String {
    let p = Path::new(img);
    let (Some(dir), Some(stem), Some(ext)) = (p.parent(), p.file_stem().and_then(|s| s.to_str()), p.extension().and_then(|s| s.to_str())) else { return img.into() };
    let base = stem.strip_suffix("-dark").or_else(|| stem.strip_suffix("-light")).unwrap_or(stem);
    for cand in [dir.join(format!("{base}-{mode}.{ext}")), dir.join(format!("{base}.{ext}"))] {
        if cand.is_file() { return cand.to_string_lossy().into_owned(); }
    }
    img.into()
}

fn prune(dir: &Path, keep: usize) {
    let Ok(entries) = fs::read_dir(dir) else { return };
    let mut files: Vec<(SystemTime, PathBuf)> = entries.filter_map(|e| {
        let e = e.ok()?;
        Some((e.metadata().ok()?.modified().ok()?, e.path()))
    }).collect();
    files.sort_by_key(|f| std::cmp::Reverse(f.0));
    for (_, f) in files.into_iter().skip(keep) { let _ = fs::remove_file(f); }
}

// ---------------------------------------------------------------- terminal

struct TermProps { harmony: f64, threshold: f64, fg_boost: f64, darken: f64 }

fn variant(typ: &str) -> Variant {
    match typ {
        "scheme-fruit-salad" => Variant::FruitSalad, "scheme-expressive" => Variant::Expressive,
        "scheme-monochrome" => Variant::Monochrome, "scheme-rainbow" => Variant::Rainbow,
        "scheme-neutral" => Variant::Neutral, "scheme-fidelity" => Variant::Fidelity,
        "scheme-content" => Variant::Content, "scheme-vibrant" => Variant::Vibrant,
        _ => Variant::TonalSpot,
    }
}

/// material_colors.scss: the Material tokens of the terminal scheme and term0..15 (the base gruvbox palette
/// harmonized with the shell color). Same math as generate_colors_material.py.
fn terminal_scss(seed: &str, dark: bool, typ: &str, base: &Value, p: &TermProps) -> String {
    let rgb: Rgb = seed.parse().unwrap_or(Rgb::new(0x7a, 0xa2, 0xf7));
    let s = DynamicScheme::by_variant(rgb, &variant(typ), dark, Some(0.0));
    let mut tokens: Vec<(String, Rgb)> = vec![
        ("primary_paletteKeyColor".into(), s.primary_palette_key_color()),
        ("secondary_paletteKeyColor".into(), s.secondary_palette_key_color()),
        ("tertiary_paletteKeyColor".into(), s.tertiary_palette_key_color()),
        ("neutral_paletteKeyColor".into(), s.neutral_palette_key_color()),
        ("neutral_variant_paletteKeyColor".into(), s.neutral_variant_palette_key_color()),
    ];
    macro_rules! add { ($($name:literal => $m:ident),* $(,)?) => { $( tokens.push(($name.into(), s.$m())); )* } }
    add!("background" => background, "onBackground" => on_background, "surface" => surface, "surfaceDim" => surface_dim,
        "surfaceBright" => surface_bright, "surfaceContainerLowest" => surface_container_lowest,
        "surfaceContainerLow" => surface_container_low, "surfaceContainer" => surface_container,
        "surfaceContainerHigh" => surface_container_high, "surfaceContainerHighest" => surface_container_highest,
        "onSurface" => on_surface, "surfaceVariant" => surface_variant, "onSurfaceVariant" => on_surface_variant,
        "inverseSurface" => inverse_surface, "inverseOnSurface" => inverse_on_surface, "outline" => outline,
        "outlineVariant" => outline_variant, "shadow" => shadow, "scrim" => scrim, "surfaceTint" => surface_tint,
        "primary" => primary, "onPrimary" => on_primary, "primaryContainer" => primary_container,
        "onPrimaryContainer" => on_primary_container, "inversePrimary" => inverse_primary,
        "secondary" => secondary, "onSecondary" => on_secondary, "secondaryContainer" => secondary_container,
        "onSecondaryContainer" => on_secondary_container, "tertiary" => tertiary, "onTertiary" => on_tertiary,
        "tertiaryContainer" => tertiary_container, "onTertiaryContainer" => on_tertiary_container,
        "error" => error, "onError" => on_error, "errorContainer" => error_container, "onErrorContainer" => on_error_container,
        "primaryFixed" => primary_fixed, "primaryFixedDim" => primary_fixed_dim, "onPrimaryFixed" => on_primary_fixed,
        "onPrimaryFixedVariant" => on_primary_fixed_variant, "secondaryFixed" => secondary_fixed,
        "secondaryFixedDim" => secondary_fixed_dim, "onSecondaryFixed" => on_secondary_fixed,
        "onSecondaryFixedVariant" => on_secondary_fixed_variant, "tertiaryFixed" => tertiary_fixed,
        "tertiaryFixedDim" => tertiary_fixed_dim, "onTertiaryFixed" => on_tertiary_fixed,
        "onTertiaryFixedVariant" => on_tertiary_fixed_variant);
    let get = |tokens: &[(String, Rgb)], k: &str| tokens.iter().find(|(n, _)| n == k).map(|(_, c)| *c).unwrap();
    let success = if dark {
        [("success", "#B5CCBA"), ("onSuccess", "#213528"), ("successContainer", "#374B3E"), ("onSuccessContainer", "#D1E9D6")]
    } else {
        [("success", "#4F6354"), ("onSuccess", "#FFFFFF"), ("successContainer", "#D1E8D5"), ("onSuccessContainer", "#0C1F13")]
    };
    let mut extra: Vec<(String, Rgb)> = success.iter().map(|(k, v)| (k.to_string(), v.parse::<Rgb>().unwrap())).collect();

    // term0..15: the base harmonized toward the key color; background and text from the scheme
    let key = Hct::new(get(&tokens, "primary_paletteKeyColor"));
    let mut term: Vec<(String, Rgb)> = Vec::new();
    if let Some(src) = base.get(if dark { "dark" } else { "light" }).and_then(Value::as_object) {
        for (name, val) in src {
            let c: Rgb = val.as_str().unwrap_or("#000000").parse().unwrap_or(Rgb::new(0, 0, 0));
            let out = match name.as_str() {
                "term0" => boost(get(&tokens, "surfaceContainerLow"), 1.2, 0.95),
                "term15" => boost(get(&tokens, "onSurface"), 3.0, 1.0),
                _ => boost(harmonize(c, key, p.threshold, p.harmony), 1.0, 1.0 + p.fg_boost * if dark { 1.0 } else { -1.0 }),
            };
            term.push((name.clone(), out));
        }
    }
    // Darker surfaces in dark mode (Settings → darkModeSurfaces), like the shell
    if dark && p.darken > 0.0 {
        let f = 1.0 + p.darken * 0.5;
        for (name, c) in tokens.iter_mut().chain(term.iter_mut()) {
            if ["background", "surface", "surfaceDim", "surfaceBright", "surfaceContainerLowest", "surfaceContainerLow",
                "surfaceContainer", "surfaceContainerHigh", "surfaceContainerHighest", "term0"].contains(&name.as_str()) {
                *c = darken_rgb(*c, f);
            }
        }
    }
    let mut out = format!("$darkmode: {};\n$transparent: False;\n", if dark { "True" } else { "False" });
    tokens.append(&mut extra);
    for (n, c) in tokens.iter().chain(term.iter()) { out += &format!("${n}: {};\n", hex(*c).to_uppercase()); }
    out
}

fn harmonize(design: Rgb, source: Hct, threshold: f64, harmony: f64) -> Rgb {
    let from = Hct::new(design);
    let rotation = (difference_degrees(from.get_hue(), source.get_hue()) * harmony).min(threshold);
    let dir = if sanitize_degrees_double(source.get_hue() - from.get_hue()) <= 180.0 { 1.0 } else { -1.0 };
    Hct::from(sanitize_degrees_double(from.get_hue() + rotation * dir), from.get_chroma(), from.get_tone()).into()
}
fn boost(c: Rgb, chroma: f64, tone: f64) -> Rgb {
    let h = Hct::new(c);
    Hct::from(h.get_hue(), h.get_chroma() * chroma, h.get_tone() * tone).into()
}
fn darken_rgb(c: Rgb, f: f64) -> Rgb {
    let d = |v: u8| ((v as f64) / f).max(0.0) as u8;
    Rgb::new(d(c.red), d(c.green), d(c.blue))
}
fn hex(c: Rgb) -> String { format!("#{:02x}{:02x}{:02x}", c.red, c.green, c.blue) }

/// kitty: template with the colors and SIGUSR1 to each kitty (reloads its config)
fn apply_kitty(ctx: &Ctx, scss: &str, alpha: f64) {
    let Ok(mut text) = fs::read_to_string(ctx.colors.join("terminal/kitty-theme.conf")) else { return };
    let mut vars: Vec<(String, String)> = scss.lines().filter_map(|l| {
        let (k, v) = l.split_once(':')?;
        Some((k.trim().to_string(), v.trim().trim_end_matches(';').trim().to_string()))
    }).collect();
    // Background/text: fixed themes send them apart ($termBg/$termFg); otherwise term0/term7
    if !vars.iter().any(|(k, _)| k == "$termBg") {
        let find = |k: &str| vars.iter().find(|(n, _)| n == k).map(|(_, v)| v.clone());
        if let (Some(bg), Some(fg)) = (find("$term0"), find("$term7")) {
            vars.push(("$termBg".into(), bg));
            vars.push(("$termFg".into(), fg));
        }
    }
    for (k, v) in &vars { text = text.replace(&format!("{k} #"), v.trim_start_matches('#')); }
    text += &format!("background_opacity {:.2}\n", alpha / 100.0);
    let dir = ctx.generated.join("terminal");
    let _ = fs::create_dir_all(&dir);
    let _ = sys::write_atomic(&dir.join("kitty-theme.conf"), &text);
    for pid in sys::pids_named("kitty") { sys::signal(pid, libc::SIGUSR1); }
}

// ---------------------------------------------------------------- GTK and Qt

/// Darker GTK surfaces in dark mode (inside the prefers-color-scheme: dark block)
fn darken_gtk(factor: f64) {
    let f = 1.0 + factor * 0.5;
    const VARS: [&str; 6] = ["window_bg_color", "headerbar_bg_color", "popover_bg_color", "view_bg_color", "card_bg_color", "sidebar_bg_color"];
    for v in ["gtk-3.0", "gtk-4.0"] {
        let path = PathBuf::from(sys::xdg("XDG_CONFIG_HOME", ".config")).join(v).join("gtk.css");
        let Ok(css) = fs::read_to_string(&path) else { continue };
        let mut in_dark = false;
        let lines: Vec<String> = css.lines().map(|line| {
            if line.contains("prefers-color-scheme: dark") { in_dark = true; } else if in_dark && line.contains("@media") { in_dark = false; }
            if !in_dark { return line.to_string(); }
            let t = line.trim_start();
            let Some(rest) = t.strip_prefix("@define-color") else { return line.to_string() };
            let mut parts = rest.split_whitespace();
            let (Some(name), Some(color)) = (parts.next(), parts.next()) else { return line.to_string() };
            if !VARS.contains(&name) || color.len() < 7 || !is_hex(&color[..7]) { return line.to_string(); }
            let dark = hex(darken_rgb(color[..7].parse().unwrap(), f)).to_uppercase();
            line.replacen(&color[..7], &dark, 1)
        }).collect();
        let _ = fs::write(&path, lines.join("\n"));
    }
}

/// KDE scheme into kdeglobals + a notice to open Qt apps (what plasma-apply-colorscheme did; it came with
/// plasma-workspace, which is no longer installed; see kde/bin/plasma-apply-colorscheme). `darken` darkens backgrounds.
fn apply_kde(scheme_path: &Path, darken: f64, drop_general: &[&str]) {
    let Ok(scheme_text) = fs::read_to_string(scheme_path) else { return };
    let mut scheme = Ini::parse(&scheme_text);
    if darken > 0.0 {
        let f = 1.0 + darken * 0.5;
        for (_, keys) in scheme.0.iter_mut() {
            for (k, v) in keys.iter_mut() {
                let bg = ["BackgroundNormal", "BackgroundAlternate", "Inactive.BackgroundNormal", "Inactive.BackgroundAlternate"];
                if bg.contains(&k.as_str()) && is_hex(v) { *v = hex(darken_rgb(v.parse().unwrap(), f)).to_uppercase(); }
            }
        }
        // The same darkened .colors, in case someone applies it again by hand
        let _ = fs::write(scheme_path, scheme.write());
    }
    let globals_path = PathBuf::from(sys::xdg("XDG_CONFIG_HOME", ".config")).join("kdeglobals");
    let mut globals = Ini::parse(&fs::read_to_string(&globals_path).unwrap_or_default());
    let copied = |s: &str| s.starts_with("Colors:") || s.starts_with("ColorEffects:") || s == "WM";
    globals.0.retain(|(s, _)| !copied(s));
    for (s, keys) in &scheme.0 { if copied(s) { globals.0.push((s.clone(), keys.clone())); } }
    let id = scheme.get("General", "ColorScheme").unwrap_or("MaterialYouShell").to_string();
    globals.set("General", "ColorScheme", &id);
    globals.remove("General", "ColorSchemeHash");
    for k in drop_general { globals.remove("General", k); }
    if let Some(c) = scheme.get("KDE", "contrast").map(str::to_string) { globals.set("KDE", "contrast", &c); }
    let _ = sys::write_atomic(&globals_path, &globals.write());
    let _ = Command::new("dbus-send").args(["--session", "--type=signal", "/KGlobalSettings",
        "org.kde.KGlobalSettings.notifyChange", "int32:0", "int32:0"]).stdout(Stdio::null()).stderr(Stdio::null()).spawn();
}

/// Minimal KConfig INI: sections and keys in order, no comments
struct Ini(Vec<(String, Vec<(String, String)>)>);
impl Ini {
    fn parse(text: &str) -> Self {
        let mut out: Vec<(String, Vec<(String, String)>)> = Vec::new();
        for line in text.lines() {
            let l = line.trim();
            if l.is_empty() || l.starts_with('#') || l.starts_with(';') { continue; }
            if l.starts_with('[') && l.ends_with(']') {
                // "[Colors:Header][Inactive]" is a single section
                out.push((l[1..l.len() - 1].to_string(), Vec::new()));
            } else if let Some((k, v)) = l.split_once('=') {
                if out.is_empty() { out.push((String::new(), Vec::new())); }
                out.last_mut().unwrap().1.push((k.to_string(), v.to_string()));
            }
        }
        Ini(out)
    }
    fn get(&self, s: &str, k: &str) -> Option<&str> {
        self.0.iter().find(|(n, _)| n == s)?.1.iter().find(|(n, _)| n == k).map(|(_, v)| v.as_str())
    }
    fn set(&mut self, s: &str, k: &str, v: &str) {
        if !self.0.iter().any(|(n, _)| n == s) { self.0.push((s.to_string(), Vec::new())); }
        let keys = &mut self.0.iter_mut().find(|(n, _)| n == s).unwrap().1;
        match keys.iter_mut().find(|(n, _)| n == k) { Some(e) => e.1 = v.to_string(), None => keys.push((k.to_string(), v.to_string())) }
    }
    fn remove(&mut self, s: &str, k: &str) {
        if let Some((_, keys)) = self.0.iter_mut().find(|(n, _)| n == s) { keys.retain(|(n, _)| n != k); }
    }
    fn write(&self) -> String {
        let mut out = String::new();
        for (s, keys) in &self.0 {
            if !s.is_empty() { out += &format!("[{s}]\n"); }
            for (k, v) in keys { out += &format!("{k}={v}\n"); }
            out.push('\n');
        }
        out
    }
}

// ---------------------------------------------------------------- utilidades

impl Ctx {
    fn new() -> Self {
        // hyprland.lua exports SHELL_DIR; otherwise the binary lives in shell/tools/shellctl/target/release/
        let shell = std::env::var("SHELL_DIR").ok().filter(|s| !s.is_empty()).map(PathBuf::from)
            .or_else(|| std::env::current_exe().ok().and_then(|e| e.ancestors().nth(5).map(Path::to_path_buf)))
            .unwrap_or_default();
        Ctx {
            colors: shell.join("scripts/colors"),
            config_file: PathBuf::from(sys::xdg("XDG_CONFIG_HOME", ".config")).join("settings/quickshell/config.json"),
            generated: PathBuf::from(sys::xdg("XDG_STATE_HOME", ".local/state")).join("quickshell/user/generated"),
            cache: PathBuf::from(sys::xdg("XDG_CACHE_HOME", ".cache")).join("quickshell"),
            trace: Trace::new(),
            shell,
        }
    }
}

/// Timing of each step (same format as switchwall.sh: "seconds.micro text")
struct Trace { path: PathBuf }
impl Trace {
    fn new() -> Self { Trace { path: PathBuf::from(format!("{}/switchwall-trace.log", sys::runtime_dir())) } }
    fn mark(&self, what: &str) {
        let now = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default();
        let line = format!("{}.{:06} {what}\n", now.as_secs(), now.subsec_micros());
        let fresh = what.starts_with("start ");
        let file = fs::OpenOptions::new().create(true).write(true).append(!fresh).truncate(fresh).open(&self.path);
        if let Ok(mut f) = file { let _ = f.write_all(line.as_bytes()); }
    }
}

fn at<'a>(v: &'a Value, path: &[&str]) -> Option<&'a Value> { path.iter().try_fold(v, |v, k| v.get(*k)) }
fn str_at<'a>(v: &'a Value, path: &[&str]) -> &'a str {
    match at(v, path) { Some(Value::String(s)) => s, Some(Value::Bool(true)) => "true", Some(Value::Bool(false)) => "false", _ => "" }
}
fn num_at(v: &Value, path: &[&str]) -> Option<f64> { at(v, path).and_then(Value::as_f64) }
fn set(v: &mut Value, path: &[&str], val: Value) {
    let mut cur = v;
    for k in &path[..path.len() - 1] {
        if !cur.get(*k).is_some_and(Value::is_object) { cur[*k] = json!({}); }
        cur = cur.get_mut(*k).unwrap();
    }
    cur[path[path.len() - 1]] = val;
}
fn read_json(path: &Path) -> Value {
    fs::read_to_string(path).ok().and_then(|t| serde_json::from_str(&t).ok()).unwrap_or(json!({}))
}
fn write_json(path: &Path, v: &Value) -> Result<(), String> {
    if !path.exists() { return Ok(()); }
    let text = serde_json::to_string_pretty(v).map_err(|e| e.to_string())? + "\n";
    sys::write_atomic(path, &text)
}
fn is_video(p: &str) -> bool {
    Path::new(p).extension().and_then(|e| e.to_str()).is_some_and(|e| VIDEO.contains(&e.to_lowercase().as_str()))
}
fn is_hex(s: &str) -> bool {
    let h = s.trim_start_matches('#');
    h.len() == 6 && h.chars().all(|c| c.is_ascii_hexdigit())
}
fn capture(program: &str, args: &[&str]) -> String {
    Command::new(program).args(args).stderr(Stdio::null()).output().map(|o| String::from_utf8_lossy(&o.stdout).into_owned()).unwrap_or_default()
}
fn run_quiet(cmd: &mut Command) { let _ = cmd.stdout(Stdio::null()).stderr(Stdio::null()).status(); }

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recognizes_hex_and_videos() {
        assert!(is_hex("#7aa2f7"));
        assert!(!is_hex("#7aa2") && !is_hex("#zzzzzz") && !is_hex("transparent"));
        assert!(is_video("/w/loop.mp4") && !is_video("/w/photo.png"));
    }

    #[test]
    fn picks_the_wallpaper_of_the_mode() {
        let dir = std::env::temp_dir().join(format!("shellctl-test-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        for name in ["a-dark.png", "a-light.png", "b.png"] { fs::write(dir.join(name), "").unwrap(); }
        let at = |name: &str| dir.join(name).to_string_lossy().into_owned();
        assert_eq!(mode_variant(&at("a-dark.png"), "light"), at("a-light.png"));
        assert_eq!(mode_variant(&at("b.png"), "dark"), at("b.png"));
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn darkens_and_writes_colors() {
        let c = "#804020".parse::<Rgb>().unwrap();
        assert_eq!(hex(c), "#804020");
        assert_eq!(hex(darken_rgb(c, 1.0)), "#804020");
        assert_eq!(hex(darken_rgb(c, 2.0)), "#402010");
    }
}
