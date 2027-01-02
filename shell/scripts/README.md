# scripts

Everything the shell and Hyprland run outside QML, grouped by topic (not by language).
Only what something uses is here; a script nothing calls anymore gets deleted.

| Folder | What it does | Called by |
|---|---|---|
| `apps/` | `launch_first_available.sh` (first installed app from a list), `launch_browser.sh`, `open-in-editor.sh`, `icon_themes.py` (icon theme: list, apply, files for the shell), `window_origin.py` (icon and name of windows whose class says nothing) | `hypr/config/variables.lua`, Settings → Themes |
| `audio/` | `equalizer.py`, `noise_suppression.py`: PipeWire filter-chains (equalizer, mic RNNoise) | Settings → Sound |
| `bluetooth/` | `bt_agent.py`: BlueZ pairing agent (PIN / confirm) | Settings → Bluetooth |
| `calendar/` | `calendar_sync.py` (Evolution events → JSON), `notify.sh` (reminder with "open"/"join") | `services/CalendarEvents` |
| `colors/` | `switchwall.sh` (change wallpaper and regenerate colors), fixed themes (`themes/`) and how they reach the terminal, VS Code, KDE/Qt | Settings → Themes/Background, `services/Wallpapers` |
| `cursor/` | `cursors.py`: installed cursor themes with previews, and applying one | Settings → Appearance |
| `gaming/` | `mangohud-toggle.sh` | Super+Shift+G |
| `greeter/` | install and sync the greetd login screen | `setup` (`cmd/lib/greeter.sh`), Settings → Lock screen |
| `hyprland/` | `hyprconfigurator.py`: edits values in `hypr/config/overrides.lua` (game mode) | `services/Toggles` |
| `idle/` | `resume-repaint.sh` (repaints after suspend) | `hypr/hypridle.conf` |
| `images/` | `ocr-region.sh`, `lens-search.sh`, `snip_to_search.sh` (region → OCR / Google Lens), `explain-region.py` (translate/explain with Claude), `viewer-refit.sh`, `wallpaper-fit.sh` (smaller copies of huge wallpapers), `thumbs.py` (wallpaper thumbnails) | `services/RegionTools`, `services/ImageViewer`, `services/IiConfig`, `common/WallpaperThumbs` |
| `keyboard/` | `set_layout.sh`: this machine's keyboard layout (Hyprland and greeter) | Settings → Keybinds |
| `keyring/` | unlock the keyring and read secrets | lock screen, calendar holidays |
| `lighting/` | `lighting.py`: RGB (OpenLinkHub for Corsair, OpenRGB for board and RAM), AIO screen, on/off | `services/Lighting`, Settings → Lighting |
| `media/` | `recognize-music.sh` (what song is playing), `cava.conf` (player spectrum, raw 0–100 output) | sidebar, `services/Cava` |
| `monitor/` | `sample.py`: one JSON sample per second (CPU, RAM, GPU, disks, network, processes) while the page is open | Settings → System monitor |
| `network/` | `nm.py`: NetworkManager connections and Tailscale | Settings → Network |
| `search/` | `fuzzel-emoji.sh` (emoji list, also used by the `:` search) | `services/Search`, emoji shortcut |
| `session/` | `start_geoclue_agent.sh` (location for weather/night light), `claim-session.sh` (closes other desktops' polkit and notification servers) | `hypr/config/autostart.lua`, `services/SessionClaim` |
| `system/` | `launch-shell.sh`, `shell-update.sh`, `config-backup.sh` (config.json backups); data for Settings: `about.py`, `cleanup.py`, `disk_health.py`, `drive_specs.py` (rated speed of each drive), `startup.py` | `autostart.lua`, `services/IiConfig`, `services/ShellRepo`, Settings |
| `user/` | `picture.sh`: your picture cropped to 512 × 512 (GIFs stay animated) and `~/.face` | Settings → Lock & login |
| `videos/` | `record.sh` (record the screen or a region) | `services/RegionTools`, Ctrl+Alt+R |

What runs often or all the time is in Rust, in `../tools/shellctl` (one binary that talks to the
Hyprland socket directly):

| Command | What it does | Called by |
|---|---|---|
| `shellctl ws` | per-monitor workspaces: previous/next slot (wraps), key N, move window; `--dry-run` shows without doing | Super+wheel, Super+1…5, wheel on the bar |
| `shellctl display watch` | daemon: when Settings → Display is saved, applies only what changed (monitors, order, workspaces) | `hypr/config/autostart.lua` |
| `shellctl display apply-monitors` / `apply-workspaces [--reset-focus]` | write `~/.config/hypr/monitors.lua` / `workspaces.lua` and apply them; `--dry-run` shows without doing | `display watch` (or by hand) |
| `shellctl display primary` | XWayland primary = first of `display.order` (Steam and X11 games open there) | `hypr/hyprland.lua` |
| `shellctl display sync-greeter` | `display.order` → `/etc/greetd/greeter-output` (if the file is yours) | `apply-monitors` |
| `shellctl idle` | daemon: pauses hypridle while a window is fullscreen or "Keep awake" is on, restarts it when `hypridle.conf` changes | `hypr/config/autostart.lua` |
| `shellctl camera watch` / `set` / `steady-fps` / `hdr` | USB cameras: who is using them, turn them off without a password, steady fps in low light, Kiyo Pro HDR | `services/Webcam`, Settings → Camera |
| `shellctl mic-button` | daemon: the mute button of a USB mic (BTN_0, Seiren X) toggles that mic in PipeWire | `hypr/config/autostart.lua` |
| `shellctl bt-player` | Bluetooth headphone buttons (play/pause, next, previous) reach the active player: registers an MPRIS player with BlueZ | `services/Media` |
| `shellctl usb-watch` | USB device plugged/unplugged notice: reads udev directly (no `udevadm monitor`), skips hubs and quick repeats | `services/UsbDevices` |
| `shellctl colors` | wallpaper and color change in one process (rare cases still go through `colors/switchwall.sh`) | `colors/switchwall.sh`, Settings → Themes/Background |
| `shellctl cache-clean` / `tray rescan` | clean old thumbnails and crash reports / bring back lost tray icons | `modules/Shortcuts` (daily / at startup) |
| `shellctl share-picker` | screen share picker: xdph runs it, it opens `modules/sharePicker` and returns `[SELECTION]…`; without the shell it opens `hyprland-share-picker` | xdg-desktop-portal-hyprland |

Before a commit: `./setup check` (or `./setup check --hook` once, to run it on every commit).
