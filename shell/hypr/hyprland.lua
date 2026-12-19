-- Config de Hyprland del shell propio. Este archivo solo carga los de `config/`, en orden.
--
-- HYPR_DIR    esta carpeta (en el repo; al pasar al shell nuevo se enlaza como ~/.config/hypr)
-- SHELL_DIR   el shell de Quickshell (sus scripts están en SHELL_DIR/scripts)
-- MACHINE_DIR archivos propios de cada equipo que generan los scripts de pantallas y teclado
--             (monitors.lua, workspaces.lua, keyboard.lua); siempre en ~/.config/hypr
-- STATE_DIR   lo que genera el shell (animaciones, fondo de video); no va al repo
HOME = os.getenv("HOME")
HYPR_DIR = os.getenv("SHELL_HYPR_DIR") or (HOME .. "/.config/hypr")
SHELL_DIR = os.getenv("SHELL_DIR") or (HOME .. "/.config/quickshell/shell")
MACHINE_DIR = HOME .. "/.config/hypr"
STATE_DIR = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/shell"
package.path = HYPR_DIR .. "/?.lua;" .. MACHINE_DIR .. "/?.lua;" .. package.path
-- Para que el shell sepa dónde está todo (Settings → Animations, modo juego, scripts)
hl.env("SHELL_HYPR_DIR", HYPR_DIR)
hl.env("SHELL_DIR", SHELL_DIR)
-- Binario de tools/shellctl (workspaces, pantallas, idle); ./dev y ./session lo compilan
SHELLCTL = SHELL_DIR .. "/tools/shellctl/target/release/shellctl"

require("lib")

require("config.variables")   -- apps y valores que usan los demás
require("config.env")         -- variables de entorno
require("config.autostart")   -- lo que arranca con la sesión
require("config.general")     -- aspecto, entrada, animaciones base
require("config.rules")       -- reglas de ventanas y capas
require("config.keybinds")    -- atajos

-- Colores generados por matugen al cambiar el fondo o el tema
for _, colors in ipairs({ STATE_DIR .. "/hypr-colors.lua", MACHINE_DIR .. "/hyprland/colors.lua" }) do
    if is_file_exists(colors) then
        dofile(colors)
        break
    end
end

-- Pantallas y teclado de este equipo (Settings → Display / Language)
for _, machine in ipairs({ "workspaces", "monitors", "keyboard" }) do
    if is_file_exists(MACHINE_DIR .. "/" .. machine .. ".lua") then
        require(machine)
    end
end

-- Lo que cambia el shell (modo juego), las animaciones y el blur de Settings
require("config.overrides")
for _, generated in ipairs({ "hypr-animations.lua", "hypr-blur.lua" }) do
    if is_file_exists(STATE_DIR .. "/" .. generated) then
        dofile(STATE_DIR .. "/" .. generated)
    end
end

-- Monitor primario de XWayland (Steam/juegos X11): primero de display.order, por EDID
for _, event in ipairs({ "hyprland.start", "monitor.added", "monitor.layout_changed" }) do
    hl.on(event, function() hl.exec_cmd(SHELLCTL .. " display primary") end)
end
