# scripts

Todo lo que el shell y Hyprland ejecutan por fuera de QML, agrupado por tema (no por lenguaje).
Solo está lo que algo usa; si un script deja de llamarse desde ningún lado, se borra.

| Carpeta | Qué hace | Lo llama |
|---|---|---|
| `apps/` | `launch_first_available.sh` (la primera app instalada de una lista), `launch_browser.sh`, `open-in-editor.sh` | `hypr/config/variables.lua`, Settings → Themes |
| `calendar/` | `calendar_sync.py` (eventos de Evolution → JSON), `notify.sh` (aviso con "abrir"/"unirse") | `services/CalendarEvents` |
| `colors/` | `switchwall.sh` (cambiar fondo y regenerar colores), matugen/temas fijos (`themes/`), y cómo se aplican a terminal, VS Code, KDE/Qt | Settings → Themes/Background, `services/Wallpapers` |
| `cursor/` | `cursors.py`: temas de cursor instalados con vistas previas, y aplicar uno (Hyprland, gsettings, `hypr-cursor.lua`) | Settings → Appearance |
| `gaming/` | `mangohud-toggle.sh` | Super+Shift+G |
| `greeter/` | instalar y sincronizar el greeter de greetd | `setup` (`cmd/lib/greeter.sh`) |
| `hyprland/` | `hyprconfigurator.py`: cambia valores en `hypr/config/overrides.lua` (modo juego) | `services/Toggles` |
| `idle/` | `resume-repaint.sh` (repinta al volver de suspensión) | `hypr/hypridle.conf` |
| `images/` | `ocr-region.sh`, `lens-search.sh`, `snip_to_search.sh` (recorte → OCR / Google Lens); `viewer-refit.sh` (visor: ventana al tamaño de la imagen girada); `wallpaper-fit.sh` (copia ajustada de fondos enormes, en ~/.cache/shell/wallpapers) | `services/RegionTools`, Super+Shift+A, `services/ImageViewer`, `services/IiConfig` |
| `keyring/` | desbloquear y leer secretos del keyring | bloqueo, festivos del calendario |
| `lighting/` | `lighting.py`: luces RGB (OpenLinkHub para Corsair, OpenRGB para placa y RAM), pantalla del AIO, encender/apagar | `services/Lighting`, Settings → Lighting |
| `media/` | `recognize-music.sh` (qué canción suena); `cava.conf` (espectro del reproductor, salida raw 0–100) | sidebar → Recognize; `services/Cava.qml` |
| `search/` | `fuzzel-emoji.sh` (lista de emojis; también la usa la búsqueda `:`) | `services/Search`, atajo de emoji |
| `session/` | `start_geoclue_agent.sh` (ubicación para clima/luz nocturna) | `hypr/config/autostart.lua` |
| `user/` | `picture.sh`: tu foto recortada a 512 × 512 (GIF sigue animado) y `~/.face` | Settings → Lock & login |
| `videos/` | `record.sh` (grabar pantalla o región) | `services/RegionTools`, Ctrl+Alt+R |

Lo que corre muchas veces o todo el tiempo va en Rust, en `../tools/shellctl` (un solo binario que habla
directo con el socket de Hyprland):

| Comando | Qué hace | Lo llama |
|---|---|---|
| `shellctl ws` | workspaces por monitor: slot anterior/siguiente (circular), tecla N, mover ventana; `--dry-run` muestra sin hacer | Super+rueda, Super+1…5, rueda en la barra |
| `shellctl display watch` | demonio: al guardarse Settings → Display aplica solo lo que cambió (monitores, orden, workspaces) | `hypr/config/autostart.lua` |
| `shellctl display apply-monitors` / `apply-workspaces [--reset-focus]` | escriben `~/.config/hypr/monitors.lua` / `workspaces.lua` y lo aplican ya; `--dry-run` muestra sin hacer | `display watch` (o a mano) |
| `shellctl display primary` | primario de XWayland = primero de `display.order` (Steam y juegos X11 abren ahí) | `hypr/hyprland.lua` (al arrancar y al conectar monitores) |
| `shellctl display sync-greeter` | `display.order` → `/etc/greetd/greeter-output` (si el archivo es tuyo) | `apply-monitors` |
| `shellctl idle` | demonio: pausa hypridle con una ventana en pantalla completa o "Keep awake", y lo reinicia si cambia `hypridle.conf` | `hypr/config/autostart.lua` |
| `shellctl camera watch` / `set ID on\|off` / `steady-fps ID on\|off` / `hdr ID on\|off` | cámaras USB: quién las usa (JSON por cambio), apagarlas sin contraseña (`authorized` + rebind de uvcvideo; regla `packages/udev/70-camera-toggle.rules`), fps fijos con poca luz y HDR de la Kiyo Pro | `services/Webcam`, Settings → Camera |
| `shellctl mic-button` | demonio: el botón de mute de un micrófono USB (BTN_0, Seiren X) alterna el mute de ese micrófono en PipeWire; `--list` muestra los encontrados | `hypr/config/autostart.lua` |
| `shellctl share-picker` | selector para compartir pantalla: xdph lo lanza sin argumentos (`~/.config/hypr/xdph.conf`, generado por setup); pasa las listas de xdph a JSON, abre `modules/sharePicker` por IPC y devuelve `[SELECTION]…`; sin shell abre `hyprland-share-picker` | xdg-desktop-portal-hyprland |

`videos/`, `images/`, `colors/` y `settings/` conservan sus rutas porque los atajos de end-4 las
llaman por `$qsConfig` mientras corre `./dev`.
