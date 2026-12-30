# NECD OS install sheet (for IT)

> **Draft.** Written before the first install from the ISO. Steps marked ⚠ are unverified; correct them after the first real install.

**What this does:** erases one PC's disk and installs NECD OS from a USB drive. Staff data on that disk is **lost**. Allow about 30 minutes. The PC needs a wired network connection during install (the installer downloads the latest signed image).

## You need
- A USB drive of 16 GB or more (it will be erased).
- The NECD OS installer ISO from the admin: `necd-os-installer.iso` ⚠ (download location to be set).
- The target PC: UEFI, **TPM 2.0 turned on**, 4 GB RAM or more, 40 GB disk or more. Keep Secure Boot on ⚠ (it works in a test VM).
  - Check in Windows first: `tpm.msc` should say the TPM is ready for use, version 2.0, and `msinfo32` should say *BIOS Mode: UEFI*.
  - The TPM is often turned off in the PC's setup screen. Look for **TPM**, **PTT**, **fTPM** or **Security Device**.
- The clinic's password manager, to save the PC's recovery key.

## 1. Write the ISO to the USB drive
**From Windows**
1. Download **Rufus** (rufus.ie) and run it.
2. Choose the USB drive under *Device*, click **SELECT** and pick the ISO.
3. Click **START**. If asked, choose **Write in DD Image mode**, then confirm the erase.

**From Linux**
- **Easiest:** open **Fedora Media Writer** or **GNOME Disks → Restore Disk Image**, pick the ISO and the USB drive.
- **Command line** (replace `sdX` with the USB device from `lsblk`; the wrong device destroys that disk):
  ```
  sudo dd if=necd-os-installer.iso of=/dev/sdX bs=4M status=progress conv=fsync
  ```

## 2. Install
1. Plug the USB drive into the PC, power on and open the boot menu (usually **F12**, **F10**, **Esc** or **F9**). Pick the USB drive (UEFI entry).
2. In the installer: choose language and time zone, and **create the administrator account** with a strong password. Record it in the clinic's password manager.
3. Open **Installation Destination** and pick one disk:
   - Tick **Free up space by removing or shrinking existing partitions**. The installer doesn't remind you.
   - Leave **Encrypt my data** ticked and click **Done**.
   - A passphrase is already filled in. **Don't change it**, just click **Save Passphrase**. It is temporary; nobody needs it later.
   - Click **Delete all**, then **Reclaim space**. This removes Windows and everything on the disk.
4. Click **Begin Installation**, wait, then remove the USB drive and **Reboot**. The first boot finishes the setup and may take a few minutes. Keep it on the network.

## 3. First boot
1. Log in. Open **Konsole** (Terminal) and name the PC for its room:
   ```
   sudo hostnamectl set-hostname necd-<room>      # e.g. necd-front-desk
   hostnamectl                                     # check "Static hostname"
   ```
2. Confirm it is on the signed stable image:
   ```
   bootc status
   ```
   It should show `ghcr.io/northeast-childrens-dentistry/necdos:stable`.
3. **Save the recovery key. Don't skip this:** without it, a hardware fault can lock everyone out of the disk for good.
   ```
   ujust disk-recovery-key
   ```
   Save the key in the clinic's password manager under the PC's name, then type `saved`. This also ties the disk to this PC's Secure Boot settings, so change any setup-screen settings before this step.
4. Restart once and check that the PC reaches the login screen without asking for a key.
5. Check the network and open Chrome. Then create each staff user (**System Settings → Users**).

## After install
- **Updates are automatic.** They are downloaded during the day and applied by a reboot at 02:00 only when nobody is logged in. Nothing to do.
- **If an update breaks something:** `sudo bootc rollback`, then reboot. Staff do not roll back; they call IT.
- **Don't** `dnf install` or edit `/usr`. Changes vanish on the next update. Ask the admin to add apps to the image.
- **Start over with a fresh setup:** `ujust powerwash` (admin only). It does **not** erase the disk: old files can still be read from it.
- **The disk is encrypted** and unlocks by itself on this PC, so nightly updates can still restart it. A disk taken out of the PC can't be read.
- **Before a PC changes hands** (sold, given away, moved to another person): reinstall from the USB drive. Don't rely on `powerwash`.

## If it doesn't go well
- **"NECD OS cannot be installed on this PC yet":** the TPM is off or the PC is in Legacy/BIOS mode. The screen says which setting to change. If the PC has no TPM 2.0, stop and tell the admin.
- **The installer stops with "Start the installer again":** follow the sentence on the screen. The old data on the disk is already gone at that point.
- **The PC asks for a recovery key at startup:** this can happen after a firmware update, a change in the setup screen or a new motherboard. Type the key from the password manager, dashes included. Then log in and run `ujust disk-recovery-key`, which makes a new key and turns automatic unlock back on. If nothing on the PC was changed on purpose, tell the admin first.
- **Won't boot from the USB drive:** try another USB port, re-write the drive, or turn Secure Boot off in firmware and tell the admin ⚠.
- **Installer can't download the image:** check the cable and that `ghcr.io` is reachable.
- Otherwise note the screen and error, and contact the admin.
