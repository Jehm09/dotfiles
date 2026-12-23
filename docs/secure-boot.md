# Secure Boot

Set up on 2026-12-03 so Windows reports Secure Boot "On" (Epic's anti-cheat
asks for Secure Boot + TPM 2.0) while Arch keeps booting through GRUB.
Since 2026-12-23 the boot manager is moving to Limine (`setup limine`), with
GRUB kept as a backup until `setup limine finalize` — see [Limine](#limine).

## How it is built

- ASUS ROG board, UEFI, dual boot: Arch (`linux-zen`, GRUB) + Windows.
- Own keys made with `sbctl` **plus** Microsoft's (`sbctl enroll-keys -m`).
  Without Microsoft's, neither Windows nor the NVIDIA GPU firmware (option ROM)
  boots.
- No shim, no MOK: GRUB is built with `--disable-shim-lock` and signed directly
  with the sbctl key.
- Linux ESP = `/boot`. Windows has its own ESPs on other disks, which are never
  touched.
- Files the firmware checks, all signed and registered in sbctl's database:
  `/boot/EFI/GRUB/grubx64.efi`, `/boot/EFI/BOOT/BOOTX64.EFI` (the fallback
  the firmware boots when it loses the GRUB entry) and `/boot/vmlinuz-*`.
  `grub.cfg`, `custom.cfg` and the initramfs are not verified.
  With Limine: `/boot/EFI/limine/BOOTX64.EFI` and the UKIs
  `/boot/EFI/Linux/arch-*.efi` (kernel + initramfs + Arch logo in one file).
- DKMS modules (nvidia, vboxdrv, mt7925) load as usual: the kernel does not
  require signed modules (`lockdown=none`, `sig_enforce=N`). Leave them alone.
- Windows' GRUB entry comes from `/etc/grub.d/40_custom` (os-prober is off).

## Rules — or Linux stops booting

- **Never run a bare `grub-install`.** Use `setup grub reinstall`, which runs:

  ```
  sudo grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GRUB --modules=tpm --disable-shim-lock
  ```

  then copies it over the fallback `BOOTX64.EFI`, runs `grub-mkconfig`, and
  signs and verifies everything. Without `--disable-shim-lock` GRUB demands
  shim; unsigned, the firmware refuses it.
- pacman **never** runs `grub-install` when the `grub` package is upgraded
  (a pacman hook from this repo reminds you). You only need it if an Arch news
  item asks for it, to repair the boot, or after changing disks or the ESP.
- A new kernel is signed by sbctl's pacman hook (and its mkinitcpio post hook).
  `grub-mkconfig` needs no re-signing.
- Any new `.efi` or kernel added to the boot chain: `sudo sbctl sign -s <path>`.
- Before rebooting after touching the boot chain: `sudo sbctl verify`, or
  `setup grub status` (no sudo needed), and everything must be signed.
- Do not use `mokutil` or shim.

What the repo checks for you:

- `setup update system --then poweroff|reboot|windows` checks the files above
  after the upgrade, and with Limine also that each limine.conf matches the hash
  enrolled in its binary. It runs `sbctl sign-all` and `limine-refresh` once if
  anything is wrong, and **does not power off or reboot** if something still
  is. Settings → Update shows what is wrong.
- `setup grub status` and `setup update check` list what is signed.

## Limine

- `setup limine install` builds a UKI per kernel, writes
  `/boot/EFI/limine/limine.conf`, **enrolls its BLAKE2B hash** in Limine's
  `BOOTX64.EFI` (`limine enroll-config`) and signs that binary. Under Secure
  Boot Limine compares limine.conf with the enrolled hash on every boot: **a
  hand edit to limine.conf stops the boot.** Change it only with
  `setup limine apply` (or `console`), which re-enrolls and re-signs.
- The kernel parameters live in `/etc/kernel/cmdline` and go in limine.conf,
  not in the UKI (`--no-cmdline`): that is what lets the console entry boot the
  same UKI with `systemd.unit=multi-user.target`. limine.conf is covered by the
  enrolled hash, so the parameters are just as protected.
- Upgrading the `limine` package: its hook (`/etc/pacman.d/hooks/99-limine.hook`
  → `/usr/local/sbin/limine-refresh`) copies the new binary to the ESP,
  enrolls and signs it. A new kernel: mkinitcpio rebuilds the UKI and sbctl's
  post hook signs it.
- Windows is chainloaded from its own ESP by partition GUID; the firmware
  checks Microsoft's signature (hence `sbctl enroll-keys -m`).
- `setup limine status`: which loader booted, whether each limine.conf matches
  its enrolled hash, the UKIs and their signatures.
- If Limine panics with a hash mismatch: boot GRUB (F8 at the ASUS logo) while
  it is still installed, then `sudo limine-refresh`. After `finalize`: Secure
  Boot off (Other OS, below), boot, `sudo limine-refresh`, Secure Boot on.

## BIOS (ASUS: Boot → Secure Boot)

- OS Type = **Windows UEFI mode** → Secure Boot on. **Other OS** → off.
- Secure Boot Mode must stay **Custom**. Never "Standard", "Restore factory
  keys" or "Install default keys": they reinstall the factory keys, wipe the
  sbctl ones, and Linux no longer boots.
- After a BIOS update, check the mode is still Custom and the keys are still
  enrolled (`sudo sbctl status`).

## Recovery if Linux does not boot because of signatures

1. BIOS → OS Type = **Other OS** → F10 (the keys are kept).
2. Boot Linux → `sudo sbctl sign-all` → `sudo sbctl verify`.
3. `systemctl reboot --firmware-setup` → OS Type = **Windows UEFI mode**.

Windows boots the whole time (F8 → Windows Boot Manager).

If GRUB itself complains about shim or does not load the kernel, it was
installed without `--disable-shim-lock`: with Secure Boot off, run
`setup grub reinstall`.

## Checking it

- Linux: `sudo sbctl status` → Setup Mode: Disabled, Secure Boot: Enabled,
  Vendor Keys: microsoft.
- Windows: `msinfo32` → "Secure Boot State: On", or `Confirm-SecureBootUEFI`
  in an admin PowerShell → `True`.

## Fresh install

archinstall installs Limine (`user_configuration.json`), unsigned. Install
with Secure Boot **off**; `setup post` (step `boot`) writes its config and enrolls the
config. Then: `sbctl create-keys`, `sudo limine-refresh` (signs Limine) and
`sudo mkinitcpio -P` (signs the UKIs), clear the keys in the BIOS (Setup Mode),
`sbctl enroll-keys -m`, and turn Secure Boot on. The private keys live only in `/var/lib/sbctl/keys`.
Keep an encrypted copy off this machine if you want to sign from a live USB.

## Plan B (only if an anti-cheat rejects self-signed keys)

Restore the factory keys in the BIOS, then boot Linux with `shim-signed` (AUR)
+ MOK. No reinstall needed.
