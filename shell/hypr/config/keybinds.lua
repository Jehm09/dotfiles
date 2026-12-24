-- Atajos de teclado. Settings → Keybinds (Super+/) los lee de `hyprctl binds -j`: sale todo bind con
-- description = "Categoría: acción" (categorías: Apps, Window, Workspace, Shell, Media, Screen, Utilities,
-- Session). Los que hacen lo mismo llevan la misma descripción y se ven en una sola fila.
-- Sin descripción quedan solo los internos (no son atajos) y los de respaldo "sin shell" (`qsIsAlive || …`),
-- que van justo debajo del suyo con la misma tecla.

local qsScripts = SHELL_DIR .. "/scripts"
local scripts = SHELL_DIR .. "/scripts"
local qsIpcCall = shellIpc
local qsIsAlive = qsIpcCall .. " shell alive"
local wsMove = SHELLCTL .. " ws"
local wsGroupSize = 5
local numpadkey = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }   -- teclado numérico 1..0

--##! Internos: Super solo abre la búsqueda
-- Bind de soltar de Hyprland (no searchToggleRelease del shell): Hyprland no lo dispara si se apretó otra
-- tecla con Super (SUPER+1…). Por IPC y no hl.dsp.global: un bind de soltar no llega a GlobalShortcut.onPressed.
-- Los botones y la rueda del mouse no cuentan como "otra tecla" para Hyprland: cada Super+mouse marca superUsed
-- (non_consuming: el bind real igual corre). Mantener Super 300 ms muestra los números de los workspaces
-- (modules/Shortcuts.qml, mismo tiempo) y ese soltar tampoco abre la búsqueda. Se decide acá y no en el shell:
-- el aviso de soltar y el IPC no llegan en orden fijo.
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
    hl.bind("SUPER + " .. superKey, searchOnRelease, { release = true, description = "Shell: Search (tap Super)" })
end
-- No son atajos: solo avisan que Super se usó con el mouse
for _, mods in ipairs({ "SUPER", "SUPER + SHIFT", "CTRL + SUPER", "SUPER + ALT", "SUPER + SHIFT + ALT" }) do
    for _, button in ipairs({ "mouse_up", "mouse_down", "mouse:272", "mouse:273", "mouse:274", "mouse:275", "mouse:276" }) do
        hl.bind(mods .. " + " .. button, function() superUsed = true end, { non_consuming = true })
    end
end
-- Mantener Super: números en las burbujas de la barra (al soltar se esconden)
hl.bind("SUPER_L", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, description = "Shell: Show workspace numbers (hold Super)" })
hl.bind("SUPER_R", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, description = "Shell: Show workspace numbers (hold Super)" })
hl.bind("SUPER_L", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, release = true })
hl.bind("SUPER_R", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, release = true })


--##! Apps
hl.bind("SUPER + Return", hl.dsp.exec_cmd(terminal), { description = "Apps: Terminal" })
hl.bind("SUPER + T", hl.dsp.exec_cmd(terminal), { description = "Apps: Terminal" })
hl.bind("CTRL + ALT + T", hl.dsp.exec_cmd(terminal), { description = "Apps: Terminal" })
hl.bind("SUPER + E", hl.dsp.exec_cmd(fileManager), { description = "Apps: File manager" })
hl.bind("SUPER + W", hl.dsp.exec_cmd(browser), { description = "Apps: Browser" })
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd(browserIncognito), { description = "Apps: Browser (incognito)" })
hl.bind("SUPER + C", hl.dsp.exec_cmd(codeEditor), { description = "Apps: Code editor" })
hl.bind("SUPER + X", hl.dsp.exec_cmd(textEditor), { description = "Apps: Text editor" })
hl.bind("CTRL + SUPER + SHIFT + ALT + W", hl.dsp.exec_cmd(officeSoftware), { description = "Apps: Office software" })
hl.bind("CTRL + SUPER + V", hl.dsp.exec_cmd(volumeMixer), { description = "Apps: Volume mixer" })
hl.bind("SUPER + I", hl.dsp.exec_cmd(settingsApp), { description = "Apps: Settings" })
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd(taskManager), { description = "Apps: Task manager" })


