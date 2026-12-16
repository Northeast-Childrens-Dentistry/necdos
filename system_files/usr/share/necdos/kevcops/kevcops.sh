#!/usr/bin/bash
# Kevin's personal setup on NECD OS: apps, KDE look (dock, top bar, title bar) and tools.
# Usage: kevcops.sh apply | remove
# Run through `ujust kevcops` / `ujust removekevcops`, which fetch the newest copy of this file.
#
# Order of preference for apps: Flatpak (per-user) > Homebrew (CLI) > Arch distrobox (no Flatpak exists).
# Everything installed here is written to a ledger, and `remove` undoes only ledger entries, newest
# first, so apps or settings that existed before the first run are left alone.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

# ---------------------------------------------------------------- manifest
FLATPAKS=(
  # everyday
  com.vscodium.codium org.mozilla.Thunderbird md.obsidian.Obsidian com.spotify.Client dev.vencord.Vesktop
  org.localsend.localsend_app com.dropbox.Client com.protonvpn.www org.chromium.Chromium
  org.qbittorrent.qBittorrent org.kde.konversation org.raspberrypi.rpi-imager org.fedoraproject.MediaWriter
  net.meshlab.MeshLab com.github.IsmaelMartinez.teams_for_linux
  # creative / 3D
  org.blender.Blender org.freecad.FreeCAD org.inkscape.Inkscape org.gnome.meld com.obsproject.Studio
)
BREWS=(
  # CLI
  bat eza btop glances chezmoi rclone aria2 jq tlrc duf grc jp2a git-lfs htop tree wget sevenzip syncthing cosign codex gh
  # dev stacks
  uv pyenv go node php dotnet postgresql@17 mariadb
)
BOX=kevcops-arch
BOX_PACMAN=(alacritty inter-font ttf-jetbrains-mono ttf-jetbrains-mono-nerd pop-icon-theme intel-oneapi-toolkit)
BOX_AUR=(penguin-mail-bin claude-desktop cursor-bin figma-linux-next-bin figma-linux-font-helper photocraft-bin
         whatsapp-linux-desktop-bin)
BOX_EXPORT=(alacritty "${BOX_AUR[@]}")   # packages whose launchers appear in the app menu
CODIUM_EXTENSIONS=(anthropic.claude-code redhat.vscode-yaml github.vscode-github-actions expo.vscode-expo-tools
                   ms-python.python ms-python.debugpy ms-toolsai.jupyter openai.chatgpt)
THEME=catppuccin
CURSOR=Pop

# ---------------------------------------------------------------- ledger
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/kevcops
LEDGER=$STATE/ledger
DATA=${XDG_DATA_HOME:-$HOME/.local/share}
BREW=/home/linuxbrew/.linuxbrew/bin/brew
mkdir -p "$STATE"; touch "$LEDGER"

say()  { printf '\n==> %s\n' "$*"; }
warn() { printf '  ! %s\n' "$*" >&2; }
owns() { grep -qxF "$1 $2" "$LEDGER"; }
own()  { owns "$1" "$2" || echo "$1 $2" >> "$LEDGER"; }
disown_() { grep -vxF "$1 $2" "$LEDGER" > "$LEDGER.tmp" || true; mv "$LEDGER.tmp" "$LEDGER"; }
inlist() { local x=$1; shift; printf '%s\n' "$@" | grep -qxF "$x"; }
box() { distrobox enter -n "$BOX" -- bash -c "$1"; }

# Copy a bundled asset dir into place, unless something we don't own is already there.
put() {  # put <src> <dest>
  if [[ -e $2 ]] && ! owns path "$2"; then warn "$2 exists and isn't from kevcops; left as is"; return; fi
  mkdir -p "$(dirname "$2")"; rm -rf "$2"; cp -r "$1" "$2"; own path "$2"
}

