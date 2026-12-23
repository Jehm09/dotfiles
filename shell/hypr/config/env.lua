local home_dir = os.getenv("HOME")

-- Wayland
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Applications
-- Sin duplicados: este archivo corre de nuevo en cada recarga de la config, y anteponer sobre el valor
-- ya modificado sumaba otra copia por recarga (llegó a cientos de entradas en cada app abierta).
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

-- MangoHud solo en los juegos: el lanzador del shell abre Steam con MANGOHUD=1 (services/Search.qml) y sus juegos
-- lo heredan. Global (MANGOHUD=1 acá) cargaba su capa Vulkan en todo: Zed, el shell. OpenGL: `mangohud %command%`

-- Cursor para todo lo que no lee gsettings (XWayland, Qt, Electron, juegos): sin esto caen al default del
-- sistema (/usr/share/icons/default → Adwaita) y el puntero cambia según la ventana. Se elige en
-- Settings → Appearance → Cursor (scripts/cursor/cursors.py escribe hypr-cursor.lua); autostart.lua también lo usa.
if is_file_exists(STATE_DIR .. "/hypr-cursor.lua") then
    dofile(STATE_DIR .. "/hypr-cursor.lua")
end
CURSOR_THEME = CURSOR_THEME or "Bibata-Modern-Classic"
CURSOR_SIZE = CURSOR_SIZE or 24
hl.env("XCURSOR_THEME", CURSOR_THEME)
hl.env("XCURSOR_SIZE", tostring(CURSOR_SIZE))