--##! Window
--# Cerrar
hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Window: Close" })
hl.bind("CTRL + SUPER + SHIFT + Q", hl.dsp.exec_cmd(
        "hyprctl kill && notify-send \"Modo matar ventana\" " ..
        "\"Haz clic en la ventana que quieres forzar a cerrar. Clic derecho o Esc para cancelar.\" " ..
        "-a Hyprland -i process-stop -u critical"),
    { description = "Window: Force close (click the window)" })
-- Alt+F4 sigue llegando a la app (non_consuming, p. ej. una VM de Windows); solo recuerda que cerrar es Super+Q
hl.bind("ALT + F4",
    function()
        hl.exec_cmd(
            "notify-send \"Wrong close keybind\" \"Super+Q to close. Use Alt+F4 for Windows VMs\" -a Hyprland")
    end,
    { non_consuming = true, description = "Window: Reminder that Super+Q closes (Alt+F4 still reaches VMs)" })

--# Mouse
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Window: Move with the mouse" })
hl.bind("SUPER + mouse:274", hl.dsp.window.drag(), { mouse = true, description = "Window: Move with the mouse" })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Window: Resize with the mouse" })

--# Foco y posición dentro del workspace
local arrows = { "Left", "Right", "Up", "Down" }
local dirs = { "l", "r", "u", "d" }
local focusName = { "left", "right", "above", "below" }
local moveName = { "left", "right", "up", "down" }
for i = 1, 4 do
    hl.bind("SUPER + " .. arrows[i], hl.dsp.focus({ direction = dirs[i] }),
        { description = "Window: Focus the window " .. (i <= 2 and "on the " or "") .. focusName[i] })
end
for i = 1, 2 do
    hl.bind("SUPER + " .. ({ "BracketLeft", "BracketRight" })[i], hl.dsp.focus({ direction = dirs[i] }),
        { description = "Window: Focus the window on the " .. focusName[i] })
end
for i = 1, 4 do
    hl.bind("SUPER + SHIFT + " .. arrows[i], hl.dsp.window.move({ direction = dirs[i] }),
        { description = "Window: Move " .. moveName[i] .. " in the workspace" })
end
hl.bind("SUPER + Semicolon", hl.dsp.layout("splitratio -0.1"), { repeating = true, description = "Window: Shrink split" })
hl.bind("SUPER + Apostrophe", hl.dsp.layout("splitratio +0.1"), { repeating = true, description = "Window: Grow split" })

--# Modo
hl.bind("SUPER + ALT + Space", hl.dsp.window.float({ action = "toggle" }), { description = "Window: Float / tile" })
hl.bind("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }),
    { description = "Window: Maximize" })
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }),
    { description = "Window: Fullscreen" })
hl.bind("SUPER + ALT + F", hl.dsp.window.fullscreen_state({ internal = 0, client = 3, action = "toggle" }),
    { description = "Window: Fake fullscreen (the app thinks it is fullscreen)" })
hl.bind("SUPER + P", hl.dsp.window.pin(), { description = "Window: Pin (on every workspace)" })
hl.bind("SUPER + H", hl.dsp.global("quickshell:minimizeFocused"), { description = "Window: Minimize to the bar" })

--# Mandar a otro workspace del monitor enfocado, en su grupo activo (slot = 1..5). "Stay here" = tú no te mueves.
-- Solo "1".."5" y el numpad: "code:10".."code:14" es la MISMA tecla física que "1".."5"; con los dos Hyprland
-- disparaba dos veces y se llevaba dos ventanas ("me las mueve de 2 en 2").
for i = 1, wsGroupSize do
    hl.bind("SUPER + SHIFT + " .. (i % 10),
        hl.dsp.exec_cmd(wsMove .. " --action move --slot " .. i),
        { description = "Window: Send to workspace " .. i .. " (stay here)" })
end
for i = 1, wsGroupSize do
    hl.bind("SUPER + SHIFT + code:" .. numpadkey[i],
        hl.dsp.exec_cmd(wsMove .. " --action move --slot " .. i),
        { description = "Window: Send to workspace " .. i .. " (stay here)" })
end
-- Anterior / siguiente del grupo (vuelve al otro extremo)
hl.bind("SUPER + SHIFT + mouse_up", hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir -1"),
    { description = "Window: Send to the previous workspace (stay here)" })
