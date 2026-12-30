#!/bin/bash

set -euo pipefail

# Add only NECD identity in this foundation; preserve Aurora packages/services.

# Drop Aurora's wallpaper packs so NECD's replace them (the "Aurora" folder name is
# hard-coded by the first-boot setup screen, so NECD art ships under it).
# Clear the whole folder (upstream adds new packs over time); only NECD art ships.
rm -rf /usr/share/wallpapers/* /usr/share/backgrounds/aurora
# default.jxl/default-dark.jxl are upstream symlinks into that folder; cp will not write through a dangling link.
rm -f /usr/share/backgrounds/default.jxl /usr/share/backgrounds/default-dark.jxl

cp -avf /ctx/system_files/. /
# Wallpapers (and backgrounds/default*.jxl) come from their own repo, which Windows PCs also use.
# Pinned by hand to a reviewed commit and its checksum; only the wallpaper folders are copied into the image.
# To update: set the new release's commit, then the sha256sum of the same archive URL.
NECD_WALLPAPERS=c26126c86a42fddf20ac138e40aa23949e6bfd4b   # v1.0.0
NECD_WALLPAPERS_SHA256=aeb56cfd0307f828340f269c36bf4e72cb53f2512d21839c6417576b335a8e6e
curl -fsSL --retry 3 -o /tmp/wallpapers.tar.gz \
  "https://github.com/Northeast-Childrens-Dentistry/necd-wallpapers/archive/${NECD_WALLPAPERS}.tar.gz"
echo "${NECD_WALLPAPERS_SHA256}  /tmp/wallpapers.tar.gz" | sha256sum -c -
mkdir /tmp/wallpapers
tar -xzf /tmp/wallpapers.tar.gz -C /tmp/wallpapers --strip-components=2 --no-same-owner --wildcards '*/share/'
cp -r /tmp/wallpapers/wallpapers/. /usr/share/wallpapers/
cp /tmp/wallpapers/backgrounds/default.jxl /tmp/wallpapers/backgrounds/default-dark.jxl /usr/share/backgrounds/
rm -rf /tmp/wallpapers /tmp/wallpapers.tar.gz
bash /ctx/apps.sh
# Packages installed above (e.g. KDE apps on Fedora 45) bring stock wallpapers back; keep only NECD art.
find /usr/share/wallpapers -mindepth 1 -maxdepth 1 ! -name Aurora ! -name 'NECD-*' -exec rm -rf {} +
systemctl enable necd-update-reboot.timer

### Identity: rename the OS and cut Aurora's own links. ID/VARIANT_ID/IMAGE_ID stay "aurora" for now
### because upstream tooling keys on them; change only after testing in a VM.
OSR=/usr/lib/os-release
sed -i -e 's|^NAME=.*|NAME="NECD OS"|' \
  -e 's|^PRETTY_NAME="Aurora |PRETTY_NAME="NECD OS |' \
  -e 's|^DEFAULT_HOSTNAME=.*|DEFAULT_HOSTNAME="necdos"|' \
  -e 's|^CPE_NAME=.*|CPE_NAME="cpe:/o:universal-blue:necdos:44"|' \
  -e 's|^LOGO=.*|LOGO=distributor-logo|' "$OSR"
sed -i -E '/^(HOME_URL|DOCUMENTATION_URL|SUPPORT_URL|BUG_REPORT_URL|VERSION_CODENAME)=/d' "$OSR"

# image-info.json drives ujust rebase helpers, the MOTD and the signed-image indicator.
IMG=/usr/share/ublue-os/image-info.json
jq --arg tag "$IMAGE_TAG" '."image-name"="necdos" | ."image-vendor"="northeast-childrens-dentistry"
    | ."image-ref"="ostree-image-signed:docker://ghcr.io/northeast-childrens-dentistry/necdos"
    | ."image-tag"=$tag' "$IMG" > /tmp/image-info.json
