-- Keyboard shortcuts. Settings → Keybinds (Super+/) reads them from `hyprctl binds -j`: every bind with
-- description = "Category: action" shows up (categories: Apps, Window, Workspace, Shell, Media, Screen, Utilities,
-- Session). Binds that do the same thing share a description and show in a single row.
-- Only internal ones (not shortcuts) and the "no shell" fallbacks (`qsIsAlive || …`) have no description;
-- fallbacks go right below their bind with the same key.

local qsScripts = SHELL_DIR .. "/scripts"
local scripts = SHELL_DIR .. "/scripts"
local qsIpcCall = shellIpc
local qsIsAlive = qsIpcCall .. " shell alive"
local wsMove = SHELLCTL .. " ws"
local wsGroupSize = 5
local numpadkey = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }   -- numpad 1..0

--##! Internal: Super alone opens search
-- Hyprland release bind (not the shell's searchToggleRelease): Hyprland doesn't fire it if another key was
-- pressed with Super (SUPER+1…). Through IPC, not hl.dsp.global: a release bind doesn't reach GlobalShortcut.onPressed.
-- Mouse buttons and wheel don't count as "another key" for Hyprland: each Super+mouse marks superUsed
-- (non_consuming: the real bind still runs). Holding Super for 300 ms shows the workspace numbers
-- (modules/Shortcuts.qml, same time) and that release doesn't open search either. Decided here, not in the shell:
-- the release event and the IPC don't arrive in a fixed order.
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
-- Not shortcuts: they only report that Super was used with the mouse
for _, mods in ipairs({ "SUPER", "SUPER + SHIFT", "CTRL + SUPER", "SUPER + ALT", "SUPER + SHIFT + ALT" }) do
    for _, button in ipairs({ "mouse_up", "mouse_down", "mouse:272", "mouse:273", "mouse:274", "mouse:275", "mouse:276" }) do
        hl.bind(mods .. " + " .. button, function() superUsed = true end, { non_consuming = true })
    end
end
-- Hold Super: numbers on the bar bubbles (hidden on release)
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
--# Close
hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Window: Close" })
hl.bind("CTRL + SUPER + SHIFT + Q", hl.dsp.exec_cmd(
        "hyprctl kill && notify-send \"Modo matar ventana\" " ..
        "\"Haz clic en la ventana que quieres forzar a cerrar. Clic derecho o Esc para cancelar.\" " ..
        "-a Hyprland -i process-stop -u critical"),
    { description = "Window: Force close (click the window)" })
-- Alt+F4 still reaches the app (non_consuming, e.g. a Windows VM); it's only a reminder that closing is Super+Q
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

--# Focus and position within the workspace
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

--# Mode
hl.bind("SUPER + ALT + Space", hl.dsp.window.float({ action = "toggle" }), { description = "Window: Float / tile" })
hl.bind("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }),
    { description = "Window: Maximize" })
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }),
    { description = "Window: Fullscreen" })
hl.bind("SUPER + ALT + F", hl.dsp.window.fullscreen_state({ internal = 0, client = 3, action = "toggle" }),
    { description = "Window: Fake fullscreen (the app thinks it is fullscreen)" })
hl.bind("SUPER + P", hl.dsp.window.pin(), { description = "Window: Pin (on every workspace)" })
hl.bind("SUPER + H", hl.dsp.global("quickshell:minimizeFocused"), { description = "Window: Minimize to the bar" })

--# Send to another workspace of the focused monitor, in its active group (slot = 1..5). "Stay here" = you don't move.
-- Only "1".."5" and the numpad: "code:10".."code:14" is the SAME physical key as "1".."5"; with both, Hyprland
-- fired twice and moved two windows ("it moves them 2 at a time").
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
-- Previous / next in the group (wraps around)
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
-- Take it along: the window and you go to the previous / next
hl.bind("CTRL + SUPER + SHIFT + Left", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir -1"),
    { description = "Window: Take to the previous workspace" })
hl.bind("CTRL + SUPER + SHIFT + Right", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir +1"),
    { description = "Window: Take to the next workspace" })
hl.bind("CTRL + SUPER + mouse_up", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir -1"),
    { description = "Window: Take to the previous workspace" })
