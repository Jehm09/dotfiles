# dotfiles

Personal dotfiles for Arch Linux with **Hyprland + Quickshell** as the desktop.

## How the Hyprland side works — read this first

The Hyprland/Quickshell interface is my own shell, in [`shell/`](shell/README.md):
bar, launcher, sidebar, Settings, lock screen, notifications and the Hyprland
config (`shell/hypr/`). It started from
[end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) (illogical-impulse)
and keeps its keybinds, apps and helper scripts, but the UI is rebuilt from
scratch.

- `setup dotfiles` links `~/.config/quickshell/shell` → `shell/` and every entry
  of `shell/hypr/` into `~/.config/hypr`, which stays a real directory for the
  files each machine writes (`monitors.lua`, `workspaces.lua`, `keyboard.lua`).
- `shell/tools/shellctl` (Rust) does the always-on work — workspaces, displays,
  idle, colours — and `setup dotfiles` builds it.
- The old end-4-based shell is kept in `backup/` (gitignored) in case it is
  ever needed again.
- The login screen (greetd) is sysc-greet or the shell's own lock screen
  (`shell/greeter.qml`), chosen in Settings → Lock screen → Login screen.

## Quick install

### 1. From the Arch live ISO

```bash
# As root
git clone <repo> dotfiles && cd dotfiles
./setup install
# Reboot when done
```

archinstall opens with the repo's configuration loaded. The user account and the
passwords are not in the repo: set **User account** (with sudo) and **Root
password** in its menu every time, and check the target disk.

### 2. Post-install (first boot)

`setup install` is the only one-off: it runs archinstall from the live ISO and
never runs again. **Everything else is `setup post`, and it can be run whole, a
step at a time, or re-run whenever you like.**

```bash
./setup post                      # pick steps in a menu
./setup post --all                # everything, no prompts
./setup post --only greeter       # just the login screen
./setup post --skip apps,hwfix    # everything but those two
```

Step names for `--only` / `--skip`: `multilib`, `aur`, `desktop`, `apps`,
`greeter`, `hooks`, `dotfiles`, `shell`, `hwfix`. An unknown name is an error
listing the valid ones, not a silent no-op.

Without `--all`, `--only` or `--skip` it asks: AUR helper, then a checklist of
the steps.

```
┌──────── Post-install — hyprland ───────────────────────────┐
│  Space toggles · Tab to the buttons · Enter confirms       │
│  Listed in the order they run; each assumes the ones above.│
│                                                            │
│   [*] multilib  1. base     [multilib] repo — Steam, 32-bit│
│   [ ] aur       2. base     paru/yay — steps below use it  │
│   [*] desktop   3. desktop  graphical stack — Hyprland     │
│   [*] apps      4. apps     browsers, editors, games       │
│   [*] greeter   5. login    greetd + sysc-greet            │
│   [*] hooks     6. system   pacman hooks from hooks/enabled│
│   [*] dotfiles  7. config   ~/.config — kitty, fish, …     │
│   [*] shell     8. config   fish as the login shell        │
│   [*] hwfix     9. hardware udev rules + Logitech fix      │
│                                                            │
│              <Ok>              <Cancel>                    │
└────────────────────────────────────────────────────────────┘
```

The numbering is the dependency order: each step assumes the ones above it are
done. Unchecking one is fine — it just means you have that handled some other
way.

**The AUR step adapts.** With a helper already installed it starts unchecked
(nothing to do) and that helper is what the package steps use. With none, it is
forced on, you pick `yay` (default), `paru` or `both`, and unticking it is
refused while any package step is still selected — otherwise steps 3 and below
would fail one at a time. `--aur-helper=` sets it non-interactively.

whiptail ships with `libnewt`, already present on any Arch system, and is themed
dark through `NEWT_COLORS` in `cmd/lib/utils.sh`. When it is missing or stdin is
a pipe, every menu falls back to a plain prompt, so nothing can wedge an
automated run.

`--hyprland` is still accepted (it used to pick between Hyprland and KDE) but does
nothing: Hyprland is the only desktop.

