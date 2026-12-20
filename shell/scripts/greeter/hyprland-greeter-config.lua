-- sysc-greet greeter session (Hyprland variant). greetd runs it as the
-- `greeter` user: start-hyprland -- --config /etc/greetd/hyprland-greeter-config.lua
--
-- Managed by 'setup greeter apply' — replaces the file sysc-greet-hyprland ships.
-- That one is in the package's backup=, so upgrades leave this alone and drop a
-- .pacnew next to it instead.
--
-- Same as upstream, plus one thing: the login lands on the monitor pinned in
-- /etc/greetd/greeter-output (EDID descriptions, most wanted first — connector
-- names move every time a driver update renumbers them), and EVERY OTHER OUTPUT
-- STAYS OFF, like in the session's monitors.lua.
--
-- Why off and not just unfocused: with all of them on, Hyprland segfaulted 2s
-- into the greeter in Aquamarine::CDRMBackend::flushAsyncCommitEvents (a
-- page-flip on the TV, which sits in standby with no CRTC), start-hyprland
-- relaunched it in safe mode, safe mode skips this file, and the login came up
-- on the TV with "your config has errors". The session, which only lights the
-- Samsung, never crashes.
--
-- The choice is made here, while parsing, so the other outputs are never
-- modeset at all — turning them off later would be the same teardown that
-- crashes. hl.get_monitors() is empty this early, so the EDIDs are read from
-- /sys/class/drm directly.

local GREETER_ENV = "cd /var/lib/greeter && env HOME=/var/lib/greeter"
    .. " XDG_CACHE_HOME=/var/lib/greeter/.cache"
    .. " XDG_CONFIG_HOME=/var/lib/greeter/.config"
    .. " XDG_STATE_HOME=/var/lib/greeter/.local/state"
local WANT_FILE = "/etc/greetd/greeter-output"
-- Teclado de la sesión (Settings → General → Language), para escribir la contraseña con la misma distribución.
local KEYBOARD_FILE = "/etc/greetd/greeter-keyboard"

local function greeter_keyboard()
    local layout, variant = "us", ""
    local f = io.open(KEYBOARD_FILE, "r")
    if not f then return layout, variant end
    for line in f:lines() do
        local key, value = line:match("^%s*(%w+)%s*=%s*([%w_,-]*)%s*$")
        if key == "layout" and value ~= "" then layout = value end
        if key == "variant" then variant = value end
    end
    f:close()
    return layout, variant
end
local KB_LAYOUT, KB_VARIANT = greeter_keyboard()

-- Same pointer as the session (hypr/config/autostart.lua), so it does not change shape
-- at login.
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")

hl.config({
    animations = { enabled = false },
    decoration = {
        rounding = 0,
        blur = { enabled = false },
        shadow = { enabled = false },
    },
    general = { gaps_in = 0, gaps_out = 0, border_size = 0 },
    input = { kb_layout = KB_LAYOUT, kb_variant = KB_VARIANT, repeat_delay = 400, repeat_rate = 40 },
    misc = { disable_hyprland_logo = true },
})

hl.window_rule({ match = { class = "kitty" }, rounding = 0 })

-- Descriptions (or connector names) from WANT_FILE, most wanted first.
local function wanted_outputs()
    local wants = {}
    local f = io.open(WANT_FILE, "r")
    if not f then return wants end
    for raw in f:lines() do
        local line = raw:match("^%s*(.-)%s*$")
        if line ~= "" and not line:match("^#") then table.insert(wants, line) end
    end
    f:close()
    return wants
end

local function read_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("a")
    f:close()
    return data
end

-- Product name (descriptor 0xFC), serial as text (0xFF) and numeric serial
-- (bytes 12-15) from an EDID base block. Hyprland's description is make +
-- name + whichever serial exists, so matching name and either serial covers it.
local function edid_fields(blob)
    if not blob or #blob < 128 then return nil end
    local name, serial = "", ""
    for _, off in ipairs({ 54, 72, 90, 108 }) do
        local d = blob:sub(off + 1, off + 18)
        if d:sub(1, 3) == "\0\0\0" then
            local text = d:sub(6):match("^[^\n]*"):match("^%s*(.-)%s*$")
            if d:byte(4) == 0xFC then name = text elseif d:byte(4) == 0xFF then serial = text end
        end
    end
    local b1, b2, b3, b4 = blob:byte(13, 16)
    return name, serial, string.format("0x%08X", b1 | b2 << 8 | b3 << 16 | b4 << 24)
end

-- { name = "DP-3", model = ..., serial = ..., serial_hex = ... } per connected output.
local function connected_outputs()
    local outputs = {}
    local ls = io.popen("ls -d /sys/class/drm/card*-* 2>/dev/null")
    if not ls then return outputs end
    for dir in ls:lines() do
        if (read_file(dir .. "/status") or ""):match("^connected") then
            local model, serial, serial_hex = edid_fields(read_file(dir .. "/edid"))
            table.insert(outputs, {
                name = dir:match("card%d+%-(.+)$"),
                model = model or "", serial = serial or "", serial_hex = serial_hex or "",
            })
        end
    end
    ls:close()
    return outputs
