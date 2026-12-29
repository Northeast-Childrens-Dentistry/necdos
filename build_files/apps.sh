#!/bin/bash
# Shared apps: Google Chrome RPM (+ default browser) and build-time checks.
# Flatpaks (Krita, Zoom, Brave, Firefox, LibreOffice, Bottles, Thunderbird, Media Writer) ship as system_files
# preinstall.d entries; Claude Code is installed per user at login (user-setup hook).
set -euo pipefail

# --- Google Chrome (repo enabled only for this install) ---
cat > /etc/yum.repos.d/google-chrome.repo <<'REPO'
[google-chrome]
name=google-chrome
baseurl=https://dl.google.com/linux/chrome/rpm/stable/x86_64
enabled=1
gpgcheck=1
gpgkey=https://dl.google.com/linux/linux_signing_key.pub
REPO
# /opt is a symlink to /var/opt, which does not exist in the build container; rpm cannot mkdir /opt/google through a dangling link.
mkdir -p "$(realpath -m /opt)"
dnf5 install -y google-chrome-stable
# Updates arrive via image rebuilds; keep the repo file but disabled.
sed -i 's/^enabled=1/enabled=0/' /etc/yum.repos.d/google-chrome.repo

# /opt is /var/opt on ostree: move the payload into the immutable /usr tree and let
# tmpfiles.d (system_files/usr/lib/tmpfiles.d/necdos-google-chrome.conf) re-link it.
install -d /usr/lib/opt
rm -rf /usr/lib/opt/google
mv "$(realpath /opt)/google" /usr/lib/opt/google

# Chrome moves itself into systemd scope app-com.google.Chrome-<pid>.scope, and KWin names its windows after
# that scope, so they belong to com.google.Chrome.desktop. The taskbar must pin that file, or Chrome opens under
# a second icon. Chrome's RPM ships it as a NoDisplay copy of google-chrome.desktop; recreate it if a future one doesn't.
chrome_desktop=/usr/share/applications/google-chrome.desktop
chrome_portal_desktop=/usr/share/applications/com.google.Chrome.desktop
if [[ ! -f "$chrome_portal_desktop" ]]; then
    # NoDisplay must go in [Desktop Entry], not the last [Desktop Action] group.
    sed -e '/^NoDisplay=/d' -e '0,/^\[Desktop Entry\]$/s//[Desktop Entry]\nNoDisplay=true/' \
        "$chrome_desktop" > "$chrome_portal_desktop"
fi

# --- Default browser for new users (Aurora pattern: system-wide mimeapps.list) ---
for t in x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml; do
    XDG_CONFIG_HOME=/usr/share/applications xdg-mime default google-chrome.desktop "$t"
done

# KDE reads its own kde-mimeapps.list BEFORE the generic mimeapps.list; Aurora/Fedora's sets web links
# to Falkon (not installed), so KDE apps (Welcome Center, Flatpak link portal) ignored Chrome.
sed -i -E 's#^(x-scheme-handler/https?)=.*#\1=google-chrome.desktop#; s#^(text/html|application/xhtml\+xml)=.*#\1=google-chrome.desktop#' \
    /usr/share/applications/kde-mimeapps.list

# --- Build-time checks ---
fail() { echo "apps.sh check failed: $*" >&2; exit 1; }
for f in krita zoom brave firefox libreoffice bottles thunderbird mediawriter; do
    grep -q '^\[Flatpak Preinstall ' "/usr/share/flatpak/preinstall.d/$f.preinstall" || fail "$f.preinstall"
done
# The installer's kickstart (disk_config/iso-kde.toml) runs `flatpak preinstall` so these are there before first start.
flatpak preinstall --help >/dev/null 2>&1 || fail "flatpak preinstall command"
grep -q 'org.mozilla.thunderbird_esr' /usr/share/flatpak/preinstall.d/thunderbird.preinstall || fail "Thunderbird ESR preinstall"
[[ -x /usr/share/ublue-os/user-setup.hooks.d/60-necd-claude-code.sh ]] || fail "Claude Code login hook"
for a in writer calc impress; do
    grep -q "org.libreoffice.LibreOffice.$a.desktop" /usr/share/kde-settings/kde-profile/default/xdg/kicker-extra-favoritesrc ||
        fail "LibreOffice $a favorite"