hl.bind("SUPER + SHIFT + mouse_down", hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir +1"),
    { description = "Window: Send to the next workspace (stay here)" })
hl.bind("SUPER + SHIFT + Page_Up", hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir -1"),
    { description = "Window: Send to the previous workspace (stay here)" })
hl.bind("SUPER + SHIFT + Page_Down", hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir +1"),
    { description = "Window: Send to the next workspace (stay here)" })
hl.bind("SUPER + ALT + Page_Up", hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir -1"),
    { description = "Window: Send to the previous workspace (stay here)" })
hl.bind("SUPER + ALT + Page_Down", hl.dsp.exec_cmd(wsMove .. " --action move --slot-dir +1"),
    { description = "Window: Send to the next workspace (stay here)" })
-- Llevarla: la ventana y tú van al anterior / siguiente
hl.bind("CTRL + SUPER + SHIFT + Left", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir -1"),
    { description = "Window: Take to the previous workspace" })
hl.bind("CTRL + SUPER + SHIFT + Right", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir +1"),
    { description = "Window: Take to the next workspace" })
hl.bind("CTRL + SUPER + mouse_up", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir -1"),
    { description = "Window: Take to the previous workspace" })
hl.bind("CTRL + SUPER + mouse_down", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir +1"),
    { description = "Window: Take to the next workspace" })
-- Grupos (1–5, 6–10…)
hl.bind("SUPER + SHIFT + ALT + Page_Up", hl.dsp.exec_cmd(wsMove .. " --action move --group-dir -1"),
    { description = "Window: Send to the previous group (stay here)" })
hl.bind("SUPER + SHIFT + ALT + Page_Down", hl.dsp.exec_cmd(wsMove .. " --action move --group-dir +1"),
    { description = "Window: Send to the next group (stay here)" })
hl.bind("CTRL + SUPER + SHIFT + Up", hl.dsp.exec_cmd(wsMove .. " --action movefollow --group-dir +1"),
    { description = "Window: Take to the next group" })
hl.bind("CTRL + SUPER + SHIFT + Down", hl.dsp.exec_cmd(wsMove .. " --action movefollow --group-dir -1"),
    { description = "Window: Take to the previous group" })
-- Workspace especial (scratchpad)
hl.bind("SUPER + ALT + S", hl.dsp.window.move({ workspace = "special:special", follow = false }),
    { description = "Window: Send to the special workspace (scratchpad)" })


--##! Workspace
--# Ir al workspace N del monitor enfocado (no salta de monitor). code:10.. = misma tecla que 1..5 en otros
-- teclados/distribuciones; acá solo enfoca, así que repetirlo no hace daño
for i = 1, wsGroupSize do
    hl.bind("SUPER + " .. (i % 10), hl.dsp.exec_cmd(wsMove .. " --action focus --slot " .. i),
        { description = "Workspace: Go to workspace " .. i })
end
for i = 1, wsGroupSize do
    hl.bind("SUPER + code:" .. (9 + i), hl.dsp.exec_cmd(wsMove .. " --action focus --slot " .. i),
        { description = "Workspace: Go to workspace " .. i })
end
for i = 1, wsGroupSize do
    hl.bind("SUPER + code:" .. numpadkey[i], hl.dsp.exec_cmd(wsMove .. " --action focus --slot " .. i),
        { description = "Workspace: Go to workspace " .. i })
end
--# Anterior / siguiente del grupo (vuelve al otro extremo)
for _, keys in ipairs({ { "CTRL + SUPER + Left", "CTRL + SUPER + Right" }, { "SUPER + Page_Up", "SUPER + Page_Down" },
    { "CTRL + SUPER + Page_Up", "CTRL + SUPER + Page_Down" }, { "SUPER + mouse_up", "SUPER + mouse_down" },
    { "CTRL + SUPER + BracketLeft", "CTRL + SUPER + BracketRight" } }) do
    hl.bind(keys[1], hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir -1"),
        { description = "Workspace: Go to the previous workspace" })
    hl.bind(keys[2], hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir +1"),
        { description = "Workspace: Go to the next workspace" })