end

local function matches(output, want)
    if output.name == want then return true end
    if output.model == "" or not want:find(output.model, 1, true) then return false end
    return (output.serial ~= "" and want:find(output.serial, 1, true) ~= nil)
        or want:find(output.serial_hex, 1, true) ~= nil
end

-- Settings → Lock & login, copiado sin sudo por scripts/greeter/sync-greeter.sh del shell:
--   greeter=sysc|quickshell  — quickshell es la misma pantalla que el bloqueo (greeter.qml del shell)
--   monitors=main|all        — all enciende todos los monitores habilitados en Display (los de WANT_FILE)
local SETTINGS_FILE = "/var/lib/greeter/shared/greeter.conf"
local QS_GREETER = "/usr/share/dotfiles-greeter/shell/greeter.qml"
local QS_ENV = "cd /var/lib/greeter && env HOME=/var/lib/greeter"
    .. " XDG_CACHE_HOME=/var/lib/greeter/.cache"
    .. " XDG_CONFIG_HOME=/var/lib/greeter/shared/config"
    .. " XDG_STATE_HOME=/var/lib/greeter/shared/state"

local function greeter_settings()
    local settings = { greeter = "sysc", monitors = "main", layout = {} }
    local f = io.open(SETTINGS_FILE, "r")
    if not f then return settings end
    for line in f:lines() do
        local position, desc = line:match("^%s*layout%s*=%s*(%d+x%d+)%s+(.-)%s*$")
        if position then
            table.insert(settings.layout, { position = position, desc = desc })
        else
            local key, value = line:match("^%s*(%w+)%s*=%s*(%S*)%s*$")
            if key then settings[key] = value end
        end
    end
    f:close()
    return settings
end

local function file_exists(path)
    local f = io.open(path, "r")
    if f then f:close() end
    return f ~= nil
end

local SETTINGS = greeter_settings()

-- Connected wanted monitors, most wanted first (the first is the main one), plus
-- all connected outputs. An empty list means "wherever Hyprland puts it", the
-- safe way to fail: a login on the wrong screen beats no login.
local function greeter_monitors()
    local outputs = connected_outputs()
    local chosen, taken = {}, {}
    for _, want in ipairs(wanted_outputs()) do
        for _, o in ipairs(outputs) do
            if not taken[o.name] and matches(o, want) then
                table.insert(chosen, o.name)
                taken[o.name] = true
            end
        end
    end
    return chosen, outputs
end

local LIT, OUTPUTS = greeter_monitors()
if SETTINGS.monitors ~= "all" then LIT = { LIT[1] } end
local GREETER_MONITOR = LIT[1]

if GREETER_MONITOR then
    -- Alone: at 0x0. Several: where Settings → Display puts them (the layout lines), so moving the mouse
    -- between them works as in the session; without a layout line, to the right.
    local lit = {}
    for _, name in ipairs(LIT) do
        lit[name] = true
        local position = #LIT == 1 and "0x0" or "auto-right"
        if #LIT > 1 then
            for _, o in ipairs(OUTPUTS) do
                if o.name == name then
                    for _, entry in ipairs(SETTINGS.layout) do
                        if matches(o, entry.desc) then position = entry.position end
                    end
                end
            end
        end
        hl.monitor({ output = name, mode = "preferred", position = position, scale = "auto" })
    end
    -- Outputs not wanted (disabled in Display, like the TV) stay off: see the crash above.
    for _, o in ipairs(OUTPUTS) do
        if not lit[o.name] then hl.monitor({ output = o.name, disabled = true }) end
    end
else
    hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })
end

hl.on("hyprland.start", function()
    -- sysc-greet treats the FOCUSED output as its primary, so focus matters as
    -- much as where kitty opens. On the other lit outputs it draws its own
    -- background (secondary backgrounds, Hyprland >= 0.55).
    local sysc = "(" .. GREETER_ENV .. " /usr/local/bin/sysc-greet --wallpaper-daemon &"
        .. " " .. GREETER_ENV .. " kitty --start-as=fullscreen --config=/etc/greetd/kitty.conf /usr/local/bin/sysc-greet)"
    local greeter = sysc
    if SETTINGS.greeter == "quickshell" and file_exists(QS_GREETER) and file_exists("/usr/bin/qs") then
        -- If Quickshell fails (exits with an error) fall back to sysc-greet: never end up without a login.
        -- GREETER_MAIN: the monitor with the password field (greeter.qml).
        greeter = "(" .. QS_ENV .. " GREETER_MAIN=" .. (GREETER_MONITOR or "") .. " /usr/bin/qs -p " .. QS_GREETER .. ") || " .. sysc
    end
    greeter = greeter .. " && hyprctl dispatch 'hl.dsp.exit()'"

    if GREETER_MONITOR then
        hl.dispatch(hl.dsp.focus({ monitor = GREETER_MONITOR }))
        hl.exec_cmd(greeter, { monitor = GREETER_MONITOR })
    else
        hl.exec_cmd(greeter)
    end
end)