# Undo one ledger entry.
undo() {
  local kind=$1 id=$2
  case $kind in
    flatpak) flatpak uninstall --user -y --noninteractive "$id" || warn "flatpak $id" ;;
    brew)    "$BREW" uninstall "$id" || warn "brew $id" ;;
    boxpkg)  box "sudo pacman -Rns --noconfirm $id" || warn "box package $id" ;;
    box)     distrobox enter -n "$BOX" -- distrobox-export --delete --app '*' >/dev/null 2>&1 || true
             rm -f "$DATA"/applications/"$BOX"-*.desktop
             distrobox rm -f "$BOX" || warn "distrobox $BOX" ;;
    path)    rm -rf -- "$id" ;;
    pip)     python3 -m pip uninstall -y "$id" >/dev/null || warn "pip $id" ;;
    pods)    systemctl --user disable --now podsd.service 2>/dev/null || true
             rm -rf "$DATA/pods" "$HOME/.config/systemd/user/podsd.service" "$DATA/plasma/plasmoids/com.superwhisper.pods"
             systemctl --user daemon-reload ;;
    claude)  rm -rf "$HOME/.local/bin/claude" "$DATA/claude" ;;   # ~/.claude (settings, logins) is kept
    themer)  systemctl --user disable --now plasma-themer-picker.service 2>/dev/null || true
             rm -rf "$id" "$HOME/.local/bin/themer" ;;
    kdebackup) [[ -f $id ]] && "$id.restore" "$id" || warn "KDE settings backup $id missing" ;;
    nordvpn) sudo systemctl disable --now nordvpnd.socket nordvpnd.service 2>/dev/null || true
             sudo rm -rf /etc/systemd/system/nordvpnd.socket.d /etc/systemd/system/sockets.target.wants/nordvpnd.socket
             sudo gpasswd -d "$USER" nordvpn 2>/dev/null || true
             sudo rpm-ostree uninstall --apply-live nordvpn nordvpn-gui 2>/dev/null ||
               sudo rpm-ostree uninstall nordvpn nordvpn-gui || warn "rpm-ostree uninstall nordvpn"
             sudo rm -f /etc/yum.repos.d/nordvpn.repo ;;
    nordvpn-group) sudo groupdel nordvpn 2>/dev/null || true ;;
  esac
  disown_ "$kind" "$id"
}