hl.bind("CTRL + SUPER + mouse_down", hl.dsp.exec_cmd(wsMove .. " --action movefollow --slot-dir +1"),
    { description = "Window: Take to the next workspace" })
-- Groups (1–5, 6–10…)
hl.bind("SUPER + SHIFT + ALT + Page_Up", hl.dsp.exec_cmd(wsMove .. " --action move --group-dir -1"),
    { description = "Window: Send to the previous group (stay here)" })
hl.bind("SUPER + SHIFT + ALT + Page_Down", hl.dsp.exec_cmd(wsMove .. " --action move --group-dir +1"),
    { description = "Window: Send to the next group (stay here)" })
hl.bind("CTRL + SUPER + SHIFT + Up", hl.dsp.exec_cmd(wsMove .. " --action movefollow --group-dir +1"),
    { description = "Window: Take to the next group" })
hl.bind("CTRL + SUPER + SHIFT + Down", hl.dsp.exec_cmd(wsMove .. " --action movefollow --group-dir -1"),
    { description = "Window: Take to the previous group" })
-- Special workspace (scratchpad)
hl.bind("SUPER + ALT + S", hl.dsp.window.move({ workspace = "special:special", follow = false }),
    { description = "Window: Send to the special workspace (scratchpad)" })


--##! Workspace
--# Go to workspace N of the focused monitor (doesn't jump monitors). code:10.. = same key as 1..5 on other
-- keyboards/layouts; here it only focuses, so repeating it is harmless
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
--# Previous / next in the group (wraps around)
for _, keys in ipairs({ { "CTRL + SUPER + Left", "CTRL + SUPER + Right" }, { "SUPER + Page_Up", "SUPER + Page_Down" },
    { "CTRL + SUPER + Page_Up", "CTRL + SUPER + Page_Down" }, { "SUPER + mouse_up", "SUPER + mouse_down" },
    { "CTRL + SUPER + BracketLeft", "CTRL + SUPER + BracketRight" } }) do
    hl.bind(keys[1], hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir -1"),
        { description = "Workspace: Go to the previous workspace" })
    hl.bind(keys[2], hl.dsp.exec_cmd(wsMove .. " --action focus --slot-dir +1"),
        { description = "Workspace: Go to the next workspace" })
end
--# Groups (respects CYCLE_ONLY): up = next
hl.bind("CTRL + SUPER + Up", hl.dsp.exec_cmd(wsMove .. " --action focus --group-dir +1"),
    { description = "Workspace: Next group of workspaces" })
hl.bind("CTRL + SUPER + Down", hl.dsp.exec_cmd(wsMove .. " --action focus --group-dir -1"),
    { description = "Workspace: Previous group of workspaces" })
--# Special workspace (scratchpad)
hl.bind("SUPER + S", hl.dsp.workspace.toggle_special("special"),
    { description = "Workspace: Show / hide the special workspace (scratchpad)" })
hl.bind("CTRL + SUPER + S", hl.dsp.workspace.toggle_special("special"),
    { description = "Workspace: Show / hide the special workspace (scratchpad)" })
hl.bind("SUPER + mouse:275", hl.dsp.workspace.toggle_special("special"),
    { description = "Workspace: Show / hide the special workspace (scratchpad)" })


--##! Shell
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Shell: Search (tap Super)" })
hl.bind("SUPER + N", hl.dsp.global("quickshell:sidebarRightToggle"), { description = "Shell: Controls" })
hl.bind("SUPER + K", hl.dsp.global("quickshell:bluetoothToggle"), { description = "Shell: Bluetooth devices" })
hl.bind("SUPER + J", hl.dsp.global("quickshell:barToggle"), { description = "Shell: Show / hide the bar" })
hl.bind("SUPER + M", hl.dsp.global("quickshell:mediaControlsToggle"), { description = "Shell: Media controls" })
hl.bind("SUPER + G", hl.dsp.global("quickshell:overlayToggle"), { description = "Shell: Game bar" })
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
--# Virtual machines: turns off every shortcut until pressed again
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
-- Through the shell and not just `playerctl`: without --player it picks the first alphabetically ("brave" won even
-- when Chrome was playing). The shell already knows the active one; playerctl is the fallback.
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
--# Zoom (magnifier) between 1x and 3x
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
--# Clipboard and emojis
hl.bind("SUPER + V", hl.dsp.global("quickshell:overviewClipboardToggle"), { description = "Utilities: Clipboard history" })
hl.bind("SUPER + V", hl.dsp.exec_cmd(
    qsIsAlive .. " || pkill fuzzel || cliphist list | fuzzel --match-mode fzf --dmenu | cliphist decode | wl-copy"))