end
--# Grupos (respeta CYCLE_ONLY): arriba = siguiente
hl.bind("CTRL + SUPER + Up", hl.dsp.exec_cmd(wsMove .. " --action focus --group-dir +1"),
    { description = "Workspace: Next group of workspaces" })
hl.bind("CTRL + SUPER + Down", hl.dsp.exec_cmd(wsMove .. " --action focus --group-dir -1"),
    { description = "Workspace: Previous group of workspaces" })
--# Workspace especial (scratchpad)
hl.bind("SUPER + S", hl.dsp.workspace.toggle_special("special"),
    { description = "Workspace: Show / hide the special workspace (scratchpad)" })
hl.bind("CTRL + SUPER + S", hl.dsp.workspace.toggle_special("special"),
    { description = "Workspace: Show / hide the special workspace (scratchpad)" })
hl.bind("SUPER + mouse:275", hl.dsp.workspace.toggle_special("special"),
    { description = "Workspace: Show / hide the special workspace (scratchpad)" })


--##! Shell
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Shell: Search (tap Super)" })
hl.bind("SUPER + N", hl.dsp.global("quickshell:sidebarRightToggle"), { description = "Shell: Sidebar" })
hl.bind("SUPER + J", hl.dsp.global("quickshell:barToggle"), { description = "Shell: Show / hide the bar" })
hl.bind("SUPER + M", hl.dsp.global("quickshell:mediaControlsToggle"), { description = "Shell: Media controls" })
hl.bind("SUPER + G", hl.dsp.global("quickshell:overlayToggle"), { description = "Shell: Widget overlay" })
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Shell: Keybinds (this list)" })
hl.bind("CTRL + SUPER + ALT + Slash", hl.dsp.exec_cmd("xdg-open " .. HYPR_DIR .. "/config/keybinds.lua"),
    { description = "Shell: Edit keybinds" })
hl.bind("CTRL + ALT + Delete", hl.dsp.global("quickshell:sessionToggle"), { description = "Shell: Session menu" })
hl.bind("CTRL + ALT + Delete", hl.dsp.exec_cmd(qsIsAlive .. " || pkill wlogout || wlogout -p layer-shell"))
hl.bind("CTRL + SUPER + T", hl.dsp.global("quickshell:wallpaperSelectorToggle"), { description = "Shell: Change wallpaper" })
hl.bind("CTRL + SUPER + T", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/colors/switchwall.sh"))
hl.bind("CTRL + SUPER + ALT + T", hl.dsp.global("quickshell:wallpaperSelectorRandom"), { description = "Shell: Random wallpaper" })
hl.bind("CTRL + SUPER + SHIFT + D", hl.dsp.global("quickshell:toggleLightDark"), { description = "Shell: Light / dark mode" })
hl.bind("CTRL + SUPER + R", hl.dsp.exec_cmd("killall ydotool qs quickshell; " .. SHELL_DIR .. "/scripts/system/launch-shell.sh &"),
    { description = "Shell: Restart the shell" })
--# Máquinas virtuales: apaga todos los atajos hasta repetirlo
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
    end, { submap_universal = true, description = "Shell: Virtual machine mode (keybinds off / on)" })
end)


--##! Media
-- Por el shell y no `playerctl` solo: sin --player elige el primero por orden alfabético ("brave" ganaba aunque
-- sonara Chrome). El shell ya sabe cuál es el activo; playerctl queda de respaldo.
local mediaPlayPause = qsIpcCall .. " mpris playPause || playerctl play-pause"
local mediaPrevious = qsIpcCall .. " mpris previous || playerctl previous"
local mediaNextCommand = qsIpcCall .. " mpris next || playerctl next"
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%+ -l 1.5"),
    { locked = true, repeating = true, description = "Media: Volume up" })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 2%-"),
    { locked = true, repeating = true, description = "Media: Volume down" })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"),
    { locked = true, description = "Media: Mute sound" })
hl.bind("SUPER + SHIFT + M", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"),
    { locked = true, description = "Media: Mute sound" })
hl.bind("ALT + XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"),
    { locked = true, description = "Media: Mute microphone" })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"),
    { locked = true, description = "Media: Mute microphone" })
