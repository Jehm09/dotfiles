-- Apps y valores que usan los demás archivos (se cargan primero)

-- Llamadas al shell por IPC (qs -p <shell> ipc call <target> <función>)
shellIpc = "qs -p " .. SHELL_DIR .. " ipc call"

-- Apps
-- PULL REQUESTS ADDING MORE WILL NOT BE ACCEPTED, CONFIG FOR YOURSELF
terminal = SHELL_DIR .. "/scripts/apps/launch_first_available.sh 'kitty -1' 'foot' \'alacritty' 'wezterm' 'konsole' 'kgx' 'uxterm' 'xterm'"
fileManager = SHELL_DIR .. "/scripts/apps/launch_first_available.sh 'dolphin' 'nautilus' 'nemo' 'thunar' 'kitty -1 fish -c yazi'"
-- Browser order/flags live in launch_browser.sh (single source of truth).
browser = SHELL_DIR .. "/scripts/apps/launch_browser.sh"
browserIncognito = browser .. " --incognito"
codeEditor = SHELL_DIR .. "/scripts/apps/launch_first_available.sh 'zeditor' 'zed' 'zedit' 'windsurf' 'antigravity' 'code' 'codium' 'cursor' 'kate' 'gnome-text-editor' 'emacs' 'command -v nvim && kitty -1 nvim' 'command -v micro && kitty -1 micro'"
officeSoftware = SHELL_DIR .. "/scripts/apps/launch_first_available.sh 'wps' 'onlyoffice-desktopeditors' 'libreoffice'"
textEditor = SHELL_DIR .. "/scripts/apps/launch_first_available.sh 'kate' 'gnome-text-editor' 'emacs'"
volumeMixer = SHELL_DIR .. "/scripts/apps/launch_first_available.sh 'pavucontrol-qt' 'pavucontrol'"
-- Settings del shell: una sola ventana (si está en otro workspace la trae al actual)
settingsApp = shellIpc .. " settings toggle"
taskManager = SHELL_DIR .. "/scripts/apps/launch_first_available.sh 'command -v btop && kitty -1 fish -c btop' 'gnome-system-monitor' 'plasma-systemmonitor --page-name Processes'"

workspaceGroupSize = 10