| Step | What it does |
|---|---|
| `multilib` | Enables `[multilib]` for Steam and 32-bit apps |
| `aur` | Installs yay, paru or both — steps 3+ install through it |
| `desktop` | `deps-hyprland.conf` + `deps-quickshell.conf` and the Python venv |
| `apps` | `packages/apps.conf` (official + AUR) |
| `greeter` | greetd + sysc-greet (Hyprland) |
| `hooks` | Hooks from `packages/hooks/enabled/` |
| `dotfiles` | Symlinks into `~/.config` |
| `shell` | Sets fish as the login shell |
| `hwfix` | udev rules from `packages/udev/`, Logitech mouse blacklist + initramfs rebuild |

### Dotfiles only

```bash
./setup dotfiles                # dots/common + dots/hyprland + the shell
./setup dotfiles --dry-run      # preview changes without applying them
./setup dotfiles --unlink       # remove symlinks and restore backups
```

#### Profiles

| Profile | Contents | Managed by |
|---|---|---|
| `dots/common/` | kitty, fish, yazi, mpv, fastfetch, starship, fontconfig, darklyrc, MangoHud, browser/editor flags | symlink |
| `dots/hyprland/` | our own additions only: `settings/`, the systemd target, `auto-Hypr.fish` | symlink |
| `shell/` | the shell itself — Quickshell config, `hypr/`, `matugen/`, scripts, `shellctl` | symlinked as `~/.config/quickshell/shell` and `~/.config/hypr/*` |

`common` holds what is not tied to the compositor; `hyprland` what is.


#### Merged directories

Four directories under `~/.config` are kept as **real directories** with their
contents symlinked file by file, rather than being symlinked whole:

| Directory | Why |
|---|---|
| `systemd/user` | holds runtime `*.target.wants/` for enabled user services |
| `xdg-desktop-portal` | `hyprland-portals.conf` comes from `dots/hyprland`, but other `*-portals.conf` can land here; a directory symlink would write them inside the profile |
| `fish` | split across profiles — `config.fish`, `functions/`, `conf.d/`, `completions/` in `common`, `auto-Hypr.fish` in `hyprland`. As a plain entry the second profile would hide the first |
| `fuzzel` | matugen writes `fuzzel_theme.ini` next to `fuzzel.ini`; it must not land in the repo |

## Login screen

greetd + [sysc-greet](https://github.com/Nomadcxx/sysc-greet) (Hyprland
variant): the greeter runs under its own Hyprland, the same compositor as the
session. Packages in `deps-greeter-greetd.conf`; `setup post` step 5 installs and
enables it.

```bash
setup greeter status    # is it active, and what would break
setup greeter check     # validate everything without changing a thing
setup greeter greetd    # install, configure and enable it
setup greeter apply     # re-apply its config (after a monitor layout change)
```

`setup greeter greetd` adds the GRUB console entry first (`setup grub rescue`),
so a greeter that fails to start cannot lock you out. If it does: pick
**Arch Linux (console / TTY)** at the boot menu, log in on the TTY, and run
`setup greeter check`.

**Which monitor.** By default the greeter follows the session's monitor order
(`display.order` in quickshell's config; the Hyprland display scripts keep
`/etc/greetd/greeter-output` in sync). To pin it on a given machine:

```bash
GREETER_OUTPUT=DP-5 setup greeter apply
```

Connector names are saved as the monitor's EDID description, because the names
move when a driver update renumbers them. Several monitors, most wanted first,
go separated by `;`. The setting is written to `local.conf` at the repo root
(gitignored — it describes one machine; see
[local.conf.example](local.conf.example)), so a later plain
`setup greeter apply` keeps it; `GREETER_OUTPUT= setup greeter apply` removes it.

**seatd must stay disabled.** libseat prefers seatd when its socket exists and
does not fall back to logind when it cannot read it; the greeter runs as
`greeter`, which is not in the `seat` group, so it dies on EGL with
`Permission denied`. `setup greeter check` flags it.

### What `setup post` cannot get right on a fresh machine

`~/.config/hypr/monitors.lua` does not exist yet: it is written once you set the
display layout in the session, and it is in `local.ignore` so it never ships with
the repo. Until then the greeter lands on the first enabled output. Set up the
displays, then re-run `setup greeter apply`; `setup post` says so when the file
is missing.

### Configuration files

