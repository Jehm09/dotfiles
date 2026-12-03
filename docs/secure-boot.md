# Secure Boot

Set up on 2026-12-03 so Windows reports Secure Boot "On" (Epic's anti-cheat
asks for Secure Boot + TPM 2.0) while Arch keeps booting through GRUB.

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
  after the upgrade, runs `sbctl sign-all` once if anything is unsigned, and
  **does not power off or reboot** if something is still unsigned. Settings →
  Update shows the unsigned files.
- `setup grub status` and `setup update check` list what is signed.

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

archinstall installs GRUB without these flags and unsigned. Install with
Secure Boot **off**, then repeat the setup: `sbctl create-keys`, `setup grub
reinstall`, clear the keys in the BIOS (Setup Mode), `sbctl enroll-keys -m`,
and turn Secure Boot on. The private keys live only in `/var/lib/sbctl/keys`.
Keep an encrypted copy off this machine if you want to sign from a live USB.

## Plan B (only if an anti-cheat rejects self-signed keys)

Restore the factory keys in the BIOS, then boot Linux with `shim-signed` (AUR)
+ MOK. No reinstall needed.
