-- put former exec-once commands inside the func and former exec commands outside
-- ./session --nested: Hyprland en una ventana dentro de la sesión real. Solo arranca el shell; lo demás
-- (D-Bus/systemd, hypridle, portapapeles, audio) ya corre en la sesión de fuera y pisarlo la rompería.
local nested = os.getenv("SHELL_DEV_ALONGSIDE") == "1"
-- launch-shell.sh: qs -p con los log-rules del shell y, si todas las pantallas están en la NVIDIA, solo su EGL.
-- Sin DISABLE_MANGOHUD=1: todo lo que abre el shell lo heredaba (también Steam, y sus juegos quedaban sin MangoHud).
-- Ya no hace falta: MANGOHUD=1 dejó de ser global (env.lua)
local qsShell = SHELL_DIR .. "/scripts/system/launch-shell.sh"

hl.on("hyprland.start", function ()
    if nested then
        hl.exec_cmd(qsShell)
        hl.exec_cmd("hyprctl setcursor " .. CURSOR_THEME .. " " .. CURSOR_SIZE)
        return
    end

    -- Settings → Display: aplica monitores/workspaces cada vez que se guarda el config.json
    hl.exec_cmd(SHELLCTL .. " display watch")
    -- Botón de mute del micrófono USB (Seiren X) = mute de ese micrófono en el sistema
    hl.exec_cmd(SHELLCTL .. " mic-button")

    -- Bar, wallpaper
    hl.exec_cmd(SHELL_DIR .. "/scripts/session/start_geoclue_agent.sh")
    hl.exec_cmd(qsShell)
    -- Fondo de video (lo genera switchwall.sh al elegir uno)
    local videoWallpaper = STATE_DIR .. "/restore-video-wallpaper.sh"
    if is_file_exists(videoWallpaper) then hl.exec_cmd(videoWallpaper) end

    -- Core components (authentication, lock screen, notification daemon)
    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
    hl.exec_cmd("hypridle -c " .. HYPR_DIR .. "/hypridle.conf")
    -- Pausa hypridle en pantalla completa o con "Keep awake" y lo reinicia si cambia su config
    -- (tools/shellctl/src/idle.rs)
    hl.exec_cmd(SHELLCTL .. " idle --config " .. HYPR_DIR .. "/hypridle.conf")
    hl.exec_cmd("dbus-update-activation-environment --all")
    -- Push the environment into the systemd user manager and start the session.
    -- hyprland-session.target activates graphical-session.target, which lets
    -- xdg-desktop-portal start (its Requisite=). Without this, no app receives
    -- org.freedesktop.appearance/color-scheme and they don't follow the system theme.
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE && systemctl --user start hyprland-session.target")

    -- Audio
    hl.exec_cmd("easyeffects --hide-window --service-mode")

    -- Clipboard: history
    --hl.exec_cmd("wl-paste --watch cliphist store")
    hl.exec_cmd("wl-paste --type text --watch bash -c 'cliphist store && cliphist list | tail -n +101 | cliphist delete && " .. shellIpc .. " clipboard update'")
    hl.exec_cmd("wl-paste --type image --watch bash -c 'cliphist store && cliphist list | tail -n +101 | cliphist delete && " .. shellIpc .. " clipboard update'")

    -- Cursor (y el de las apps GTK, que leen gsettings: en un equipo nuevo quedaría en Adwaita)
    hl.exec_cmd("hyprctl setcursor " .. CURSOR_THEME .. " " .. CURSOR_SIZE)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme '" .. CURSOR_THEME .. "'; gsettings set org.gnome.desktop.interface cursor-size " .. CURSOR_SIZE)

    -- Plugins
    hl.exec_cmd("hyprpm reload -n")
end)
