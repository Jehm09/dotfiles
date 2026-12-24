local home_dir = os.getenv("HOME")

-- Wayland
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Applications
-- No duplicates: this file runs again on every config reload, and prepending to the already
-- modified value added another copy per reload (it reached hundreds of entries in every open app).
local function join_unique(dirs)
    local seen, out = {}, {}
    for dir in dirs:gmatch("[^:]+") do
        if not seen[dir] then
            seen[dir] = true
            out[#out + 1] = dir
        end
    end
    return table.concat(out, ":")
end
local xdg_data_dirs_old = os.getenv("XDG_DATA_DIRS") or ""
hl.env("XDG_DATA_DIRS", join_unique(home_dir .. "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share:" .. xdg_data_dirs_old))

-- Themes
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "kde")
hl.env("XDG_MENU_PREFIX", "plasma-")

-- Virtual environment
hl.env("ILLOGICAL_IMPULSE_VIRTUAL_ENV", home_dir .. "/.local/state/quickshell/.venv")

-- MangoHud only in games: the shell launcher opens Steam with MANGOHUD=1 (services/Search.qml) and its games
-- inherit it. Global (MANGOHUD=1 here) loaded its Vulkan layer into everything: Zed, the shell. OpenGL: `mangohud %command%`

-- Cursor for everything that doesn't read gsettings (XWayland, Qt, Electron, games): without this they fall back to the
-- system default (/usr/share/icons/default → Adwaita) and the pointer changes per window. Picked in
-- Settings → Appearance → Cursor (scripts/cursor/cursors.py writes hypr-cursor.lua); autostart.lua uses it too.
if is_file_exists(STATE_DIR .. "/hypr-cursor.lua") then
    dofile(STATE_DIR .. "/hypr-cursor.lua")
end
CURSOR_THEME = CURSOR_THEME or "Bibata-Modern-Classic"
CURSOR_SIZE = CURSOR_SIZE or 24
hl.env("XCURSOR_THEME", CURSOR_THEME)
hl.env("XCURSOR_SIZE", tostring(CURSOR_SIZE))
