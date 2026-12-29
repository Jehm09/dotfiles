# dotfiles

My Arch Linux desktop: **Hyprland** with my own **Quickshell** shell (bar, launcher, sidebar,
notifications, lock screen and a full Settings app), plus the scripts that install and maintain
the whole system.

- `shell/`: the desktop shell and the Hyprland config ([shell/README.md](shell/README.md))
- `shell/tools/shellctl`: a small Rust binary for the always-on work (workspaces, displays, idle, colors)
- `dots/`: app configs (kitty, fish, yazi, mpv, starship…)
- `packages/`: package lists, udev rules, systemd units and pacman hooks
- `setup` + `cmd/`: install and maintenance scripts

## Install

### 1. Arch from the live ISO

```bash
# as root
git clone https://github.com/Jehm09/dotfiles.git && cd dotfiles
./setup install
```

archinstall opens with the repo's configuration loaded. Set the **user account** (with sudo), the
**root password** and the target disk in its menu, then reboot.

### 2. First boot

```bash
./setup post            # pick the steps in a menu
./setup post --all      # everything, no prompts
```

It installs the desktop and app packages, the boot menu (Limine), the login screen (greetd), the
config links and fish as the login shell. Any step can be re-run alone:
`./setup post --only greeter`, `./setup post --skip apps,hwfix`.

### macOS

With [Homebrew](https://brew.sh) installed:

```bash
./setup mac --dry-run   # what would change
./setup mac             # tools, configs (kitty, fish, yazi, Zed, AeroSpace…) and fish as login shell
```

### Only the development tools (Arch or macOS)

```bash
./setup dev --dry-run   # what is missing
./setup dev
```

### Only the configs

On an Arch system that already has the packages:

```bash
./setup dotfiles --dry-run   # preview
./setup dotfiles             # link everything into ~/.config
```

## Keep it up to date

```bash
./setup update check    # what is stale, changes nothing
./setup update all      # system packages, packages/*.conf and links, in order
```

The shell can also update itself from Settings → Update.

## More

- [docs/setup.md](docs/setup.md): every `setup` step and subcommand (login screen, Limine, GRUB, services)
- [docs/secure-boot.md](docs/secure-boot.md): Secure Boot with dual boot
- [docs/peripherals.md](docs/peripherals.md): hardware fixes (keyboards, mice, controllers)
- [docs/calendar.md](docs/calendar.md): calendar accounts in the shell

## Credits

The shell started from [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland): its keybinds,
app choices and many ideas come from there. The UI is my own rewrite.