cp -f /tmp/image-info.json "$IMG"

# Remove Aurora's docs/discussion launchers, offline docs, and unused tips.
rm -f /usr/share/applications/dev.getaurora.{discussions,documentation,offline-docs}.desktop \
  /usr/share/kglobalaccel/dev.getaurora.offline-docs.desktop \
  /usr/share/icons/hicolor/scalable/apps/aurora-{docs,discussions,update}.svg \
  /usr/share/ublue-os/motd/tips/10-tips.md /usr/share/ublue-os/aurora-ascii-logo.txt
rm -rf /usr/share/doc/aurora
# "Aurora Preferences" in System Settings only switches the PC to an Aurora image (any admin, no password,
# via ublue-rebase) or turns off uupd.timer, which fetches NECD updates. Same policy as ujust rebase-helper.
dnf5 remove -y kcm_ublue

# Friendlier app names for non-technical users: change only the menu entry's display name
# (window titles inside the apps keep their own name). Keywords keep the old name searchable.
rename_app() {
  local f=/usr/share/applications/$1.desktop
  [ -f "$f" ] || { echo "rename_app: $f not found, skipping"; return 0; }
  sed -i -E "/^\[Desktop Action/,\$!{/^Name\[[^]]*\]=/d}; s/^Name=$2\$/Name=$3/" "$f"
  grep -qx "Name=$3" "$f"
}
rename_app org.kde.dolphin Dolphin "Files"
rename_app org.kde.konsole Konsole "Terminal"
rename_app org.kde.kate Kate "Text Editor"
rename_app org.kde.ark Ark "Archive Manager"
rename_app org.kde.kcalc KCalc "Calculator"

# Welcome Center: drop Aurora's extra pages (Bazaar store, donate to Aurora); NECD OS uses Discover.
rm -f /usr/share/plasma/plasma-welcome/extra-pages/{01-Bazaar,02-Donate}.qml
# The light look-and-feel (picked in first-boot setup) gets the same NECD panel and launcher as the dark one.
LF=/usr/share/plasma/look-and-feel
cp -f $LF/dev.getaurora.aurora.desktop/contents/layouts/org.kde.plasma.desktop-layout.js $LF/dev.getaurora.auroralight.desktop/contents/layouts/
cp -f $LF/dev.getaurora.aurora.desktop/contents/plasmoidsetupscripts/org.kde.plasma.kickoff.js $LF/dev.getaurora.auroralight.desktop/contents/plasmoidsetupscripts/
# Welcome Center and NECD OS Help use the white NECD badge; the app launcher uses the multicolor one.
sed -i 's|^Icon=.*|Icon=/usr/share/necdos/branding/logo-white.svg|' /usr/share/applications/org.kde.plasma-welcome.desktop

### Trust: require a valid NECD signature for the NECD image (cosign.pub), keeping upstream entries.
python3 - <<'PY'
import json, os
# Fedora 45 ships the default policy in /usr/share/containers; /etc/containers/policy.json overrides it.
p = "/etc/containers/policy.json"
d = json.load(open(p if os.path.exists(p) else "/usr/share/containers/policy.json"))
os.makedirs("/etc/containers", exist_ok=True)
d["transports"].setdefault("docker", {})["ghcr.io/northeast-childrens-dentistry/necdos"] = [
    {"type": "sigstoreSigned", "keyPath": "/etc/pki/containers/necd.pub", "signedIdentity": {"type": "matchRepository"}}]
json.dump(d, open(p, "w"), indent=2)
PY

# Replace Aurora's logo icons (svg, in every icon theme) with the NECD badge, by variant.
B=/usr/share/necdos/branding
while IFS= read -r -d '' f; do
  case "$f" in
    *-symbolic.svg) src=$B/logo-symbolic.svg ;;
    *-white.svg) src=$B/logo-white.svg ;;
    *) src=$B/logo.svg ;;
  esac
  cp -f --remove-destination "$src" "$f"