| File | What it sets |
|---|---|
| `/etc/greetd/config.toml` | the greetd session command |
| `/etc/greetd/hyprland-greeter-config.lua` | the greeter's Hyprland config (`shell/scripts/greeter/`) |
| `/etc/greetd/greeter-output` | the monitors it prefers |

## Boot menu: Limine

```bash
setup limine install    # set it up (GRUB stays as a backup); shows everything and asks
setup limine status     # which loader booted, enrolled hash, UKIs, signatures
setup limine apply      # regenerate limine.conf after editing /etc/kernel/cmdline
setup limine console    # boot text at the main monitor's resolution (as 'setup grub console')
setup limine finalize   # once Limine has booted fine: remove GRUB
```

A plain menu, like systemd-boot: grey on black, no title, with **Arch Linux**,
**Arch Linux (console / TTY)** and **Windows** (chainloaded from its own ESP
on another disk). `S` opens the firmware setup (not shown on screen). Each kernel boots as a UKI with the Arch logo as splash, like
the laptop. Under Secure Boot limine.conf is checked against a hash enrolled in
Limine itself, so never edit it by hand — see `docs/secure-boot.md`.
archinstall installs Limine from the start (`user_configuration.json`), and
`setup post` (step `boot`) adds these entries.

## Boot menu rescue entry (GRUB)

```bash
setup grub rescue    # add it
setup grub status    # show what is installed (and whether the boot files are signed)
setup grub remove    # delete it
```

Adds **Arch Linux (console / TTY)** to the GRUB menu — the same entry as the
normal one plus `systemd.unit=multi-user.target`, and without `quiet` and
`loglevel=3` so failures are visible. It boots the full system minus the
graphical session, which is the way back in when a greeter or compositor breaks.

```bash
setup grub console   # boot/shutdown text at the main monitor's resolution
```

The boot console is one framebuffer cloned to every output, as big as the
biggest one: with a 4K TV plugged in, 1440p monitors show only its top-left
corner. This adds `video=<output>:<main resolution>@60` for each bigger output
(the main monitor is the first one in `/etc/greetd/greeter-output`). Only the
console changes; Hyprland still sets its own modes. It also drops `quiet`, so
boot and shutdown list systemd's `[ OK ]` steps instead of a black screen
(`loglevel=3` stays). `setup greeter apply` runs it too.

It is written to `/boot/grub/custom.cfg`, not `/etc/grub.d/40_custom`, because
Arch's `41_custom` already makes `grub.cfg` source that file at boot. So the entry
needs no `grub-mkconfig` run to appear, and survives every future one —
`grub-mkconfig` only rewrites `grub.cfg` and never touches `custom.cfg`.

The entry is cloned from the real `Arch Linux` entry rather than written from
scratch, which keeps the root UUID, the ESP search line, the kernel and initrd
paths and any microcode images correct on any machine, with nothing hardcoded to
drift.

## What starts at boot

Only the essentials start automatically: Hyprland, quickshell, network and
audio. User apps are opened by hand when they are needed. `setup` never
enables the services below: a fresh install already matches, apart from the
manual steps noted here.

| Service | State | Why |
|---|---|---|
| `NetworkManager`, `bluetooth`, `greetd`, `earlyoom`, `rtkit-daemon`, `power-profiles-daemon`, `lm_sensors` | enabled | System basics (`greetd` is enabled by `setup greeter`). |
| `docker.socket` | enabled (manual) | On-demand start: Docker runs the first time it is used. `docker.service` stays disabled. Docker is installed by hand, so after installing it run `sudo systemctl enable docker.socket`. |
| `proton.VPN.service` | disabled | The Proton VPN app starts its daemon through D-Bus when it opens. |
| `tailscaled` | enabled, on purpose | Joe's decision: the connection is controlled with `tailscale up` / `tailscale down`, with no extra `systemctl` step. |

`~/.config/autostart/` stays empty. **MEGAsync** adds itself on install: in
MEGAsync, turn off *Preferences → Start automatically*, or delete
`~/.config/autostart/megasync.desktop`. Leftovers of the old Plasma install
(`plasma-desktop`, `powerdevil`, `plasma-nm`, the Plasma applets…), `lutris`
and `unified-remote-server` were removed on 2026-12-05.