done
grep -q 'com.usebottles.bottles.desktop' /etc/xdg/menus/applications-merged/necd-bottles.menu || fail "Bottles menu override"
grep -q '"hideFS": "overlay"' /etc/xdg/fastfetch/config.jsonc || fail "fastfetch hides the overlay root"
[[ -x /usr/lib/opt/google/chrome/google-chrome ]] || fail "chrome binary"
[[ -s /etc/opt/chrome/policies/managed/necd.json ]] || fail "chrome managed policy"
[[ -x /usr/libexec/necd/set-defaults ]] || fail "set-defaults script"
[[ -e "/etc/skel/.config/google-chrome/First Run" ]] || fail "chrome first-run sentinel in /etc/skel"
[[ -f /usr/share/ublue-os/user-setup.hooks.d/50-necd-defaults.sh ]] || fail "first-login defaults hook"
# Dangling until boot: the target is /opt/google (tmpfiles relinks it), so test the link, not what it points to.
[[ -L /usr/bin/google-chrome ]] || fail "/usr/bin/google-chrome"
[[ -f /usr/share/applications/google-chrome.desktop ]] || fail "chrome desktop file"
ls /usr/share/icons/hicolor/*/apps/google-chrome.png >/dev/null 2>&1 || fail "chrome icon"
grep -q '^L+ /var/opt/google ' /usr/lib/tmpfiles.d/necdos-google-chrome.conf || fail "tmpfiles snippet"
[[ ! -e "$(realpath /opt)/google" ]] || fail "/opt/google not relocated"
for t in http https; do
    grep -qx "x-scheme-handler/$t=google-chrome.desktop" /usr/share/applications/mimeapps.list || fail "default browser $t"
    grep -qx "x-scheme-handler/$t=google-chrome.desktop" /usr/share/applications/kde-mimeapps.list || fail "KDE default browser $t"
done

# --- CareStack Desktop: Electron wrapper (app code in system_files/usr/lib/carestack-desktop/app) ---
# Fedora has no Electron package, so ship the upstream runtime, checked against its published SHA256.
# ponytail: pinned by hand; bump ELECTRON_VERSION + SHA from the release's SHASUMS256.txt for security fixes.
ELECTRON_VERSION=45.7.0
ELECTRON_SHA256=12d485d751fd7b301898d7186704f8826e639d9d246be12edc7f3bb0090e768d
dnf5 install -y --setopt=install_weak_deps=False unzip
curl -fL --retry 3 -o /tmp/electron.zip \
    "https://github.com/electron/electron/releases/download/v${ELECTRON_VERSION}/electron-v${ELECTRON_VERSION}-linux-x64.zip"
echo "${ELECTRON_SHA256}  /tmp/electron.zip" | sha256sum -c -
rm -rf /usr/lib/carestack-desktop/electron
unzip -q /tmp/electron.zip -d /usr/lib/carestack-desktop/electron
rm -f /tmp/electron.zip
[[ -x /usr/lib/carestack-desktop/electron/electron ]] || fail "electron runtime"
[[ -s /usr/lib/carestack-desktop/app/index.js ]] || fail "carestack-desktop app"
# No saved logins until a password manager tied to SSO replaces them.
! grep -rqE "wallet|fill-login|secret-tool" /usr/lib/carestack-desktop/app || fail "carestack saved-login code still present"
# Message notifications: the watcher script, and the library Electron shows them with.
[[ -s /usr/lib/carestack-desktop/app/notify.js ]] || fail "carestack message notifications"
[[ -e /usr/lib64/libnotify.so.4 ]] || fail "libnotify (CareStack notifications)"
# Document Center redirects to this storage host; without it documents open as blank tabs.
grep -q "https://stcsprod003.blob.core.windows.net" /usr/lib/carestack-desktop/app/policy.js || fail "carestack document host"
grep -qx '{"subdomain":"necdsa"}' /etc/carestack/config.json || fail "carestack practice lock"
grep -q '^Exec=/usr/lib/carestack-desktop/electron/electron ' /usr/share/applications/necd-carestack.desktop || fail "carestack launcher"

# Taskbar and launchers for the practice apps.
for f in /usr/share/applications/necd-carestack.desktop /usr/share/icons/hicolor/64x64/apps/necd-carestack.png; do
    [[ -s "$f" ]] || fail "$f"
done
# Iris removed for now: CareStack's Iris integration breaks the app after an update.
[[ ! -e /usr/share/applications/necd-iris.desktop ]] || fail "necd-iris.desktop still present"
! grep -rq necd-iris /usr/share/plasma/look-and-feel/dev.getaurora.aurora.desktop /usr/share/kde-settings || fail "necd-iris still referenced"
grep -q 'applications:necd-carestack.desktop' /usr/share/plasma/look-and-feel/dev.getaurora.aurora.desktop/contents/layouts/org.kde.plasma.desktop-layout.js || fail "taskbar layout"
grep -qx 'BrowserApplication=google-chrome.desktop' /etc/xdg/kdeglobals || fail "BrowserApplication"
# The desktop file the taskbar pins must be a launchable, menu-hidden copy of Chrome's ([Desktop Entry] group only).
entry=$(sed -n '/^\[Desktop Entry\]$/,/^\[/{/^\[Desktop Action/q;p}' /usr/share/applications/com.google.Chrome.desktop)
grep -q '^Exec=/usr/bin/google-chrome-stable' <<<"$entry" || fail "com.google.Chrome.desktop doesn't launch Chrome"
grep -qx 'NoDisplay=true' <<<"$entry" || fail "com.google.Chrome.desktop isn't NoDisplay (Chrome would show twice in menus)"
! grep -qx 'Hidden=true' <<<"$entry" || fail "com.google.Chrome.desktop is Hidden"
L=/usr/share/plasma/look-and-feel/dev.getaurora.aurora.desktop/contents/layouts/org.kde.plasma.desktop-layout.js
grep -q 'applications:com.google.Chrome.desktop' "$L" || fail "taskbar doesn't pin com.google.Chrome.desktop"
! grep -q 'applications:google-chrome.desktop' "$L" || fail "taskbar still pins google-chrome.desktop"

# --- Software store: Discover instead of Aurora's Bazaar ---
# Aurora removes plasma-discover; NECD OS wants the simpler store. Flatpak backend only: OS updates
# come from the image, so no rpm-ostree/PackageKit update backends.
dnf5 install -y --setopt=install_weak_deps=False plasma-discover plasma-discover-libs plasma-discover-flatpak
# Aurora removes the appstream KRunner plugin (KDE bug 523540); keep it removed.
rm -f /usr/lib64/qt6/plugins/kf6/krunner/krunner_appstream.so
# Do not install Bazaar for new users; open .flatpakref files with Discover.
rm -f /usr/share/flatpak/preinstall.d/bazaar.preinstall
XDG_CONFIG_HOME=/usr/share/applications xdg-mime default org.kde.discover.desktop application/vnd.flatpak.ref
[[ -f /usr/share/applications/org.kde.discover.desktop ]] || fail "discover desktop file"
[[ ! -e /usr/share/flatpak/preinstall.d/bazaar.preinstall ]] || fail "bazaar preinstall still present"
grep -qx 'application/vnd.flatpak.ref=org.kde.discover.desktop' /usr/share/applications/mimeapps.list || fail "flatpakref default"
grep -q 'applications:org.kde.discover.desktop' /usr/share/plasma/look-and-feel/dev.getaurora.aurora.desktop/contents/layouts/org.kde.plasma.desktop-layout.js || fail "taskbar discover pin"

# --- Sunshine (game-streaming host) is not wanted on NECD OS ---
dnf5 -y remove Sunshine
rm -f /usr/lib/systemd/user-preset/89-aurora-sunshine.preset
if rpm -q Sunshine >/dev/null 2>&1; then fail "Sunshine still installed"; fi

# --- Arial / Times New Roman: fetched per computer by `ujust install-ms-fonts` (not redistributable) ---
dnf5 install -y --setopt=install_weak_deps=False cabextract
command -v cabextract >/dev/null || fail "cabextract"
ujust --summary | tr ' ' '\n' | grep -qx install-ms-fonts || fail "install-ms-fonts recipe"

# --- KDE apps Aurora only offers through `ujust install-system-flatpaks`, which nothing here runs ---
# RPMs, so they need no network at first boot. KCalc is renamed to "Calculator" in build.sh.
# Install these without changing anything Aurora already ships: lock every installed package for this one
# transaction, so dnf picks app versions built for Aurora's Qt/KDE Frameworks/Plasma. Left unlocked, it pulled
# Fedora updates: KIO 6.33 without CoreAddons 6.33 (undefined symbols, black screen on install), and Fedora's
# plasma-setup in place of Aurora's (a new user got plain Breeze: Fedora panel, no CareStack, blank wallpaper).
VL=/etc/dnf/versionlock.toml; [[ -e $VL ]] && cp -a $VL /tmp/versionlock.toml
dnf5 versionlock add $(rpm -qa --qf '%{NAME}\n' | sort -u) >/dev/null
# KDE Frameworks the apps add (e.g. kmime, threadweaver) must match the installed Frameworks version too.
KFV=$(rpm -q --qf '%{VERSION}' kf6-kcoreaddons)
dnf5 versionlock add "kf6-*-$KFV-*" >/dev/null
dnf5 install -y --setopt=install_weak_deps=False --setopt=best=False okular gwenview kcalc haruna skanpage kclock kweather kontact
dnf5 versionlock clear
[[ -e /tmp/versionlock.toml ]] && mv /tmp/versionlock.toml $VL   # keep any locks the base had
if rpm -q qrca >/dev/null 2>&1; then fail "Qrca still installed"; fi
rpm -q plasma-setup | grep -q '\.aurora' || fail "plasma-setup is not Aurora's build: $(rpm -q plasma-setup)"
for d in okularApplication_pdf org.kde.okular org.kde.gwenview org.kde.kcalc org.kde.haruna org.kde.skanpage \
         org.kde.kclock org.kde.kweather org.kde.kontact; do
    [[ -f /usr/share/applications/$d.desktop ]] || fail "$d desktop file"
done