done < <(find /usr/share/icons /usr/share/pixmaps -type f \( -name 'distributor-logo*.svg' -o -name 'start-here*.svg' -o -name 'auroralogo-*.svg' \) -print0)
cp -f --remove-destination $B/wordmark.svg /usr/share/pixmaps/aurora-banner.svg
cp -f --remove-destination $B/system-logo.png /usr/share/pixmaps/system-logo.png
cp -f --remove-destination $B/system-logo-white.png /usr/share/pixmaps/system-logo-white.png
install -d -m 0755 /usr/share/necdos
jq -n --arg base "$BASE_IMAGE" '{name: "NECD OS", stage: "foundation", base: $base,
  ready_for_practice: false,
  requirements: "https://github.com/Northeast-Childrens-Dentistry/necdos/blob/main/docs/requirements.md"}' \
  > /usr/share/necdos/release.json
chmod 0644 /usr/share/necdos/release.json

# GitHub CLI: `ujust necd-box` signs in with `gh auth login` to fetch from a private NECD repo.
dnf5 install -y --setopt=install_weak_deps=False gh

# Boot splash: Aurora's bgrt theme shows spinner/watermark.png at the bottom; system_files replaced it with
# the NECD wordmark. Plymouth runs from the initramfs, so rebuild it (last, after every dnf install) the way
# Aurora does; /usr/lib/dracut/dracut.conf.d already sets hostonly=no and the ostree/bootc modules.
KVER=$(ls /usr/lib/modules)
[[ $(wc -w <<<"$KVER") == 1 ]] || { echo "expected one kernel, got: $KVER" >&2; exit 1; }
INITRAMFS=/usr/lib/modules/$KVER/initramfs.img
# dracut installs /root, a symlink to var/roothome, which only exists on a booted system.
mkdir /var/roothome
DRACUT_NO_XATTR=1 dracut --no-hostonly --kver "$KVER" --reproducible --zstd --add ostree --force "$INITRAMFS"
rmdir /var/roothome
chmod 0600 "$INITRAMFS"