# ---------------------------------------------------------------- apply
apply() {
  say "Flatpaks (per user, from Flathub)"
  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  for id in "${FLATPAKS[@]}"; do
    if flatpak info "$id" >/dev/null 2>&1; then owns flatpak "$id" || echo "  $id already installed; not managed"; continue; fi
    flatpak install --user -y --noninteractive flathub "$id" && own flatpak "$id" || warn "flatpak $id failed"
  done

  say "Command-line tools and dev stacks (Homebrew)"
  [[ -x $BREW ]] || { warn "Homebrew isn't set up yet (brew-setup.service runs at first boot); skipping"; BREWS=(); }
  for f in "${BREWS[@]}"; do
    if "$BREW" list --formula "$f" >/dev/null 2>&1; then owns brew "$f" || echo "  $f already installed; not managed"; continue; fi
    "$BREW" install "$f" && own brew "$f" || warn "brew $f failed"
  done

  say "Arch distrobox for apps with no Flatpak ($BOX)"
  if ! distrobox list --no-color 2>/dev/null | grep -qw "$BOX"; then
    distrobox create -Y -n "$BOX" -i docker.io/library/archlinux:latest && own box "$BOX"
  fi
  box "sudo pacman -Syu --needed --noconfirm base-devel git ${BOX_PACMAN[*]}"
  box 'command -v yay >/dev/null || { d=$(mktemp -d) && git clone -q https://aur.archlinux.org/yay-bin.git "$d" && cd "$d" && makepkg -si --noconfirm; }'
  box "yay -S --needed --noconfirm ${BOX_AUR[*]}"
  for p in "${BOX_PACMAN[@]}" "${BOX_AUR[@]}"; do own boxpkg "$p"; done
  for p in "${BOX_EXPORT[@]}"; do
    box "pacman -Qlq $p | grep '^/usr/share/applications/.*\.desktop$'" | while read -r d; do
      box "distrobox-export --app '$d'" >/dev/null || warn "export $d"
    done
  done

  say "Fonts and cursor (Inter, JetBrains Mono, Pop) from the distrobox"
  rm -rf "$DATA/fonts/kevcops"; mkdir -p "$DATA/fonts/kevcops"; own path "$DATA/fonts/kevcops"
  box "pacman -Qlq inter-font ttf-jetbrains-mono ttf-jetbrains-mono-nerd | grep -E '\.(ttf|otf)$' | xargs -r cp -t '$DATA/fonts/kevcops'"
  fc-cache -f "$DATA/fonts/kevcops" >/dev/null
  box "mkdir -p /tmp/pop && cp -r /usr/share/icons/Pop/cursors /usr/share/icons/Pop/index.theme /tmp/pop/" &&
    put /tmp/pop "$DATA/icons/$CURSOR"; rm -rf /tmp/pop

  say "Claude Code (official installer)"
  if command -v claude >/dev/null && ! owns claude -; then echo "  already installed; not managed"
  else curl -fsSL https://claude.ai/install.sh | bash && own claude - || warn "Claude Code failed"; fi

  say "Pods (AirPods widget, official installer)"
  if [[ -d $DATA/pods ]] && ! owns pods -; then echo "  already installed; not managed"
  else curl -fsSL https://github.com/superultrainc/pods/releases/latest/download/install.sh | sh && own pods - || warn "Pods failed"; fi

  say "NordVPN (host daemon, applied live: no restart)"
  if rpm -q nordvpn >/dev/null && ! owns nordvpn -; then echo "  already installed; not managed"
  elif ! owns nordvpn -; then
    # nordvpnd allows users listed in the nordvpn group (it reads the group database, not the login
    # session's groups), so adding the group up front works without logging out. The socket drop-in
    # makes Kevin its owner, so this session can reach it before a re-login picks up the group.
    getent group nordvpn >/dev/null || { sudo groupadd --system nordvpn && own nordvpn-group -; }
    sudo usermod -aG nordvpn "$USER"
    sudo mkdir -p /etc/systemd/system/nordvpnd.socket.d /etc/systemd/system/sockets.target.wants
    printf '[Socket]\nSocketUser=%s\n' "$USER" | sudo tee /etc/systemd/system/nordvpnd.socket.d/kevcops.conf >/dev/null
    # Enable by symlink: the unit file only exists once the package is live (or after a restart).
    sudo ln -sf /usr/lib/systemd/system/nordvpnd.socket /etc/systemd/system/sockets.target.wants/nordvpnd.socket
    sudo tee /etc/yum.repos.d/nordvpn.repo >/dev/null <<'REPO'
[nordvpn]
name=NordVPN
baseurl=https://repo.nordvpn.com/yum/nordvpn/centos/x86_64
enabled=1
gpgcheck=1
gpgkey=https://repo.nordvpn.com/gpg/nordvpn_public.asc
REPO
    if sudo rpm-ostree install --idempotent --apply-live nordvpn nordvpn-gui; then
      own nordvpn -
      sudo systemctl daemon-reload && sudo systemctl start nordvpnd.socket && echo "  NordVPN is ready: nordvpn login"
    elif rpm-ostree status --json | jq -e '.deployments[0].packages | index("nordvpn")' >/dev/null; then
      # Live apply is refused when an OS update is already staged; it starts by itself after the restart.
      own nordvpn -
      echo "  NordVPN is installed and starts by itself after the next restart (an OS update is already waiting)."
    else warn "NordVPN install failed"; fi
  fi

  say "plasma-themer ($THEME)"
  local src=$DATA/plasma-themer-src
  if [[ -d $src/.git ]]; then git -C "$src" pull -q --ff-only || warn "themer update failed"
  else git clone -q https://github.com/envy-vain/plasma-themer "$src" && own themer "$src"; fi
  if ! grep -q '^kdebackup ' "$LEDGER"; then   # snapshot KDE settings once, before kevcops changes any
    "$src/install/backup.sh" kevcops-before
    local b; b=$(ls -1t "$DATA"/plasma-themer/backups/*-kevcops-before.tar.zst | head -n1)
    cp "$src/install/restore.sh" "$b.restore"   # keep the restorer even after the themer is removed
    own kdebackup "$b"
  fi
  python3 -c 'import jinja2' 2>/dev/null || {
    python3 -m pip --version >/dev/null 2>&1 || { python3 -m ensurepip --user >/dev/null && own pip pip; }
    python3 -m pip install --user -q jinja2 && own pip jinja2
  }
  "$src/install.sh" --no-system || warn "themer install reported a problem"
  mkdir -p "$HOME/.config/plasma-themer"; echo "$CURSOR" > "$HOME/.config/plasma-themer/cursor-theme"
  "$HOME/.local/bin/themer" set "$THEME" || warn "themer set $THEME failed"

  say "VSCodium settings and extensions"
  local cs=$HOME/.var/app/com.vscodium.codium/config/VSCodium/User/settings.json
  if [[ ! -e $cs ]]; then
    mkdir -p "$(dirname "$cs")"
    cat > "$cs" <<'JSON'
{
  "workbench.colorTheme": "Catppuccin Mocha",
  "git.autofetch": true,
  "git.enableSmartCommit": true,
  "claudeCode.newLook": true,
  "security.workspace.trust.untrustedFiles": "open",
  "yaml.disableSchemaDetection": ["**/.github/workflows/*.yml", "**/.github/workflows/*.yaml"]
}
JSON
    own path "$cs"
  fi
  for e in "${CODIUM_EXTENSIONS[@]}"; do
    flatpak run com.vscodium.codium --install-extension "$e" >/dev/null 2>&1 || warn "extension $e"
  done

  say "KDE: title bar, effects, widgets, fonts"
  put "$here/assets/aurorae/Orchis-dark" "$DATA/aurorae/themes/Orchis-dark"
  for d in "$here"/assets/kwin/effects/* "$here"/assets/kwin/scripts/*; do
    put "$d" "$DATA/kwin/${d#"$here"/assets/kwin/}"
  done
  put "$here/assets/plasmoids/org.kde.plasma.aiusage" "$DATA/plasma/plasmoids/org.kde.plasma.aiusage"
  kw() { kwriteconfig6 --file "$1" --group "$2" --key "$3" -- "$4"; }
  local D=org.kde.kdecoration2
  kw kwinrc $D library org.kde.kwin.aurorae.v2
  kw kwinrc $D theme __aurorae__svg__Orchis-dark
  kw kwinrc $D BorderSize None
  kw kwinrc $D BorderSizeAuto false
  kw kwinrc $D ButtonsOnLeft ""
  kw kwinrc $D ButtonsOnRight IAX
  for p in blur wobblywindows kinetic_fadingpopups kinetic_maximize slideup terminaltiler; do kw kwinrc Plugins "${p}Enabled" true; done
  for p in fadingpopups maximize scale; do kw kwinrc Plugins "${p}Enabled" false; done
  kw kwinrc Effect-blur BlurStrength 10;   kw kwinrc Effect-blur NoiseStrength 0; kw kwinrc Effect-blur Saturation 282
  kw kwinrc Effect-wobblywindows AdvancedMode true; kw kwinrc Effect-wobblywindows Drag 55
  kw kwinrc Effect-wobblywindows ResizeWobble false
  kw kwinrc Effect-slideup Distance 40;    kw kwinrc Effect-slideup Duration 400
  kw kwinrc Effect-slidingpopups SlideInTime 460; kw kwinrc Effect-slidingpopups SlideOutTime 360
  kw kdeglobals General font "Inter,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  kw kdeglobals General fixed "JetBrains Mono,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  qdbus org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

  say "KDE: dock and top bar"
  local pins=(applications:org.kde.dolphin.desktop preferred://browser)
  local d
  for app in Alacritty io.github.c9dev.PenguinMail; do
    d=$(ls "$DATA"/applications/"$BOX"-*"$app"*.desktop 2>/dev/null | head -n1) && pins+=("applications:$(basename "$d")")
  done
  pins+=(applications:org.mozilla.Thunderbird.desktop applications:systemsettings.desktop
         applications:necd-carestack.desktop applications:com.vscodium.codium.desktop)
  d=$(ls "$DATA"/applications/"$BOX"-*whatsapp*.desktop 2>/dev/null | head -n1) && pins+=("applications:$(basename "$d")")
  pins+=(applications:com.github.IsmaelMartinez.teams_for_linux.desktop)
  local IFS=,
  if qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
       "$(sed "s|@LAUNCHERS@|${pins[*]}|" "$here/layout.js")" >/dev/null; then :
  else warn "couldn't reach Plasma; run 'ujust kevcops' from your desktop session for the dock and top bar"; fi
  unset IFS

  say "Done"
  echo "Undo all of this with: ujust removekevcops"
}

# ---------------------------------------------------------------- reconcile + remove
# Drop what a newer manifest no longer lists (the ledger remembers it even when this file doesn't).
reconcile() {
  local kind id
  while read -r kind id; do
    case $kind in
      flatpak) inlist "$id" "${FLATPAKS[@]}" || { say "No longer listed: $id"; undo flatpak "$id"; } ;;
      brew)    inlist "$id" "${BREWS[@]}"    || { say "No longer listed: $id"; undo brew "$id"; } ;;
      boxpkg)  inlist "$id" "${BOX_PACMAN[@]}" "${BOX_AUR[@]}" || { say "No longer listed: $id"; undo boxpkg "$id"; } ;;
    esac
  done < <(cat "$LEDGER")
}

remove() {
  say "Removing what kevcops installed (newest first)"
  local kind id
  while read -r kind id; do
    [[ $kind == boxpkg ]] && continue   # removing the box removes these
    echo "  - $kind $id"; undo "$kind" "$id"
  done < <(tac "$LEDGER")
  rm -rf "$STATE" "$DATA/kevcops"
  systemctl --user restart plasma-plasmashell.service 2>/dev/null || true
  qdbus org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
  say "Done. Your files, app data and logins were kept."
}

case ${1:-} in
  apply)  apply; reconcile ;;
  remove) remove ;;
  *) echo "usage: $0 apply|remove" >&2; exit 2 ;;
esac
