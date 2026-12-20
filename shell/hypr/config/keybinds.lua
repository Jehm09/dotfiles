
local qsScripts = SHELL_DIR .. "/scripts"
local scripts = SHELL_DIR .. "/scripts"
local qsIpcCall = shellIpc
local qsIsAlive = qsIpcCall .. " shell alive"

-- Hyprland release bind, not quickshell's searchToggleRelease: Hyprland skips the
-- release when another key was pressed while Super was held (SUPER+1, etc.).
-- searchToggleRelease fires on every release and needs searchToggleReleaseInterrupt
-- binds that end-4 dropped in the Lua migration — the search kept opening.
-- IPC instead of hl.dsp.global: a release bind never reaches GlobalShortcut.onPressed.
-- Mouse buttons and the wheel don't count as "another key" for Hyprland, so any
-- Super+mouse bind flags superUsed (non_consuming: the real bind still runs).
-- Mantener Super 300 ms muestra los números de los workspaces (modules/Shortcuts.qml, mismo tiempo): ese soltar
-- tampoco abre el launcher. Se decide acá y no en el shell: el aviso de soltar y el IPC no llegan en orden fijo.
local searchToggle = qsIpcCall .. " search toggle || pkill fuzzel || fuzzel"
local superUsed = false
local peekTimer = nil
local function searchOnRelease()
    if peekTimer then peekTimer:set_enabled(false) end
    if not superUsed then hl.dispatch(hl.dsp.exec_cmd(searchToggle)) end
    superUsed = false
end
local function superPressed()
    superUsed = false
    if peekTimer then peekTimer:set_enabled(false) end
    peekTimer = hl.timer(function() superUsed = true end, { timeout = 300, type = "oneshot" })
end
for _, superKey in ipairs({ "SUPER_L", "SUPER_R" }) do
    hl.bind("SUPER + " .. superKey, superPressed, { non_consuming = true })
    hl.bind("SUPER + " .. superKey, searchOnRelease, { release = true, description = "Shell: Toggle search" })
end
for _, mods in ipairs({ "SUPER", "SUPER + SHIFT", "CTRL + SUPER", "SUPER + ALT", "SUPER + SHIFT + ALT" }) do
    for _, button in ipairs({ "mouse_up", "mouse_down", "mouse:272", "mouse:273", "mouse:274", "mouse:275", "mouse:276" }) do
        hl.bind(mods .. " + " .. button, function() superUsed = true end, { non_consuming = true })
    end
end

hl.bind("SUPER_L", hl.dsp.global("quickshell:workspaceNumber"), { ignore_mods = true, transparent = true })
hl.bind("SUPER_R", hl.dsp.global("quickshell:workspaceNumber"), { ignore_mods = true, transparent = true })
hl.bind("SUPER_L", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, release = true })
hl.bind("SUPER_R", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, release = true })
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Shell: Toggle overview" })
hl.bind("SUPER + V", hl.dsp.global("quickshell:overviewClipboardToggle"))
hl.bind("SUPER + Period", hl.dsp.global("quickshell:overviewEmojiToggle"))
hl.bind("SUPER + N", hl.dsp.global("quickshell:sidebarRightToggle"), { description = "Shell: Toggle right sidebar" })
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Shell: Toggle cheatsheet" })
hl.bind("SUPER + K", hl.dsp.global("quickshell:oskToggle"), { description = "Shell: Toggle on-screen keyboard" })
hl.bind("SUPER + M", hl.dsp.global("quickshell:mediaControlsToggle"), { description = "Shell: Toggle media controls" })
hl.bind("SUPER + G", hl.dsp.global("quickshell:overlayToggle"), { description = "Shell: Toggle widget overlay" })
hl.bind("CTRL + ALT + Delete", hl.dsp.global("quickshell:sessionToggle"), { description = "Shell: Toggle session menu" })
hl.bind("SUPER + J", hl.dsp.global("quickshell:barToggle"), { description = "Shell: Toggle bar" })
hl.bind("CTRL + ALT + Delete", hl.dsp.exec_cmd(qsIsAlive .. " || pkill wlogout || wlogout -p layer-shell"))

hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(qsIpcCall .. " brightness increment || brightnessctl s 5%+"),
    { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(qsIpcCall .. " brightness decrement || brightnessctl s 5%-"),
    { locked = true, repeating = true })
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%+ -l 1.5"),
    { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-"),
    { locked = true, repeating = true })

hl.bind("CTRL + SUPER + T", hl.dsp.global("quickshell:wallpaperSelectorToggle"),
    { description = "Shell: Change wallpaper" })
hl.bind("CTRL + SUPER + ALT + T", hl.dsp.global("quickshell:wallpaperSelectorRandom"),
    { description = "Shell: Random wallpaper" })
hl.bind("CTRL + SUPER + SHIFT + D", hl.dsp.global("quickshell:toggleLightDark"),
    { description = "Shell: Toggle light/dark mode" })
hl.bind("CTRL + SUPER + T", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/colors/switchwall.sh"))
hl.bind("CTRL + SUPER + R", hl.dsp.exec_cmd("killall ydotool qs quickshell; qs -p " .. SHELL_DIR .. " &"),
    { description = "Shell: Restart widgets" })

--##! Utilities
--# Screenshot, Record, OCR, Color picker, Clipboard history
hl.bind("SUPER + V", hl.dsp.exec_cmd(
        qsIsAlive .. " || pkill fuzzel || cliphist list | fuzzel --match-mode fzf --dmenu | cliphist decode | wl-copy"),
    { description = "Utilities: Clipboard history >> clipboard" })
hl.bind("SUPER + Period", hl.dsp.exec_cmd(
        qsIsAlive .. " || pkill fuzzel || " .. scripts .. "/search/fuzzel-emoji.sh copy"),
    { description = "Utilities: Emoji >> clipboard" })
hl.bind("SUPER + SHIFT + S", hl.dsp.global("quickshell:regionScreenshot"), { description = "Utilities: Screen snip" })
hl.bind("SUPER + SHIFT + S",
    hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || hyprshot --freeze --clipboard-only --mode region --silent"))
hl.bind("SUPER + SHIFT + A", hl.dsp.global("quickshell:regionSearch"), { description = "Utilities: Google Lens" })
hl.bind("SUPER + SHIFT + A", hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || " .. scripts .. "/images/snip_to_search.sh"))
--# OCR
hl.bind("SUPER + SHIFT + X", hl.dsp.global("quickshell:regionOcr"),
    { description = "Utilities: Character recognition >> clipboard" })
hl.bind("SUPER + SHIFT + T", hl.dsp.global("quickshell:regionOcr"),
    { description = "Utilities: Character recognition >> clipboard" })
local ocrFallbackCmd = qsIsAlive ..
    " || pidof slurp || grim -g \"$(slurp $SLURP_ARGS)\" \"/tmp/ocr_image.png\" && tesseract \"/tmp/ocr_image.png\" stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | tr '\\\\n' '+' | sed 's/\\\\+$/\\\\n/') | wl-copy && rm \"/tmp/ocr_image.png\""
hl.bind("SUPER + SHIFT + X", hl.dsp.exec_cmd(ocrFallbackCmd))
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd(ocrFallbackCmd))
--# Color picker
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"),
    { description = "Utilities: Pick color #RRGGBB >> clipboard" })
--# Recording stuff
hl.bind("SUPER + SHIFT + R", hl.dsp.global("quickshell:regionRecord"),
    { locked = true, description = "Utilities: Record region (audio: Recorder setting)" })
hl.bind("SUPER + SHIFT + R", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/videos/record.sh"), { locked = true })
hl.bind("SUPER + ALT + R", hl.dsp.global("quickshell:regionRecord"), { locked = true })
hl.bind("SUPER + ALT + R", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/videos/record.sh"), { locked = true })
hl.bind("CTRL + ALT + R", hl.dsp.exec_cmd(qsScripts .. "/videos/record.sh --fullscreen"), { locked = true })
hl.bind("SUPER + SHIFT + ALT + R", hl.dsp.exec_cmd(qsScripts .. "/videos/record.sh --fullscreen --sound"),
    { locked = true, description = "Utilities: Record screen (audio: Recorder setting)" })
--# Fullscreen screenshot
local grimhyprctl = "grim -o \"$(hyprctl activeworkspace -j | jq -r '.monitor')\""
hl.bind("Print", hl.dsp.exec_cmd(grimhyprctl .. " - | wl-copy"),
    { locked = true, description = "Utilities: Screenshot >> clipboard" })
hl.bind("CTRL + Print", hl.dsp.exec_cmd(
    "mkdir -p $(xdg-user-dir PICTURES)/Screenshots && " ..
    grimhyprctl .. " $(xdg-user-dir PICTURES)/Screenshots/Screenshot_\"$(date '+%Y-%m-%d_%H.%M.%S')\".png"
), { locked = true, non_consuming = true, description = "Utilities: Screenshot >> clipboard & file" })
hl.bind("CTRL + Print", hl.dsp.exec_cmd(grimhyprctl .. " - | wl-copy"), { locked = true, non_consuming = true })

--##! Screen
--# Zoom
local function zoomfunction(value)
    local zoomvalue = hl.get_config("cursor:zoom_factor")
    if (zoomvalue + value) > 3.0 then
        hl.config({ cursor = { zoom_factor = 3.0 } })
    elseif (zoomvalue + value) < 1.0 then
        hl.config({ cursor = { zoom_factor = 1.0 } })
    else
        hl.config({ cursor = { zoom_factor = zoomvalue + value } })
    end
end
hl.bind("SUPER + Minus", function() zoomfunction(-0.3) end, { repeating = true, description = "Screen: Zoom out" })
hl.bind("SUPER + Equal", function() zoomfunction(0.3) end, { repeating = true, description = "Screen: Zoom in" })

--# Zoom with keypad
hl.bind("SUPER + code:82", function() zoomfunction(-0.3) end, { repeating = true })
hl.bind("SUPER + code:86", function() zoomfunction(0.3) end, { repeating = true })

--##! Media
-- Via the shell, not bare `playerctl`: without --player it picks the first bus
-- alphabetically, so "brave" always won even when Chrome or Glassy was playing.
-- The shell already knows the active player. playerctl stays as fallback.
local mediaPlayPause = qsIpcCall .. " mpris playPause || playerctl play-pause"
local mediaPrevious = qsIpcCall .. " mpris previous || playerctl previous"
local mediaNextCommand = qsIpcCall .. " mpris next || playerctl next"
hl.bind("SUPER + SHIFT + N", hl.dsp.exec_cmd(mediaNextCommand), { locked = true, description = "Media: Next track" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(mediaNextCommand), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(mediaPrevious), { locked = true })
hl.bind("SUPER + SHIFT + ALT + mouse:275", hl.dsp.exec_cmd(mediaPrevious))
hl.bind("SUPER + SHIFT + ALT + mouse:276", hl.dsp.exec_cmd(mediaNextCommand))
hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd(mediaPrevious),
    { locked = true, description = "Media: Previous track" })
hl.bind("SUPER + SHIFT + P", hl.dsp.exec_cmd(mediaPlayPause),
    { locked = true, description = "Media: Play/pause media" })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(mediaPlayPause), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(mediaPlayPause), { locked = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"), { locked = true })
hl.bind("SUPER + SHIFT + M", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"),
    { locked = true, description = "Media: Toggle mute" })
hl.bind("ALT + XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"), { locked = true })
hl.bind("SUPER + ALT + M", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"),
    { locked = true, description = "Media: Toggle mic" })

--#!
--##! Window
--# Focusing
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Window: Move" })
hl.bind("SUPER + mouse:274", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Window: Resize" })
--#/# bind = SUPER + ←/↑/→/↓,, -- Focus in direction
for i = 1, 4 do
    local arrowkey = { "Left", "Right", "Up", "Down" }
    local focusdir = { "l", "r", "u", "d" }
    hl.bind("SUPER + " .. arrowkey[i], hl.dsp.focus({ direction = focusdir[i] }),
        { description = "Window: Focus " .. arrowkey[i] })
end
for i = 1, 2 do
    local arrowkey = { "BracketLeft", "BracketRight" }
    local focusdir = { "l", "r" }
    hl.bind("SUPER + " .. arrowkey[i], hl.dsp.focus({ direction = focusdir[i] }))
end
--#/# bind = SUPER + SHIFT, ←/↑/→/↓,, -- Move in direction
for i = 1, 4 do
    local arrowkey = { "Left", "Right", "Up", "Down" }
    local focusdir = { "l", "r", "u", "d" }
    hl.bind("SUPER + SHIFT + " .. arrowkey[i], hl.dsp.window.move({ direction = focusdir[i] }),
        { description = "Window: Move " .. arrowkey[i] })
end

hl.bind("ALT + F4",
    function()
        hl.exec_cmd(
            "notify-send \"Wrong close keybind\" \"Super+Q to close. Use Alt+F4 for Windows VMs\" -a Hyprland")
    end,
    { non_consuming = true })
hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Window: Close" })
hl.bind("CTRL + SUPER + SHIFT + Q", hl.dsp.exec_cmd(
        "hyprctl kill && notify-send \"Modo matar ventana\" " ..
        "\"Haz clic en la ventana que quieres forzar a cerrar. Clic derecho o Esc para cancelar.\" " ..
        "-a Hyprland -i process-stop -u critical"),
    { description = "Window: Forcefully zap a window" })

--# Window split ratio
--#/# binde = SUPER, ;/',, -- Adjust split ratio
hl.bind("SUPER + Semicolon", hl.dsp.layout("splitratio -0.1"), { repeating = true })
hl.bind("SUPER + Apostrophe", hl.dsp.layout("splitratio +0.1"), { repeating = true })
--# Positioning mode
hl.bind("SUPER + ALT + Space", hl.dsp.window.float({ action = "toggle" }), { description = "Window: Float/Tile" })
hl.bind("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }),
    { description = "Window: Maximize" })
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }),
    { description = "Window: Fullscreen" })
hl.bind("SUPER + ALT + F", hl.dsp.window.fullscreen_state({ internal = 0, client = 3, action = "toggle" }),
    { description = "Window: Fullscreen spoof" })
hl.bind("SUPER + P", hl.dsp.window.pin(), { description = "Window: Pin" })
hl.bind("SUPER + H", hl.dsp.global("quickshell:minimizeFocused"), { description = "Window: Minimize to bar" })

--# Send window to slot N del MONITOR ENFOCADO (en su grupo activo)
--  SUPER+ALT+N y SUPER+SHIFT+N: silent (tú te quedas en el ws actual)
local wsMove = SHELLCTL .. " ws"
local wsGroupSize = 5
-- Fila numérica. UNA sola forma por tecla.
--
-- Antes había también un bucle con "code:10".."code:14", que es LA MISMA TECLA
-- FÍSICA que "1".."5": Hyprland registraba dos binds sobre la misma pulsación,
-- disparaba el cambio de workspace dos veces y se llevaba dos ventanas — la enfocada y la que
-- quedaba enfocada tras la primera. De ahí el "me las mueve de 2 en 2".
for i = 1, wsGroupSize do
    hl.bind("SUPER + SHIFT + " .. (i % 10),
        hl.dsp.exec_cmd(wsMove .. " --action move --slot " .. i),
        { description = "Window: Send to slot " .. i .. " (silent)" }) -- # [hidden]
end

-- Numpad: teclas físicas distintas, así que aquí no hay conflicto.
for i = 1, wsGroupSize do
    local numpadkey = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }
    hl.bind("SUPER + SHIFT + code:" .. numpadkey[i],
        hl.dsp.exec_cmd(wsMove .. " --action move --slot " .. i))
