# NECD OS

An Aurora-based workstation image for Northeast Children’s Dentistry and a precursor to CarestackOS.

**Status: pilot build.** The image builds on Aurora stable, is signed, and includes the NECD app set (CareStack window, Chrome defaults, shortcuts) and the fonts recipe. Automatic stable promotion and overnight updates ([#4](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/4)) are not active yet, and it has not been validated for practice rollout.

[Project board](https://github.com/orgs/Northeast-Childrens-Dentistry/projects/2) · [Implementation issues](https://github.com/Northeast-Childrens-Dentistry/necdos/issues)

## Architecture and updates

Keep a small customization layer on Aurora stable using the Universal Blue image template. No full Aurora fork or routine upstream source merges. Standard and, if needed for reversible personal tooling, DX variants share the same NECD layer.

### How updates reach the clinic

| Tag | What it is | Who uses it |
| --- | --- | --- |
| `stable` | Last image that passed every check | Clinic PCs |
| `stable-<YYYYMMDD>` | Each promoted stable | Rollback points |
| `testing-*` | A `main` build before checks finish | Nobody |
| `candidate-*` | Feature work dispatched from a branch | Admin testing (VM, USB) |

- The Aurora base is pinned by digest in `Containerfile`. Renovate proposes a new digest 5 days after Aurora publishes it and merges it if the PR build passes.
- Every push to `main` builds `testing`, signs it, verifies the signature, boot-tests it in a VM, then retags the same digest as `stable`. Any failure leaves `stable` unchanged.
- Run a rebuild by hand: `gh workflow run build.yml --ref main`. Publish a candidate: `gh workflow run build.yml --ref <branch>` and approve the `candidate` deployment.
- Failures open an `update-failure` issue; `stable` lagging Aurora by 14 days past the soak opens `update-stale`; healthchecks.io emails if the daily heartbeat stops.
- The image is public and PCs pull updates with no login. Clients only install images signed with `cosign.pub`. Never put a secret in the image: anyone can download it. `build.sh` fails the build if `/usr/lib/ostree/auth.json` exists.

### Clients, reboots and rollback

- Updates download and stage at 01:00 (or at the next boot if the PC was off) and activate at the next boot. At 02:00 a PC reboots into a staged update **only if nobody is logged in**; a session left logged in overnight delays it to the next manual restart. Opt a PC out: `sudo systemctl disable --now necd-update-reboot.timer`.
- Only admins can change images, from a terminal. The Aurora Preferences page (switch to an Aurora image, turn off updates) is removed.
- Staff: if something is wrong after a restart, call the administrator.
- Admin, previous image: `sudo bootc rollback && sudo reboot`.
- Admin, a specific older image: `sudo bootc switch --enforce-container-sigpolicy ghcr.io/northeast-childrens-dentistry/necdos:stable-<YYYYMMDD> && sudo reboot`. Return with the same command and `:stable`.

### Signing key rotation (only if the key may have leaked)

Done with the admin step by step: generate a new pair; ship both public keys in the image (policy.json lists both) for one release; switch the `release`/`candidate` secrets to the new key; once all clients run that release, remove the old public key.

## System requirements

NECD OS inherits [Aurora's requirements](https://docs.getaurora.dev/guides/system-requirements):

- x86_64 (Intel/AMD) CPU, 2 GHz quad core or better
- UEFI firmware (CSM/Legacy boot will not work)
- 4 GB RAM minimum, 8 GB or more recommended
- SSD with at least 40 GB free for updates (an HDD works but updates are slow)

The pilot PC (Intel Core i3-7100, 8 GB RAM) is below the CPU baseline and its UEFI and SSD status is unconfirmed; see [#1](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/1).

## Shared workstation requirements

- Google Chrome installed and default; Firefox and Brave installed options.
- CareStack Desktop (Electron wrapper, pinned and in favorites): locked to https://necdsa.carestack.com by /etc/carestack/config.json. It does not save logins; a password manager tied to SSO will handle that later.
- Waydroid included using compatible integration audited from Bazzite.
- Windows 11 fonts from the requested pjobson/Microsoft-Fonts directory, NECD fonts from wp-theme, and Apple emoji as the default emoji font with fallback. See issue #12 for exact sources and font distribution/rendering checks.
- Normal Aurora desktop utilities retained. No extra shared 3D imaging/design suite.

## Living personal setup

`ujust kevcops` applies Kevin's laptop setup: apps (Flatpak per-user from Flathub or a release bundle first, then RPMs layered live with rpm-ostree, then AppImage or per-user installers; Homebrew for CLI and dev tools), NordVPN (layered live, no restart), the Figma font agent, plasma-themer on Catppuccin, the Orchis-dark title bar, the floating dock and top bar, and VSCodium in place of VS Code. It fetches the newest script from `main` each run, so personal changes don't need an OS update. The manifest is the top of [kevcops.sh](system_files/usr/share/necdos/kevcops/kevcops.sh).

`ujust removekevcops` will reverse command-owned installations and settings using a persistent ledger, preserving preexisting resources, projects and personal settings/data. Removal is run manually; there is no automatic cleanup on shutdown.

`ujust powerwash` is the factory reset: administrators (wheel group) only, requires the administrator password and typing the computer name, then erases all users' data and settings (everything under /var/home) while keeping the NECD OS image. Restart to finish.

Full DX and host VPN integration may require deployment/reboot transitions. Resolve these in issues #9–10 before promising immediate toggles. Shared fonts/apps remain after personal cleanup.

## Administrator setup

**Name each computer.** NECD OS does not ship a fixed hostname, so a new install shows a generic name (`aurora`). Give every PC its own name, for example one that identifies the room, so it can be told apart on the network:

```bash
sudo hostnamectl set-hostname necd-<room>   # e.g. necd-front-desk
hostnamectl                                  # confirm "Static hostname"
```

`ujust powerwash` asks for this name, so set it first. Reboot or log out and in to see it everywhere.

## Get the installer ISO and test it in a VM

The ISO always installs the current `stable` image, and the installed PC then follows `stable` updates. Download one that GitHub built, or build it yourself.

### Download it

1. Sign in to GitHub (any account works). GitHub only lets signed-in users download build files.
2. Open [Build disk images → successful runs](https://github.com/Northeast-Childrens-Dentistry/necdos/actions/workflows/build-disk.yml?query=branch%3Amain+is%3Asuccess) and click the newest run.
3. Under **Artifacts**, click **necd-anaconda-iso** (about 5.5 GB). Files are kept for 90 days.
4. Unzip it and check it: `sha256sum -c install.iso.sha256` should print `install.iso: OK`.

Kevin starts a new build after each release that passes its VM test (**Actions → Build disk images → Run workflow**, platform `amd64`). Then skip to [Test it in a VM](#test-it-in-a-vm).

### Or build it yourself

#### 1. What you need

A Linux PC, x86_64, with `sudo`, internet and about 30 GB free. No GitHub account is needed. Install the tools:

```bash
sudo dnf install -y git just podman      # Fedora
sudo apt install -y git just podman      # Debian 13 / Ubuntu 24.04 or newer
sudo pacman -S --needed git just podman  # Arch, Manjaro, EndeavourOS
```

On NECD OS or Aurora they are already there.

#### 2. Build the ISO

```bash
git clone https://github.com/Northeast-Childrens-Dentistry/necdos.git
cd necdos
just iso-stable
```

Type your `sudo` password when asked at the start. After that, you can walk away. The build takes 30–40 minutes. The ISO lands in `output/bootiso/install.iso` (about 5.5 GB).

### Test it in a VM

Any VM app that boots with **UEFI** works. On Fedora: `sudo dnf install @virtualization`, then open **Virtual Machine Manager**. Create a VM from `install.iso` with:

- 2 or more CPUs, 4 GB RAM or more, a 64 GB disk
- **Firmware: UEFI**. In Virtual Machine Manager, tick "Customize configuration before install", then under Overview set Firmware to UEFI. Legacy BIOS will not boot.

Or from a terminal. Install the VM tools (once):

```bash
sudo dnf install -y @virtualization                                                         # Fedora
sudo apt install -y qemu-system-x86 ovmf libvirt-daemon-system virtinst virt-viewer         # Debian / Ubuntu
sudo pacman -S --needed qemu-desktop libvirt virt-install virt-viewer edk2-ovmf dnsmasq     # Arch
sudo systemctl enable --now libvirtd
sudo virsh net-autostart default; sudo virsh net-start default   # "already active" is fine
```

Then create the VM. A window with the installer opens:

```bash
sudo cp output/bootiso/install.iso /var/lib/libvirt/images/necdos.iso
sudo virt-install --name necdos-test --memory 6144 --vcpus 4 --disk size=64 \
  --cdrom /var/lib/libvirt/images/necdos.iso --boot uefi \
  --osinfo detect=on,require=off --network network=default --graphics spice
```

Open it again later with `sudo virt-viewer necdos-test` (start it first with `sudo virsh start necdos-test`). Delete it with `sudo virsh destroy necdos-test; sudo virsh undefine necdos-test --nvram --remove-all-storage`.

In the installer:

1. On **Installation Summary**, open each item marked with a warning: **User Creation** (create the administrator account), **Time & Date** (check the time zone, then Done), and **Installation Destination** if marked (select the disk, then Done).
2. Click **Begin Installation**. It takes about 20 minutes. Then click **Reboot System**.

What a good test shows:

- The first-run setup appears: Begin Setup, then Language, Keyboard, theme, computer name and time zone, then Finish.
- The login screen shows the NECD wallpaper and the account you created. Log in.
- The desktop shows the NECD doodle wallpaper, the Welcome Center, and a taskbar with Chrome, CareStack, Files and Discover.

Known, not a failure: the boot splash still shows the Aurora logo, and `systemctl is-system-running` reports `degraded` because `systemd-remount-fs` fails (it comes from the base system).

Report anything else, with a photo of the screen: for example a black screen with only a mouse cursor where the login screen should be, or an error in the installer.

## Immutable system

NECD OS is an image-based (bootc/ostree) system, not a package-by-package install. `/usr` is read-only and is replaced as a whole by each update; `/etc` and `/var` (including every home under `/var/home`) are writable and carry over between versions. Consequences for admins:

- Don't `dnf install` or edit files under `/usr` on a clinic PC. Changes either fail or vanish on the next image. Put system-wide changes in this repo (`system_files/` or `build_files/build.sh`); put apps in Flatpak.
- Every update is a complete, signed image. A machine is on exactly one version, so two PCs on the same tag are identical.
- The previous image stays on disk next to the new one, which is what makes rollback safe.

Check what a machine is running: `sudo bootc status` (booted, staged and rollback images, with digests).

## How updates work

> **Planned, not active yet.** The `stable`/`testing` promotion, dated `stable-YYYYMMDD` tags and overnight reboot below are the design in [#4](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/4), which has not merged. Today only `candidate` tags (`candidate`, `candidate-YYYYMMDD`, `candidate-<sha>`) are published, and there is no `stable` tag.

1. The build pipeline rebuilds when Aurora stable or this repo changes, then signs the image and publishes it as `ghcr.io/northeast-childrens-dentistry/necdos`.
2. Only an image that passes the build, signature and boot checks is promoted to the `stable` tag. Clinic PCs follow `stable`. Dated tags `stable-YYYYMMDD` are kept as rollback points.
3. Aurora's updater downloads the new image in the background and **stages** it. Nothing changes for the running session.
4. The staged image takes effect at the next reboot. Planned: an overnight (02:00) reboot, only when nobody is logged in.
5. If a build fails, `stable` doesn't move and PCs stay on the last working release.

Images are signature-checked by the client against `cosign.pub`; a tag that isn't signed by the NECD key won't be accepted.

## Rolling back

> **Untested in a VM.** Rolling back to the previous image is standard bootc behavior, but these steps have not been verified on NECD OS. The `stable-YYYYMMDD` pinning part depends on [#4](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/4) (planned, not active yet).

Reboot into the previous image. Per-user data and settings are untouched.

```bash
sudo bootc status          # confirm a rollback image exists
sudo bootc rollback        # makes the previous image the next boot
systemctl reboot
```

You can also pick the previous entry in the boot menu (GRUB) at startup for a one-off boot.

`bootc rollback` returns to the old image, but the machine will stage the bad `stable` again on its next update. To hold a machine on a known-good release until a fix ships, pin it to a dated tag:

```bash
sudo bootc switch ghcr.io/northeast-childrens-dentistry/necdos:stable-YYYYMMDD
systemctl reboot
```

Return to normal tracking with `sudo bootc switch ghcr.io/northeast-childrens-dentistry/necdos:stable`.

If many PCs are affected, fix the cause instead of rolling each one back: revert the commit on `main` and let the pipeline publish a new `stable`. Open an issue describing what broke either way.

## Remote access with Tailscale (for future admins)

> **Untested.** This is general Tailscale guidance; none of it has been verified on a NECD OS machine yet.

Tailscale is how an admin reaches a clinic PC without opening ports on the clinic network. Confirm it is present on the image with `rpm -q tailscale` and `systemctl status tailscaled` before relying on it; if it isn't, add it in `build_files/build.sh` and a build-time check, not by hand.

- **Join a machine:** `sudo tailscale up --ssh --hostname=necd-<room-or-name>`, then approve the login in the browser. For unattended setup, generate a **reusable, tagged auth key** in the Tailscale admin console and paste it on the machine. Never commit keys to this repo or bake them into the image.
- **Tag clinic PCs** (for example `tag:necd-clinic`) so their node keys don't expire and access is governed by ACLs, not by whichever person logged in. Keep admin devices on a separate tag and only allow admin → clinic SSH.
- **SSH:** with `--ssh`, use `tailscale ssh <hostname>`; no keys to distribute. Restrict who may do this in the tailnet's ACL.
- **Persistence:** Tailscale state lives in `/var/lib/tailscale`, so it survives updates and rollbacks. `ujust powerwash` only erases `/var/home`, so the machine stays on the tailnet. To remove a retired PC, delete it in the Tailscale admin console, and run `sudo tailscale logout` first if you can.
- **Debugging:** `tailscale status`, `tailscale netcheck`, `sudo journalctl -u tailscaled`.
- **Ownership:** keep at least two admins on the tailnet, and record who owns the Tailscale account and its auth-key rotation in the project docs so access isn't lost with one person.
- NordVPN (from `ujust kevcops`) can conflict with Tailscale routing. Keep it off clinic machines.

## Custom `ujust` commands

NECD OS keeps Aurora's `ujust` commands (`ujust --choose` lists them) except where noted. Overrides live in `system_files/usr/share/ublue-os/just/00-entry.just`.

| Command | Status | What it does |
| --- | --- | --- |
| `ujust devmode` / `toggle-devmode` | **disabled** | Upstream would rebase to a developer image; prints a notice instead |
| `ujust rebase-helper` (aliases `switch-stream`, `rollback-helper`) | **disabled** | Upstream can switch to any Universal Blue image; prints a notice instead |
| `ujust changelogs` | **disabled** | Upstream shows Aurora's release notes; `ujust changelogs-fedora` still works |
| `ujust aurora-cli`, `aurora-fonts`, `toggle-dinosaurs` | **hidden** | Aurora-specific extras |
| `ujust kevcops` / `removekevcops` | in progress (#10) | Apply / manually reverse the personal setup |
| `ujust setup-<office>` | planned (#14) | Apply an office profile (printers, scanners) from a private repo |

Not changed and worth knowing: `ujust powerwash` (experimental factory reset) is still available.

## Branding

All branded files, the commands that regenerate them, and what must stay upstream are listed in [docs/BRANDING.md](docs/BRANDING.md). It is written so a person or an AI agent can rebrand the image (for example to CarestackOS, or for another organization) in one pass.

## Incremental roadmap

| Step | Issue |
| --- | --- |
| 01 — Confirm application manifest and pilot hardware | [#1](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/1) |
| 02 — Establish repository, roadmap and project documentation | [#2](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/2) |
| 03 — Prove minimal Aurora stable image and trusted delivery | [#3](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/3) |
| 04 — Automate Aurora tracking, validation and stable promotion | [#4](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/4) |
| 05 — Install Chrome, Firefox and Brave; default to Chrome | [#5](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/5) |
| 06 — Add CareStack Chrome app window and icon | [#6](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/6) |
| 07 — Complete shared app provisioning and update paths | [#7](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/7) |
| 08 — Port and validate Bazzite Waydroid integration | [#8](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/8) |
| 09 — Prototype reversible Aurora developer tooling | [#9](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/9) |
| 10 — Implement living ujust kevcops and removekevcops | [#10](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/10) |
| 10b — Add shared Windows/NECD fonts and Apple emoji default | [#12](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/12) |
| 11 — Pilot installation, clinical workflows, updates and rollback | [#13](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/13) |
| 12 — Roll out NECD OS and isolate future CarestackOS profile | [#14](https://github.com/Northeast-Childrens-Dentistry/necdos/issues/14) |

Board workflow: Backlog → Ready → In Progress → Validation → Done; Blocked for unresolved requirements/access/architecture. Issue bodies contain phase, priority, variant, dependencies, task checklists and acceptance criteria.

Start with manifest/pilot hardware reconciliation (#1) and minimal trusted Aurora build (#3), then update automation (#4). Work is complete only after relevant validation passes.

## Documentation

[NECD OS docs](https://northeast-childrens-dentistry.github.io/necdos-docs/) are rebuilt daily from the Aurora docs ([necdos-docs](https://github.com/Northeast-Childrens-Dentistry/necdos-docs)). Staff open them from **NECD OS Help** in the app menu.

NECD OS is built on [Aurora](https://github.com/ublue-os/aurora) from the Universal Blue project; Aurora's licenses and credits remain in the image.

## Upstream references

- [Aurora](https://github.com/ublue-os/aurora) and [documentation](https://docs.getaurora.dev/)
- [Universal Blue image template](https://github.com/ublue-os/image-template)
- [Bazzite Waydroid integration reference](https://github.com/ublue-os/bazzite)

This repository was generated from the Universal Blue image template. Its Apache-2.0 license is retained; third-party software/font assets retain their own terms.