Of KDE, two packages are kept:
- `plasma-integration`, the Qt platform theme behind `QT_QPA_PLATFORMTHEME=kde`.
  Without it, Qt apps and quickshell lose the palette and the icons.
- `xdg-desktop-portal-kde`, the Dolphin-like "Open/Save file" dialog.

`xdg-desktop-portal-kde` pulls `plasma-workspace` (and `kwin`) back in as
dependencies. That only costs disk: nothing of Plasma starts outside a Plasma
session, and the portal starts through D-Bus when an app asks for a file. The
shell does not use `plasma-workspace`: `plasma-apply-colorscheme` is replaced
by `scripts/colors/kde/bin/plasma-apply-colorscheme`.

## Secure Boot

This machine boots Arch with Secure Boot on, using its own `sbctl` keys plus
Microsoft's (dual boot with Windows), GRUB built with `--disable-shim-lock`
and no shim. The rules that keep it booting, the BIOS settings and the
recovery steps are in [docs/secure-boot.md](docs/secure-boot.md). In short:

- never run a bare `grub-install` — use `setup grub reinstall`;
- `setup update system --then poweroff|reboot|windows` does not power off if
  GRUB or the kernel are left unsigned, and Settings → Update shows them;
- `setup grub status` and `setup update check` list what is signed.

## Calendar accounts

The shell shows the events of the calendars configured in Evolution (Google
accounts, calendar only), read-only. They appear in the sidebar
calendar, in the bar clock popup and in a calendar window of the shell's own,
with a notification before each event. Evolution handles the sign-in, so no
developer credentials are needed. Details in [docs/calendar.md](docs/calendar.md).

## Command reference

```
./setup                  Menu: post → tools → install
./setup install          Install Arch from the live ISO  (root)
./setup post             Interactive post-install setup
./setup post --all       Post-install without prompting
./setup post --only greeter      Just one step
./setup post --skip apps,hwfix   All but those
./setup dotfiles         Link ~/.config
./setup greeter status   Whether the login screen is active, and what would break
./setup greeter greetd   Install and enable the login screen
./setup greeter apply    Re-apply its config
./setup grub rescue      Add the console entry to the boot menu
./setup grub reinstall   grub-install with the Secure Boot flags, signed and verified
./setup grub console     Boot text at the main monitor's resolution
./setup limine install   Limine boot menu: Arch, console, Windows, Secure Boot; GRUB as backup
./setup limine finalize  Remove GRUB once Limine boots fine
./setup update check     What is stale, changes nothing
./setup update all       System, packages and links, in order
./setup --help           Show help
```

## Structure

```
dotfiles/
├── setup                    Main entry point
├── docs/
│   ├── peripherals.md       Hardware needing a Linux-side change (keyboards, mice, controllers)
│   ├── udev/                Hand-installed udev rules, one per device that needs one
│   └── via/                 VIA keyboard definitions and a raw HID probe
├── cmd/
│   ├── lib/
│   │   ├── utils.sh         Shared functions (colors, sudo keepalive, etc.)
│   │   ├── symlink.sh       Dotfiles symlink manager
│   │   ├── greeter.sh       Login screen — greetd + sysc-greet
│   │   └── grub.sh          Boot menu console entry
│   └── arch/
│       ├── install.sh       Arch installer via archinstall
│       ├── post-install.sh  Post-install setup
│       └── archinstall/
│           └── user_configuration.json   archinstall config (kernel, locale, mirrors...)
├── dots/
│   ├── common/.config/      Compositor-agnostic app configs — symlinked
│   └── hyprland/.config/    Our own Hyprland-side additions only (settings/, systemd/, fish/)
├── shell/                   The desktop shell (Quickshell + Hyprland config) — see shell/README.md
├── backup/                  The old end-4-based shell, gitignored, only to go back to it
└── packages/
    ├── apps.conf            User apps — official repos + an AUR-only section
    ├── deps-hyprland.conf   Hyprland WM + Wayland session tools
    ├── deps-quickshell.conf Quickshell runtime + widget backends
    ├── deps-greeter-greetd.conf  greetd + sysc-greet (Hyprland)
    ├── requirements.txt     Python venv for the shell's helper scripts
    ├── modprobe/            Kernel module config installed to /etc/modprobe.d/
    └── hooks/
        ├── enabled/         Active pacman hooks
        └── disabled/        Inactive hooks
```