end

--# Mover ventana al slot anterior/siguiente del grupo del monitor (wrap)
--  scroll arriba = slot anterior, scroll abajo = slot siguiente
hl.bind("SUPER + SHIFT + mouse_up",   hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir -1"))
hl.bind("SUPER + SHIFT + mouse_down", hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir +1"))

-- Mover-la-ventana-y-seguirla con la rueda ya existe como CTRL+SUPER+rueda,
-- definido más abajo junto a los binds de foco. No se duplica aquí añadiendo
-- SHIFT: dos combinaciones para lo mismo solo gastan teclas y ensucian la
-- cheatsheet.

hl.bind("SUPER + SHIFT + Page_Up",
    hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir -1"),
    {description = "Window: Send to workspace left"})
hl.bind("SUPER + SHIFT + Page_Down",
    hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir +1"),
    {description = "Window: Send to workspace right"})

hl.bind("SUPER + ALT + Page_Up",      hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir -1")) -- # [hidden]
hl.bind("SUPER + ALT + Page_Down",    hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir +1")) -- # [hidden]

--# CTRL+SUPER+SHIFT+←/→: mover ventana al slot anterior/siguiente Y desplazarse
hl.bind("CTRL + SUPER + SHIFT + Right",
    hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir +1"),
    { description = "Window: Move with follow right" })
hl.bind("CTRL + SUPER + SHIFT + Left",
    hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir -1"),
    { description = "Window: Move with follow left" })

--# Mover ventana al grupo siguiente/anterior del monitor enfocado
hl.bind("SUPER + SHIFT + ALT + Page_Up",
    hl.dsp.exec_cmd(wsMove .. " --action move --group-dir -1"),
    { description = "Window: Send to previous group" })
hl.bind("SUPER + SHIFT + ALT + Page_Down",
    hl.dsp.exec_cmd(wsMove .. " --action move --group-dir +1"),
    { description = "Window: Send to next group" })

hl.bind("SUPER + ALT + S",
    hl.dsp.window.move({ workspace = "special:special", follow = false }), { description = "Window: Send to scratchpad" })
hl.bind("CTRL + SUPER + S", hl.dsp.workspace.toggle_special("special"))

--##! Workspace
--# Foco al slot N del MONITOR ENFOCADO (en su grupo activo)
--  SUPER+1..5 -> slot 1..5 del monitor donde estás parado (no salta de monitor)
for i = 1, wsGroupSize do
    hl.bind("SUPER + " .. (i % 10),
        hl.dsp.exec_cmd(wsMove .. " --action focus --slot " .. i),
        { description = "Workspace: Focus slot " .. i })
end
for i = 1, wsGroupSize do
    local numberkey = { 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 }
    hl.bind("SUPER + code:" .. numberkey[i],
        hl.dsp.exec_cmd(wsMove .. " --action focus --slot " .. i))
end
for i = 1, wsGroupSize do
    local numpadkey = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }
    hl.bind("SUPER + code:" .. numpadkey[i],
        hl.dsp.exec_cmd(wsMove .. " --action focus --slot " .. i))
end

--# CTRL+SUPER+←/→: slot anterior/siguiente del monitor enfocado (wrap dentro del grupo)
hl.bind("CTRL + SUPER + Left",
    hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir -1"),
    {description = "Workspace: Focus left"})
hl.bind("CTRL + SUPER + Right",
    hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir +1"),
    {description = "Workspace: Focus right"})
--# CTRL+SUPER+ALT+←/→: foco al workspace "ocupado" más cercano (dispatcher nativo)
-- for i = 1, 2 do
--     local keys = { "Left", "Right" }
--     local prefix = { "m-", "m+" }
--     hl.bind("CTRL + SUPER + ALT + " .. keys[i], hl.dsp.focus({ workspace = prefix[i] .. "1" }))
-- end
--# SUPER+Page_↑/↓ y CTRL+SUPER+Page_↑/↓: slot prev/next (wrap)
hl.bind("SUPER + Page_Up",          hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir -1"))
hl.bind("SUPER + Page_Down",        hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir +1"))
hl.bind("CTRL + SUPER + Page_Up",   hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir -1"))
hl.bind("CTRL + SUPER + Page_Down", hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir +1"))

--# SUPER+scroll: foco slot prev/next (scroll arriba = anterior, abajo = siguiente)
hl.bind("SUPER + mouse_up",        hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir -1"))
hl.bind("SUPER + mouse_down",      hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir +1"))
--# CTRL+SUPER+scroll: mover ventana Y desplazarse al slot prev/next
hl.bind("CTRL + SUPER + mouse_up",
    hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir -1"),
    { description = "Window: Move with follow (scroll up)" })
hl.bind("CTRL + SUPER + mouse_down",
    hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir +1"),
    { description = "Window: Move with follow (scroll down)" })

--## Special
hl.bind("SUPER + S", hl.dsp.workspace.toggle_special("special"), { description = "Workspace: Toggle scratchpad" })
hl.bind("SUPER + mouse:275", hl.dsp.workspace.toggle_special("special"))
--# CTRL+SUPER+Brackets: slot anterior/siguiente con wrap (igual que CTRL+SUPER+←/→)
hl.bind("CTRL + SUPER + BracketLeft",
    hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir -1"))
hl.bind("CTRL + SUPER + BracketRight",
    hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir +1"))
--# CTRL+SUPER+↑/↓: cambia de grupo en el monitor enfocado (respeta CYCLE_ONLY)
--  Up = siguiente grupo (+1), Down = grupo anterior (-1)
hl.bind("CTRL + SUPER + Up",
    hl.dsp.exec_cmd(wsMove .. " --action focus --group-dir +1"),
    { description = "Workspace: Next group" })
hl.bind("CTRL + SUPER + Down",
    hl.dsp.exec_cmd(wsMove .. " --action focus --group-dir -1"),
    { description = "Workspace: Previous group" })
--# CTRL+SUPER+SHIFT+↑/↓: mover ventana al grupo ±1 Y desplazarse
hl.bind("CTRL + SUPER + SHIFT + Up",
    hl.dsp.exec_cmd(wsMove .. " --action movefollow --group-dir +1"),
    { description = "Window: Move with follow to next group" })
hl.bind("CTRL + SUPER + SHIFT + Down",
    hl.dsp.exec_cmd(wsMove .. " --action movefollow --group-dir -1"),
    { description = "Window: Move with follow to previous group" })

--##! Virtual machines
hl.define_submap("virtual-machine", function()
    hl.bind("SUPER + ALT + F1", function()
        local currentsubmap = hl.get_current_submap()
        if currentsubmap == "virtual-machine" then
            hl.dispatch(hl.dsp.exec_cmd(
                "notify-send 'Exited Virtual Machine submap' 'Keybinds re-enabled' -a 'Hyprland'"))
            hl.dispatch(hl.dsp.submap("reset"))
        elseif currentsubmap == "" then
            hl.dispatch(hl.dsp.exec_cmd(
                "notify-send 'Entered Virtual Machine submap' 'Keybinds disabled. hit SUPER+ALT+F1 to escape' -a 'Hyprland'"))
            hl.dispatch(hl.dsp.submap("virtual-machine"))
        end
    end, { submap_universal = true })
end)


--#!
--# Testing
hl.bind("SUPER + ALT + F11",
    hl.dsp.exec_cmd(
        "bash -c 'RANDOM_IMAGE=$(find ~/Pictures -type f | shuf -n 1); ACTION=$(notify-send \"Test notification with body image\" \"This notification should contain your user account <b>image</b> and <a href=\\\"https://discord.com/app\\\">Discord</a> <b>icon</b>. Oh and here is a random image in your Pictures folder: <img src=\\\"$RANDOM_IMAGE\\\" alt=\\\"Testing image\\\"/>\" -a \"Hyprland\" -p -h \"string:image-path:/var/lib/AccountsService/icons/$USER\" -t 6000 -i \"discord\" -A \"openImage=Profile image\" -A \"action2=Open the random image\" -A \"action3=Useless button\"); [[ $ACTION == *openImage ]] && xdg-open \"/var/lib/AccountsService/icons/$USER\"; [[ $ACTION == *action2 ]] && xdg-open \"$RANDOM_IMAGE\"'")
) -- # [hidden]
hl.bind("SUPER + ALT + F12",
    hl.dsp.exec_cmd(
        "bash -c 'RANDOM_IMAGE=$(find ~/Pictures -type f | shuf -n 1); ACTION=$(notify-send \"Test notification\" \"This notification should contain a random image in your <b>Pictures</b> folder and <a href=\\\"https://discord.com/app\\\">Discord</a> <b>icon</b>.\n<i>Flick right to dismiss!</i>\" -a \"Discord (fake)\" -p -h \"string:image-path:$RANDOM_IMAGE\" -t 6000 -i \"discord\" -A \"openImage=Profile image\" -A \"action2=Useless button\"); [[ $ACTION == *openImage ]] && xdg-open \"/var/lib/AccountsService/icons/$USER\"'")
)                                                                                                        -- # [hidden]
hl.bind("SUPER + ALT + Equal",
    hl.dsp.exec_cmd("notify-send 'Urgent notification' 'Ah hell no' -u critical -a 'Hyprland keybind'")) -- # [hidden]

--##! Session
-- Bloquea directo en el shell (loginctl pasa por hypridle, que está pausado en pantalla completa o con Keep awake;
-- sin shell, hyprlock) y apaga las pantallas sin suspender
hl.bind("SUPER + L", hl.dsp.exec_cmd("hyprctl dispatch 'hl.dsp.global(\"quickshell:lock\")'; pidof qs quickshell >/dev/null || hyprlock & sleep 0.5; hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'"),
    { description = "Session: Lock" })
hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("bash -c 'sleep 1; systemctl suspend || loginctl suspend'"), -- sleep 1: sin él el key-release aborta el S3
    { locked = true, description = "Session: Sleep" }) -- Sleep
-- hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("systemctl suspend || loginctl suspend"), {locked = true} ) -- # [hidden] Suspend when laptop lid is closed, uncomment if for whatever reason it's not the default behavior

hl.bind("CTRL + SHIFT + ALT + SUPER + Delete", hl.dsp.exec_cmd("systemctl poweroff || loginctl poweroff"),
    { description = "Session: Shut down" }) -- # [hidden] Power off


--##! Apps
hl.bind("SUPER + Return", hl.dsp.exec_cmd(terminal), { description = "App: Terminal" })
hl.bind("SUPER + T", hl.dsp.exec_cmd(terminal))
hl.bind("CTRL + ALT + T", hl.dsp.exec_cmd(terminal))
hl.bind("SUPER + E", hl.dsp.exec_cmd(fileManager), { description = "App: File manager" })
hl.bind("SUPER + W", hl.dsp.exec_cmd(browser), { description = "App: Browser" })
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd(browserIncognito), { description = "App: Browser (incognito)" })
hl.bind("SUPER + C", hl.dsp.exec_cmd(codeEditor), { description = "App: Code editor" })
hl.bind("CTRL + SUPER + SHIFT + ALT + W", hl.dsp.exec_cmd(officeSoftware), { description = "App: Office software" })
hl.bind("SUPER + X", hl.dsp.exec_cmd(textEditor), { description = "App: Text editor" })
hl.bind("CTRL + SUPER + V", hl.dsp.exec_cmd(volumeMixer), { description = "App: Volume mixer" })
hl.bind("SUPER + I", hl.dsp.exec_cmd(settingsApp), { description = "App: Settings app" })
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd(taskManager), { description = "App: Task manager" })

--# Cursed stuff
--## Make window not amogus large
hl.bind("CTRL + SUPER + Backslash", hl.dsp.window.resize({ x = 640, y = 480, "exact" }))

hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open " .. HYPR_DIR .. "/config/keybinds.lua"), {description = "Edit keybinds"} )
hl.bind("SUPER + SHIFT + G", hl.dsp.exec_cmd(SHELL_DIR .. "/scripts/gaming/mangohud-toggle.sh"), { description = "MangoHud: mostrar/ocultar overlay" })