hl.bind("SUPER + ALT + M", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"),
    { locked = true, description = "Media: Mute microphone" })
hl.bind("SUPER + SHIFT + P", hl.dsp.exec_cmd(mediaPlayPause), { locked = true, description = "Media: Play / pause" })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(mediaPlayPause), { locked = true, description = "Media: Play / pause" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(mediaPlayPause), { locked = true, description = "Media: Play / pause" })
hl.bind("SUPER + SHIFT + N", hl.dsp.exec_cmd(mediaNextCommand), { locked = true, description = "Media: Next track" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(mediaNextCommand), { locked = true, description = "Media: Next track" })
hl.bind("SUPER + SHIFT + ALT + mouse:276", hl.dsp.exec_cmd(mediaNextCommand), { description = "Media: Next track" })
hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd(mediaPrevious), { locked = true, description = "Media: Previous track" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(mediaPrevious), { locked = true, description = "Media: Previous track" })
hl.bind("SUPER + SHIFT + ALT + mouse:275", hl.dsp.exec_cmd(mediaPrevious), { description = "Media: Previous track" })


--##! Screen
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(qsIpcCall .. " brightness increment || brightnessctl s 5%+"),
    { locked = true, repeating = true, description = "Screen: Brightness up" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(qsIpcCall .. " brightness decrement || brightnessctl s 5%-"),
    { locked = true, repeating = true, description = "Screen: Brightness down" })
--# Zoom (lupa) entre 1x y 3x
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
hl.bind("SUPER + Equal", function() zoomfunction(0.3) end, { repeating = true, description = "Screen: Zoom in" })
hl.bind("SUPER + code:86", function() zoomfunction(0.3) end, { repeating = true, description = "Screen: Zoom in" })
hl.bind("SUPER + Minus", function() zoomfunction(-0.3) end, { repeating = true, description = "Screen: Zoom out" })
hl.bind("SUPER + code:82", function() zoomfunction(-0.3) end, { repeating = true, description = "Screen: Zoom out" })


--##! Utilities
--# Portapapeles y emojis
hl.bind("SUPER + V", hl.dsp.global("quickshell:overviewClipboardToggle"), { description = "Utilities: Clipboard history" })
hl.bind("SUPER + V", hl.dsp.exec_cmd(
    qsIsAlive .. " || pkill fuzzel || cliphist list | fuzzel --match-mode fzf --dmenu | cliphist decode | wl-copy"))
hl.bind("SUPER + Period", hl.dsp.global("quickshell:overviewEmojiToggle"), { description = "Utilities: Emoji picker" })
hl.bind("SUPER + Period", hl.dsp.exec_cmd(qsIsAlive .. " || pkill fuzzel || " .. scripts .. "/search/fuzzel-emoji.sh copy"))
--# Capturas
hl.bind("SUPER + SHIFT + S", hl.dsp.global("quickshell:regionScreenshot"), { description = "Utilities: Screenshot of a region" })
hl.bind("SUPER + SHIFT + S",
    hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || hyprshot --freeze --clipboard-only --mode region --silent"))
-- Pantalla entera: el shell copia, suena y avisa igual que el recorte; sin shell, grim directo
local grimhyprctl = "grim -o \"$(hyprctl activeworkspace -j | jq -r '.monitor')\""
hl.bind("Print", hl.dsp.global("quickshell:screenScreenshot"),
    { locked = true, description = "Utilities: Screenshot of the screen >> clipboard" })
hl.bind("Print", hl.dsp.exec_cmd(qsIsAlive .. " || " .. grimhyprctl .. " - | wl-copy"), { locked = true })
hl.bind("CTRL + Print", hl.dsp.global("quickshell:screenScreenshotSave"),
    { locked = true, description = "Utilities: Screenshot of the screen >> clipboard & file" })
hl.bind("CTRL + Print", hl.dsp.exec_cmd(qsIsAlive .. " || { mkdir -p $(xdg-user-dir PICTURES)/Screenshots && " ..
    grimhyprctl .. " $(xdg-user-dir PICTURES)/Screenshots/Screenshot_\"$(date '+%Y-%m-%d_%H.%M.%S')\".png && " ..
    grimhyprctl .. " - | wl-copy; }"), { locked = true })
hl.bind("SUPER + SHIFT + A", hl.dsp.global("quickshell:regionSearch"), { description = "Utilities: Search a region (Google Lens)" })
hl.bind("SUPER + SHIFT + A", hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || " .. scripts .. "/images/snip_to_search.sh"))
--# Texto de una región (OCR)
local ocrFallbackCmd = qsIsAlive ..
    " || pidof slurp || grim -g \"$(slurp $SLURP_ARGS)\" \"/tmp/ocr_image.png\" && tesseract \"/tmp/ocr_image.png\" stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | tr '\\\\n' '+' | sed 's/\\\\+$/\\\\n/') | wl-copy && rm \"/tmp/ocr_image.png\""
hl.bind("SUPER + SHIFT + X", hl.dsp.global("quickshell:regionOcr"), { description = "Utilities: Copy text from a region (OCR)" })
hl.bind("SUPER + SHIFT + X", hl.dsp.exec_cmd(ocrFallbackCmd))
hl.bind("SUPER + SHIFT + T", hl.dsp.global("quickshell:regionOcr"), { description = "Utilities: Copy text from a region (OCR)" })
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd(ocrFallbackCmd))
--# Explicar el inglés de una región (cómics): Claude Code con la suscripción, ver scripts/images/explain-region.py
hl.bind("SUPER + SHIFT + E", hl.dsp.global("quickshell:regionExplain"), { description = "Utilities: Explain English text in a region" })
hl.bind("SUPER + SHIFT + E", hl.dsp.exec_cmd(qsIsAlive ..
    " || pidof slurp || { f=$(mktemp --suffix=.png) && grim -g \"$(slurp $SLURP_ARGS)\" \"$f\" && python3 -B " ..
    scripts .. "/images/explain-region.py \"$f\" || rm -f \"$f\"; }"))
--# Grabar
hl.bind("SUPER + SHIFT + R", hl.dsp.global("quickshell:regionRecord"),
    { locked = true, description = "Utilities: Record a region (audio: Recorder setting)" })
hl.bind("SUPER + SHIFT + R", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/videos/record.sh"), { locked = true })
hl.bind("SUPER + ALT + R", hl.dsp.global("quickshell:regionRecord"),
    { locked = true, description = "Utilities: Record a region (audio: Recorder setting)" })
hl.bind("SUPER + ALT + R", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/videos/record.sh"), { locked = true })
hl.bind("CTRL + ALT + R", hl.dsp.exec_cmd(qsScripts .. "/videos/record.sh --fullscreen"),
    { locked = true, description = "Utilities: Record the screen without audio" })
hl.bind("SUPER + SHIFT + ALT + R", hl.dsp.exec_cmd(qsScripts .. "/videos/record.sh --fullscreen --sound"),
    { locked = true, description = "Utilities: Record the screen (audio: Recorder setting)" })
--# Otros
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"), { description = "Utilities: Pick a color #RRGGBB >> clipboard" })
hl.bind("SUPER + SHIFT + G", hl.dsp.exec_cmd(SHELL_DIR .. "/scripts/gaming/mangohud-toggle.sh"),
    { description = "Utilities: MangoHud overlay (games)" })


--##! Session
-- Bloquea directo en el shell (loginctl pasa por hypridle, que está pausado en pantalla completa o con Keep awake;
-- sin shell, hyprlock) y apaga las pantallas sin suspender
hl.bind("SUPER + L", hl.dsp.exec_cmd("hyprctl dispatch 'hl.dsp.global(\"quickshell:lock\")'; pidof qs quickshell >/dev/null || hyprlock & sleep 0.5; hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'"),
    { description = "Session: Lock" })
-- sleep 1: sin él, soltar la tecla aborta el S3
hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("bash -c 'sleep 1; systemctl suspend || loginctl suspend'"),
    { locked = true, description = "Session: Sleep" })
hl.bind("CTRL + SHIFT + ALT + SUPER + Delete", hl.dsp.exec_cmd("systemctl poweroff || loginctl poweroff"),
    { description = "Session: Shut down" })
-- Suspender al cerrar la tapa (portátil), si no fuera ya lo de siempre:
-- hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("systemctl suspend || loginctl suspend"), { locked = true })