## What each script does

`setup` is a thin dispatcher: it resolves `REPO_ROOT`, sources
`cmd/lib/utils.sh` and hands off. All the work is in `cmd/`.

### `cmd/lib/utils.sh`
Sourced by everything else. Colour helpers (`info` / `success` / `warn` /
`error` / `step`), `parse_packages` (strips comments from a `.conf`),
`multilib_enable`, `sudo_keepalive` / `sudo_stop_keepalive`, and `prevent_root`.

Also the menu helpers: `has_menu`, `menu_checklist`, `menu_radiolist`,
`menu_confirm`, plus the `NEWT_COLORS` dark theme. They wrap whiptail, which
ships in `libnewt` and works on a bare TTY — where `setup post` runs after the
very first boot. `has_menu` is false when whiptail is missing or stdin is not a
terminal, and every caller falls back to a plain prompt, so no menu can wedge an
automated run.

whiptail's stock palette is the old Red Hat installer look — light grey on blue,
glaring next to a dark terminal. The theme sets the window background to black
and leaves the root pane empty (`root=,`) so it inherits your terminal's own
background instead of painting over it.

### `cmd/arch/install.sh` — `setup install`
Runs as root from the live ISO. Logs everything to `arch-install.log`.

1. **Validate** — refuses to start unless both archinstall JSONs and `apps.conf` exist.
2. **Inject packages** — awk reads `apps.conf` and stops at the `# AUR only`
   marker; a Python heredoc merges those names into `user_configuration.json`,
   deduplicated. Packages below the marker are skipped because archinstall
   installs with pacman and cannot build from the AUR.
3. **archinstall** — runs it with the merged config and the credentials file.

The live ISO is deliberately not updated first: that desyncs it from the mirror
snapshot archinstall then installs from.

### `cmd/arch/post-install.sh` — `setup post`
Runs as your user after the first boot, and **is the only thing you ever need to
re-run** — `setup install` is one-off, everything else lives here. Steps are
named and independently selectable with `--only` / `--skip`; without either you
get a whiptail checklist.

| # | Step | What it does |
|---|---|---|
| 1 | Multilib | Uncomments `[multilib]` in `pacman.conf`, then `pacman -Sy` |
| 2 | AUR helper | Installs paru (or yay) by cloning and `makepkg -si` |
| 3 | Desktop packages | `deps-hyprland.conf` + `deps-quickshell.conf` |
| 3b | Python venv | Builds the venv for the shell's helper scripts from `requirements.txt` |
| 4 | Apps | Everything in `apps.conf`, AUR included, through paru/yay |
| 5 | Login screen | Hands over to `cmd/lib/greeter.sh`: installs the packages, writes the config, adds the GRUB console entry, switches `display-manager.service` |
| 6 | Pacman hooks | Copies `packages/hooks/enabled/*.hook` to `/etc/pacman.d/hooks` (currently empty; move one out of `disabled/` to activate it) |
| 7 | Dotfiles | Calls `symlink.sh` |
| 8 | Shell | `chsh` to fish |
| 9 | Hardware fixes | Logitech module blacklist to `/etc/modprobe.d/`, rebuilds initramfs — what it is for and when to drop it: [docs/peripherals.md](docs/peripherals.md) |

sudo is asked for once, after the flags are parsed, and kept alive for the rest
of the run — so `--help` never prompts.

### `cmd/lib/symlink.sh` — `setup dotfiles`
Builds `~/.config` out of two sources.

1. **Profiles** — `dots/common` + `dots/hyprland`.
2. **Repair leftovers** — any `MERGE_DIRS` entry (or `~/.config/quickshell`) that
   is a stale directory symlink gets turned back into a real directory. `mkdir -p`
   succeeds silently on a symlink-to-directory, so without this every file below
   would be written *into* the repo.
3. **Link the repo entries** — one symlink per entry, skipping the `MERGE_DIRS`
   tops.
4. **Link the merge directories** — `systemd/user`, `xdg-desktop-portal`,
   `fish` and `fuzzel` stay real directories, linked file by file.
5. **Drop the old shell's links** — anything still pointing into end-4's clone
   is removed; a `~/.config/hypr` link becomes a real directory that keeps the
   machine files.