# Identity and trust checks.
grep -q '^NAME="NECD OS"' /etc/os-release
if grep -qi -E 'getaurora|ublue-os/aurora' /etc/os-release; then exit 1; fi
test "$(jq -r '."image-name"' /usr/share/ublue-os/image-info.json)" = necdos
jq -e '.transports.docker["ghcr.io/northeast-childrens-dentistry/necdos"][0].type == "sigstoreSigned"' /etc/containers/policy.json >/dev/null
test -s /etc/pki/containers/necd.pub
ujust toggle-devmode | grep -q "not available on NECD OS"
[[ "$BASE_IMAGE" == ghcr.io/ublue-os/aurora:stable@sha256:* ]] || { echo "base not pinned: $BASE_IMAGE" >&2; exit 1; }
test "$(jq -r .base /usr/share/necdos/release.json)" = "$BASE_IMAGE"
test "$(jq -r '."image-tag"' /usr/share/ublue-os/image-info.json)" = "$IMAGE_TAG"
test -e /usr/lib/systemd/system/uupd.timer   # Aurora's updater stages the updates this timer activates
if rpm -q kcm_ublue; then exit 1; fi
test ! -e /usr/libexec/ublue-rebase
test ! -e /usr/share/polkit-1/rules.d/21-ublue-rebase.rules
grep -qx 'OnCalendar=\*-\*-\* 01:00:00' /usr/lib/systemd/system/uupd.timer.d/necd.conf   # staged before the 02:00 reboot check
# Only uupd fetches updates; these would stage or reboot on their own schedule.
for t in bootc-fetch-apply-updates.timer rpm-ostreed-automatic.timer; do
  if ls /etc/systemd/system/*.wants/$t /usr/lib/systemd/system/*.wants/$t 2>/dev/null; then exit 1; fi
done
test -L /etc/systemd/system/timers.target.wants/necd-update-reboot.timer
if grep -q '^Persistent=' /usr/lib/systemd/system/necd-update-reboot.timer; then exit 1; fi   # `! grep` would not fail under set -e
test -x /usr/libexec/necd-update-reboot
grep -q -- "list-sessions --json=short" /usr/libexec/necd-update-reboot   # `-o json` prints a table, jq then fails and the nightly reboot never fires

# Fail the build if branding did not land.
for f in /usr/share/wallpapers/Aurora/contents/images/3840x2160.jxl \
         /usr/share/wallpapers/NECD-Kids-on-Toothpaste/contents/images/1920x1080.png \
         /usr/share/wallpapers/NECD-Logo-Multicolor/contents/images/1920x1080.png \
         /usr/share/wallpapers/NECD-Kids-on-Toothpaste/contents/images/3840x2160.png \
         /usr/share/wallpapers/NECD-Logo-Multicolor/contents/images/3840x2160.png \
         /usr/share/wallpapers/NECD-Super-Kid-Inverse/contents/images/1920x1080.png \
         /usr/share/wallpapers/NECD-Doodle-Cream/contents/images/3840x2160.png \
         /usr/share/wallpapers/NECD-Doodle-Cream-Color/contents/images/1920x1080.png \
         /usr/share/backgrounds/default.jxl \
         /usr/share/plasma/plasma-welcome/intro-customization.desktop \
         /usr/share/necdos/logo.ans \
         /usr/share/necdos/branding/logo.svg; do
  test -s "$f" || { echo "missing $f" >&2; exit 1; }
done
# No upstream or retired wallpapers: only Aurora/ (NECD art, name required by first boot) and NECD-*.
leftover=$(ls /usr/share/wallpapers | grep -v -x -e Aurora -e 'NECD-.*' || true)
[[ -z "$leftover" ]] || { echo "unexpected wallpapers: $leftover" >&2; exit 1; }
grep -q "wallpapers/NECD-Desktop/" /usr/share/plasma/look-and-feel/dev.getaurora.aurora.desktop/contents/plasmoidsetupscripts/org.kde.plasma.folder.js
grep -qx "Name=Files" /usr/share/applications/org.kde.dolphin.desktop
K=/usr/share/kde-settings/kde-profile/default/xdg/kglobalshortcutsrc
grep -qx 'Log Out=Ctrl+Shift+Esc,Ctrl+Shift+Esc,Show Logout Screen' "$K"
grep -qx '_launch=Ctrl+Alt+Del\\tMeta+Esc' "$K"
test -e /usr/share/applications/org.kde.plasma-systemmonitor.desktop
if grep -rqi aurora /usr/share/plasma/plasma-welcome; then exit 1; fi   # `! grep` would not fail under set -e
for lf in aurora auroralight; do
  grep -q 'applications:necd-carestack.desktop' $LF/dev.getaurora.$lf.desktop/contents/layouts/org.kde.plasma.desktop-layout.js
  grep -q '/usr/share/necdos/branding/logo.svg' $LF/dev.getaurora.$lf.desktop/contents/plasmoidsetupscripts/org.kde.plasma.kickoff.js
done
grep -q 'LookAndFeelPackage=dev.getaurora.aurora.desktop' /usr/share/kde-settings/kde-profile/default/xdg/kdeglobals
grep -qx 'Icon=/usr/share/necdos/branding/logo-white.svg' /usr/share/applications/org.kde.plasma-welcome.desktop
grep -q 'org.libreoffice.LibreOffice.writer.desktop' /usr/share/kde-settings/kde-profile/default/xdg/kicker-extra-favoritesrc
# The image is private: bootc/rpm-ostree read this login to pull updates (and the installer's bootc switch).
# REGISTRY_AUTH is "user:classic PAT with only read:packages". Local builds have no secret and skip it.
if [[ -s /run/secrets/registry_auth ]]; then
  install -d -m 0755 /usr/lib/ostree
  printf '{"auths":{"ghcr.io":{"auth":"%s"}}}\n' "$(tr -d '\n' < /run/secrets/registry_auth | base64 -w0)" > /usr/lib/ostree/auth.json
  chmod 0600 /usr/lib/ostree/auth.json
  jq -e '.auths["ghcr.io"].auth | length > 0' /usr/lib/ostree/auth.json >/dev/null
fi
# NECD brand fonts (licensed for all NECD machines): in the image, so every user has them from the first boot.
# The workflow puts them here from the private necd-fonts repo; published builds fail earlier without its key.
if [[ -d /usr/share/fonts/necd ]]; then
  fc-cache -f /usr/share/fonts/necd
  for fam in Macan "Macan Semi Bold" "Recoleta Light" "OTT Harry"; do
    fc-list : family | tr ',' '\n' | grep -qx "$fam" || { echo "NECD font missing: $fam" >&2; exit 1; }
  done
else
  echo "Building without the NECD fonts (see necd-fonts)." >&2
fi
# The screen locks by itself and users can't turn that off ([$i] makes a KDE setting read-only).
grep -qxF 'Autolock[$i]=true' /usr/share/kde-settings/kde-profile/default/xdg/kscreenlockerrc
# No personal setup and no per-user AI assistant on clinic PCs.
if ujust --summary | tr ' ' '\n' | grep -qxE 'kevcops|removekevcops'; then exit 1; fi
test ! -e /usr/share/ublue-os/user-setup.hooks.d/60-necd-claude-code.sh
# Disk encryption: the initramfs must be able to unlock with the TPM, and admins need the recovery key command.
MODULES=$(lsinitrd -m "$INITRAMFS")   # not piped into `grep -q`: it stops reading early and pipefail calls that a failure
for m in systemd-cryptsetup tpm2-tss; do
  grep -qx "$m" <<<"$MODULES" || { echo "initramfs lacks $m" >&2; exit 1; }
done
test -x /usr/libexec/necd/disk-recovery-key
ujust --summary | tr ' ' '\n' | grep -qx disk-recovery-key
# ujust necd-box (connects to the NECD mini PC); its installer expects these in the image.
test -x /usr/libexec/necd/necd-box
ujust --summary | tr ' ' '\n' | grep -qx necd-box
command -v tailscale >/dev/null || { echo "tailscale missing (needed by ujust necd-box)" >&2; exit 1; }
command -v ssh >/dev/null || { echo "ssh missing (needed by ujust necd-box)" >&2; exit 1; }
command -v gh >/dev/null || { echo "gh missing (needed by ujust necd-box)" >&2; exit 1; }
# Layered RPMs must not leave the desktop with unresolved symbols (a mixed KF6 set gave a black login screen).
broken=$(for f in /usr/libexec/plasma-login-greeter /usr/bin/plasmashell /usr/bin/kwin_wayland /usr/lib64/libKF6*.so.6; do
  ldd -r "$f" 2>&1 | grep -q 'undefined symbol' && echo "$f"; done || true)
[[ -z "$broken" ]] || { echo "undefined symbols in: $broken" >&2; exit 1; }
test "$(rpm -qa --qf '%{VERSION}\n' 'kf6-*' | grep '^6\.' | sort -u | wc -l)" = 1 || { echo "mixed KF6 versions" >&2; exit 1; }
# The boot splash in the initramfs must show the NECD wordmark, not Aurora's.
W=usr/share/plymouth/themes/spinner/watermark.png
test "$(lsinitrd -f "$W" "$INITRAMFS" | sha256sum)" = "$(sha256sum < "/$W")"
test "$(plymouth-set-default-theme)" = bgrt   # the theme that shows spinner/watermark.png
# First boot must not wait for the Flatpak downloads.
grep -qx 'Type=exec' /usr/lib/systemd/system/flatpak-preinstall.service.d/50-necd-background.conf