hl.bind("SUPER + Period", hl.dsp.global("quickshell:overviewEmojiToggle"), { description = "Utilities: Emoji picker" })
hl.bind("SUPER + Period", hl.dsp.exec_cmd(qsIsAlive .. " || pkill fuzzel || " .. scripts .. "/search/fuzzel-emoji.sh copy"))
--# Screenshots
hl.bind("SUPER + SHIFT + S", hl.dsp.global("quickshell:regionScreenshot"), { description = "Utilities: Screenshot of a region" })
hl.bind("SUPER + SHIFT + S",
    hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || hyprshot --freeze --clipboard-only --mode region --silent"))
-- Whole screen: the shell copies, plays a sound and notifies just like the crop; without the shell, grim directly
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
--# Text from a region (OCR)
local ocrFallbackCmd = qsIsAlive ..
    " || pidof slurp || grim -g \"$(slurp $SLURP_ARGS)\" \"/tmp/ocr_image.png\" && tesseract \"/tmp/ocr_image.png\" stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | tr '\\\\n' '+' | sed 's/\\\\+$/\\\\n/') | wl-copy && rm \"/tmp/ocr_image.png\""
hl.bind("SUPER + SHIFT + X", hl.dsp.global("quickshell:regionOcr"), { description = "Utilities: Copy text from a region (OCR)" })
hl.bind("SUPER + SHIFT + X", hl.dsp.exec_cmd(ocrFallbackCmd))
hl.bind("SUPER + SHIFT + T", hl.dsp.global("quickshell:regionOcr"), { description = "Utilities: Copy text from a region (OCR)" })
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd(ocrFallbackCmd))
--# Explain the English in a region (comics): Claude Code with the subscription, see scripts/images/explain-region.py
hl.bind("SUPER + SHIFT + E", hl.dsp.global("quickshell:regionExplain"), { description = "Utilities: Explain English text in a region" })
hl.bind("SUPER + SHIFT + E", hl.dsp.exec_cmd(qsIsAlive ..
    " || pidof slurp || { f=$(mktemp --suffix=.png) && grim -g \"$(slurp $SLURP_ARGS)\" \"$f\" && python3 -B " ..
    scripts .. "/images/explain-region.py \"$f\" || rm -f \"$f\"; }"))
--# Record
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
--# Other
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"), { description = "Utilities: Pick a color #RRGGBB >> clipboard" })
hl.bind("SUPER + SHIFT + G", hl.dsp.exec_cmd(SHELL_DIR .. "/scripts/gaming/mangohud-toggle.sh"),
    { description = "Utilities: MangoHud overlay (games)" })


--##! Session
-- Locks directly in the shell (loginctl goes through hypridle, which is paused in fullscreen or with Keep awake;
-- without the shell, hyprlock)
local function lockCmd(shortcut)
    return "hyprctl dispatch 'hl.dsp.global(\"quickshell:" .. shortcut .. "\")'; pidof qs quickshell >/dev/null || hyprlock"
end
hl.bind("SUPER + L", hl.dsp.exec_cmd(lockCmd("lock")), { description = "Session: Lock" })
-- For leaving a game running overnight: screens and RGB off, never suspends. The lights come back on unlock
hl.bind("SUPER + CTRL + L", hl.dsp.exec_cmd(lockCmd("lockDark") .. " & sleep 0.5; hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'"),
    { locked = true, description = "Session: Lock, screens and lights off" })
-- sleep 1: without it, releasing the key aborts S3
hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("bash -c 'sleep 1; systemctl suspend || loginctl suspend'"),
    { locked = true, description = "Session: Sleep" })
hl.bind("CTRL + SHIFT + ALT + SUPER + Delete", hl.dsp.exec_cmd("systemctl poweroff || loginctl poweroff"),
    { description = "Session: Shut down" })
-- Suspend on lid close (laptop), if that weren't already the default:
-- hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("systemctl suspend || loginctl suspend"), { locked = true })