6. **Link the shell** — `shell/hypr/*` into `~/.config/hypr`,
   `~/.config/quickshell/shell` → `shell/`, then `cargo build` of `shellctl`.

Anything real it replaces is moved to `~/.config/backup/<name>.<timestamp>`.
`--dry-run` prints the plan; `--unlink` removes the links and restores the most
recent backup of each.

### `cmd/lib/greeter.sh` — `setup greeter <sub>`
The login screen. `greetd` installs the package list, writes the config, ensures
the GRUB console entry exists and points `display-manager.service` at greetd;
`apply` re-runs the config, `check` and `status` report what would break. It all
lives here rather than in `post-install.sh`, so the same code serves a later
re-run.

### `cmd/lib/grub.sh` — `setup grub <sub>`
Clones the real `Arch Linux` entry from `grub.cfg` into `/boot/grub/custom.cfg`
with `systemd.unit=multi-user.target` added and `quiet`/`loglevel` removed.
Cloning rather than templating keeps every machine-specific value correct;
`custom.cfg` rather than `40_custom` means no `grub-mkconfig` run is needed and
future ones cannot wipe it. `reinstall` is the only way this repo runs
`grub-install`: fixed Secure Boot flags, the fallback `EFI/BOOT/BOOTX64.EFI`
refreshed, everything signed with `sbctl` and checked before it says "safe to
reboot".

## Adding an app config

Drop its folder into the profile it belongs to and re-run `setup dotfiles`. Use
`common/` unless the config only makes sense under Hyprland:

```bash
mkdir -p dots/common/.config/nvim
# copy or create your config files in dots/common/.config/nvim/
./setup dotfiles
```

If the same directory name exists in both `common` and `hyprland`, add it to
`MERGE_DIRS` in [cmd/lib/symlink.sh](cmd/lib/symlink.sh) — otherwise the second
profile's symlink replaces the first's and one of the two configs disappears.

## Adding packages

Everything the user installs lives in `packages/apps.conf`. Packages above the
`# AUR only` marker are injected into the archinstall config by `setup install`;
everything in the file is installed by `setup post`, which uses paru/yay and so
handles official repos and the AUR transparently.

### Desktop dependencies

Desktop deps are declared as plain packages so they update normally with
`paru -Syu`. `setup post` installs them through `parse_packages()`
([cmd/lib/utils.sh](cmd/lib/utils.sh)); to do it by hand, strip the comments
first — `paru -S -` reads stdin verbatim and would try to install them:

```bash
for f in deps-hyprland deps-quickshell deps-greeter-greetd; do
    paru -S --needed $(awk '!/^[[:space:]]*#/ && NF {print $1}' "packages/$f.conf")
done
```

In fish, use `(...)` instead of `$(...)`.

quickshell comes from the official repos (`extra`), which rebuild it together
with Qt, so a `qt6-base` upgrade does not break it.

The Python venv the shell's colour, thumbnail and region scripts depend on is
built by `setup post` from `packages/requirements.txt` into
`~/.local/state/quickshell/.venv`.

## Peripherals

Hardware that needs something done on the Linux side before it behaves.
`setup post` (step 9, `hwfix`) and `setup update` install every fix: the udev
rules in [packages/udev/](packages/udev/) and the Logitech blacklist in
[packages/modprobe/](packages/modprobe/). Each rule matches only its own
hardware, so on a machine without it the rule does nothing.

[docs/peripherals.md](docs/peripherals.md) explains each one, how to check it,
and when to remove it:

| Problem | Fix |
|---|---|
| VIA/Vial cannot reach a programmable keyboard | hidraw access rule — and the filename trap that makes it silently do nothing |
| Logitech scroll wheel goes analog after a kernel update | `hid_logitech_hidpp` blacklist, and when to drop it again |
| DualSense touchpad drags the desktop cursor | `LIBINPUT_IGNORE_DEVICE` rule, one line per transport |
| ASUS X870E freezes when the USB4 controller wakes up | keep the ASM4242 out of runtime power management |

## Credits

The shell started from **[dots-hyprland by end-4](https://github.com/end-4/dots-hyprland)**
(illogical-impulse): its keybinds, app choices, helper scripts and many ideas
come from there. The current UI is my own rewrite on top of that base.
