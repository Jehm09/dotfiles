# shell

Shell de escritorio propio para Hyprland, hecho con [Quickshell](https://quickshell.org) (paquete
oficial `quickshell` de Arch). Reemplaza al de end-4 de a poco; mientras tanto se prueba aparte y
el shell actual sigue intacto.

## Probarlo

```fish
./dev            # reemplaza al shell actual mientras corre; Ctrl+C lo devuelve
./dev alongside  # junto al actual (dos barras, sin notificaciones)
./dev check      # arranca unos segundos, abre cada panel y muestra solo errores
./session        # desde una TTY: sesión de Hyprland completa con hypr/ de acá y este shell
./session --nested  # lo mismo, en una ventana dentro de la sesión actual
```

Al guardar cualquier `.qml` se recarga solo. `./dev` usa el Hyprland de siempre (`~/.config/hypr`),
así que las reglas de capas y las animaciones nuevas solo se ven con `./session`.

La pantalla de bloqueo se puede ver sin bloquear: `qs -p . ipc call lock preview` (Esc la cierra), o
Settings → Lock screen → Preview.

## Estructura

- `shell.qml` — punto de entrada.
- `common/` — `Theme` (colores de matugen, formas, curvas), `Config` (`~/.config/settings/shell/config.json`),
  `AppIcons` (íconos de apps y notificaciones, nunca rotos) y `widgets/`.
- `services/` — datos del sistema y lógica: recursos, clima, grabación, updates, notificaciones,
  minimizadas, búsqueda (`Search`), música (`Media`), OSD, sesión, fondos, tareas y temporizadores,
  recortes de pantalla (`RegionTools`), animaciones de Hyprland (`HyprAnimations`).
- `modules/bar/` — la barra; cada zona y su orden se configuran en `bar.left/center/right` (o en Settings → Bar).
- `modules/background/` — fondo de pantalla (el de `switchwall.sh`) y reloj del escritorio (se arrastra).
- `modules/notifications/` — popups de notificación.
- `modules/sidebar/` — sidebar derecho (Super+N): botones rápidos, sliders, música, notificaciones,
  mezclador, calendario / tareas / temporizador y páginas de Wi-Fi y Bluetooth.
- `modules/launcher/` — búsqueda (soltar Super): apps, cálculo, comando, web; `;` portapapeles,
  `:` emoji; sin texto muestra los workspaces con vista previa (arrastrar ventanas entre ellos).
- `modules/lock/` — bloqueo (PAM + huella, desbloquea el keyring).
- `modules/settings/` — Settings (Super+I): inicio en grilla, riel, Ctrl+F; páginas en `pages/`.
- `modules/osd/`, `modules/session/`, `modules/media/` — volumen/brillo, menú de sesión
  (Ctrl+Alt+Supr), controles de música (Super+M).
- `modules/Shortcuts.qml` — atajos globales e IPC sueltos.
- `hypr/` — config de Hyprland en Lua. `hyprland.lua` solo carga, en orden, `config/variables.lua`
  (apps), `env.lua`, `autostart.lua`, `general.lua` (aspecto y entrada), `rules.lua`, `keybinds.lua` y
  `overrides.lua` (lo que cambia el shell, p. ej. modo juego). Lo generado no está acá: las animaciones
  de Settings van a `~/.local/state/shell/`, y los colores de matugen se leen de ahí
  (`hypr-colors.lua`) o, mientras matugen siga configurado por end-4, de `~/.config/hypr/hyprland/colors.lua`.
  Pantallas de cada equipo (`monitors.lua`, `workspaces.lua`) se leen de `~/.config/hypr`.
- `scripts/` — lo que se ejecuta por fuera de QML, por tema (`colors/`, `display/`, `idle/`…); índice en `scripts/README.md`.
- `tools/shellctl/` — binario en Rust para lo que corre muchas veces o todo el tiempo (hoy: `shellctl ws`,
  cambio de workspace). `./dev` y `./session` lo compilan con el `rust` de pacman si hace falta.

IPC desde la terminal: `qs -p . ipc show` lista todo (sidebar, search, settings, lock, mpris, …).

## Compatibilidad con lo que ya existe

Mismos atajos de Hyprland: el shell registra los mismos `GlobalShortcut` (`quickshell:…`) y usa
los mismos scripts. Mientras dure la transición comparte con end-4 `~/.config/settings/quickshell/config.json`
(fondo, monitores, tema: lo escriben los scripts), `states.json` y los colores de matugen. La config
propia del shell está en `~/.config/settings/shell/config.json` y su estado en `~/.local/state/shell/`.

Sin hacer todavía: teclado en pantalla (Super+K), overlay de widgets (Super+G), selector de región
propio con recuadros de ventanas (por ahora es `slurp`), y algunas páginas de Settings (editor de
monitores, calendario, rendimiento, update), que abren las de end-4 desde Settings → Old settings.

## Créditos

Basado en ideas y estructura de [illogical-impulse](https://github.com/end-4/dots-hyprland) de
end-4 (GPL-3.0), que fue la base de esta configuración hasta diciembre de 2026.
