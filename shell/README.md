# shell

My desktop shell for Hyprland, built with [Quickshell](https://quickshell.org) (the official Arch
`quickshell` package). `setup dotfiles` links it as `~/.config/quickshell/shell` and links `hypr/*`
into `~/.config/hypr`.

Saving any file reloads it live. To try changes without touching the running session:

```fish
./dev               # replaces the current shell while it runs; Ctrl+C brings it back
./dev alongside     # next to the current one (two bars, no notification server)
./dev check         # starts for a few seconds, opens every panel and prints only errors
./session           # from a TTY: a full Hyprland session with this hypr/ and this shell
./session --nested  # the same, in a window inside the current session
```

IPC from a terminal: `qs -p . ipc show` lists every target (sidebar, search, settings, lock, mpris…).

## Layout

- `shell.qml`: entry point. `greeter.qml`: the login screen (greetd), same look as the lock screen.
- `common/`: `Theme` (matugen colors, shapes, curves), `Config` (`~/.config/settings/shell/config.json`),
  `Paths`, `AppIcons` and the shared `widgets/`.
- `services/`: system data and logic (audio, media, network, notifications, search, recording,
  wallpapers, weather, updates…).
- `modules/`: the UI. `bar/`, `sidebar/` (panels of the bar; the controls with Super+N), `launcher/` (tap Super), `overview/`, `settings/`
  (Super+I), `lock/`, `notifications/`, `osd/`, `session/`, `media/`, `region/` (screenshot, OCR,
  Lens, recording), `overlay/` (game bar, Super+G), `wallpaperSelector/` and a few more.
- `hypr/`: the Hyprland config in Lua. `hyprland.lua` loads `config/*.lua` in order; per-machine files
  (`monitors.lua`, `workspaces.lua`, `keyboard.lua`) live in `~/.config/hypr` and are not in the repo.
- `matugen/`: color templates (shell, Hyprland, GTK, Qt, fuzzel, Zed).
- `scripts/`: what runs outside QML, grouped by topic; index in [scripts/README.md](scripts/README.md).
- `tools/shellctl/`: Rust binary for what runs often or all the time (workspaces, displays, idle,
  colors, camera, Bluetooth player…). Built by `setup dotfiles`, `./dev` and `./session`.

Settings live in `~/.config/settings/shell/config.json` and state in `~/.local/state/shell/`. The
shared `~/.config/settings/quickshell/config.json` (wallpaper, monitors, theme) is backed up daily to
`~/.local/state/shell/config-backups`.

## Credits

Built on ideas and structure from [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland)
(GPL-3.0), which was the base of this setup until December 2026.
