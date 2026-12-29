#!/usr/bin/bash
# Kevin's personal setup on NECD OS: apps, KDE look (dock, top bar, title bar) and tools.
# Usage: kevcops.sh apply | remove
# Run through `ujust kevcops` / `ujust removekevcops`, which fetch the newest copy of this file.
#
# Order of preference for apps: Flatpak (Flathub, then a release bundle) > RPM (rpm-ostree, applied live)
# > anything else (AppImage, per-user installer). CLI tools come from Homebrew.
# Everything installed here is written to a ledger, and `remove` undoes only ledger entries, newest
# first, so apps or settings that existed before the first run are left alone.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

# ---------------------------------------------------------------- manifest
FLATPAKS=(
  # everyday
  com.vscodium.codium md.obsidian.Obsidian com.spotify.Client
  org.localsend.localsend_app net.meshlab.MeshLab com.github.IsmaelMartinez.teams_for_linux
  # creative
  com.obsproject.Studio
)
BREWS=(bat eza btop jq git-lfs tree wget codex gh uv)   # anything else: brew install it when it's needed
# Flatpak bundles from GitHub releases (not on Flathub): app id|repo|asset regex
BUNDLES=(
  "ai.storyteller.photocraft|storytold/photocraft|linux-x86_64\\.flatpak$"
  "app.borys.FigmaLinuxNext|arximus88/figma-linux-next|linux_x64\\.flatpak$"
  # serves local fonts to Figma (browser and figma-linux-next) on 127.0.0.1:44950
  "io.github.hominluo.FigmaFontAgent|hominluo/figma-font-installer-for-linux|x86_64\\.flatpak$"
)
# Layered with rpm-ostree --apply-live (no restart). Repo packages update with the OS.
REPO_RPMS=(alacritty rsms-inter-fonts jetbrains-mono-fonts-all pop-icon-theme)
# Standalone RPMs (no repo): name|source. Each run installs a newer release if there is one.
URL_RPMS=(
  "penguin-mail|github:c9dev/penguin-mail:x86_64\\.rpm$"   # RPM, not the Flatpak bundle: agents need the host
)
WHATSAPP=xeco23/WasIstLos   # archived 2024 and gone from Flathub: only an AppImage is left
NERD_FONT=JetBrainsMono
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
fetch() { curl -fL --retry 3 -o "$2" "$1"; }   # curl's meter shows progress and speed
gh_asset() {  # newest release asset of <repo> whose name matches <regex>
  curl -fsSL "https://api.github.com/repos/$1/releases/latest" |
    jq -r --arg re "$2" '[.assets[] | select(.name|test($re)) | .browser_download_url][0] // empty'
}
resolve() {  # source -> concrete download URL (redirects followed, so it names the version)
  if [[ $1 == github:* ]]; then IFS=: read -r _ repo re <<<"$1"; gh_asset "$repo" "$re"
  else curl -fsIL -o /dev/null -w '%{url_effective}' "$1"; fi
}
src_is() { [[ $(cat "$STATE/src-$1" 2>/dev/null) == "$2" ]]; }   # last installed download of <name>
bundle_ids() { local b; for b in "${BUNDLES[@]}"; do echo "${b%%|*}"; done; }
RPM_REMOVE=()
flush_rpms() {  # one rpm-ostree transaction for every queued removal
  ((${#RPM_REMOVE[@]})) || return 0
  sudo rpm-ostree uninstall --apply-live "${RPM_REMOVE[@]}" 2>/dev/null ||
    { sudo rpm-ostree uninstall "${RPM_REMOVE[@]}" && echo "  ${RPM_REMOVE[*]}: removed after the next restart"; } ||
    warn "rpm-ostree uninstall ${RPM_REMOVE[*]}"
  RPM_REMOVE=()
}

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
    rpm)     RPM_REMOVE+=("$id"); rm -f "$STATE/src-$id" ;;   # flush_rpms removes them together
    path)    rm -rf -- "$id" ;;
    pip)     python3 -m pip uninstall -y "$id" >/dev/null || warn "pip $id" ;;
    pods)    systemctl --user disable --now podsd.service 2>/dev/null || true
             rm -rf "$DATA/pods" "$HOME/.config/systemd/user/podsd.service" "$DATA/plasma/plasmoids/com.superwhisper.pods"
             systemctl --user daemon-reload ;;
    claude)  rm -rf "$HOME/.local/bin/claude" "$DATA/claude" ;;   # ~/.claude (settings, logins) is kept
    themer)  systemctl --user disable --now plasma-themer-picker.service 2>/dev/null || true
             rm -rf "$id" "$HOME/.local/bin/themer" ;;
    kdebackup) [[ -f $id ]] && "$id.restore" "$id" || warn "KDE settings backup $id missing" ;;
    nordvpn-setup) sudo systemctl disable --now nordvpnd.socket nordvpnd.service 2>/dev/null || true
             sudo rm -rf /etc/systemd/system/nordvpnd.socket.d /etc/systemd/system/sockets.target.wants/nordvpnd.socket
             sudo gpasswd -d "$USER" nordvpn 2>/dev/null || true
             sudo rm -f /etc/yum.repos.d/nordvpn.repo ;;
    nordvpn-group) sudo groupdel nordvpn 2>/dev/null || true ;;
  esac
  disown_ "$kind" "$id"
}

# ---------------------------------------------------------------- apply
apply() {
  # Ask for the password once, up front, and keep sudo valid for the whole run (downloads outlast its timeout).
  echo "kevcops needs your password once for system packages."
  sudo -v
  ( while sleep 50; do sudo -n -v 2>/dev/null || exit; done ) & KEEPALIVE=$!
  mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}"
  TMPD=$(mktemp -d -p "${XDG_CACHE_HOME:-$HOME/.cache}")   # not /tmp (RAM-backed): downloads can be large
  trap 'kill "${KEEPALIVE:-}" 2>/dev/null; rm -rf "${TMPD:-}"' EXIT
  local tmp=$TMPD

  say "Flatpaks (per user, from Flathub)"
  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  local want=()
  for id in "${FLATPAKS[@]}"; do
    if flatpak info "$id" >/dev/null 2>&1; then owns flatpak "$id" || echo "  $id already installed; not managed"; continue; fi
    want+=("$id")
  done
  if ((${#want[@]})); then   # one transaction: shared runtimes download once
    flatpak install --user -y --noninteractive flathub "${want[@]}" || warn "some Flatpaks failed"
    for id in "${want[@]}"; do flatpak info "$id" >/dev/null 2>&1 && own flatpak "$id" || warn "flatpak $id failed"; done
  fi

  say "Command-line tools and dev stacks (Homebrew)"
  [[ -x $BREW ]] || { warn "Homebrew isn't set up yet (brew-setup.service runs at first boot); skipping"; BREWS=(); }
  want=()   # `brew list` without --formula: some of these are casks (codex)
  for f in "${BREWS[@]}"; do
    if "$BREW" list "$f" >/dev/null 2>&1; then owns brew "$f" || echo "  $f already installed; not managed"; continue; fi
    want+=("$f")
  done
  if ((${#want[@]})); then   # one call; HOMEBREW_ASK (set by the base image) would stop for y/n on every formula
    env -u HOMEBREW_ASK HOMEBREW_NO_ENV_HINTS=1 NONINTERACTIVE=1 "$BREW" install "${want[@]}" </dev/null ||
      warn "some formulas failed"
    for f in "${want[@]}"; do "$BREW" list "$f" >/dev/null 2>&1 && own brew "$f" || warn "brew $f failed"; done
  fi

  say "Flatpak bundles from GitHub releases"
  local b id repo re url
  for b in "${BUNDLES[@]}"; do
    IFS='|' read -r id repo re <<<"$b"
    if flatpak info "$id" >/dev/null 2>&1 && ! owns flatpak "$id"; then echo "  $id already installed; not managed"; continue; fi
    url=$(gh_asset "$repo" "$re") && [[ -n $url ]] || { warn "no release found for $repo"; continue; }
    src_is "$id" "$url" && continue
    fetch "$url" "$tmp/$id.flatpak" &&
      flatpak install --user -y --noninteractive --reinstall --bundle "$tmp/$id.flatpak" &&
      { own flatpak "$id"; echo "$url" > "$STATE/src-$id"; } || warn "$id failed"
  done

  say "System packages (rpm-ostree, applied live: no restart)"
  if ! rpm -q nordvpn >/dev/null; then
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
    own nordvpn-setup -
  fi
  local add=() names=() swap=() p name src
  for p in "${REPO_RPMS[@]}" nordvpn nordvpn-gui; do
    if rpm -q "$p" >/dev/null; then owns rpm "$p" || echo "  $p already installed; not managed"
    else add+=("$p"); names+=("$p"); fi
  done
  for p in "${URL_RPMS[@]}"; do
    IFS='|' read -r name src <<<"$p"
    if rpm -q "$name" >/dev/null && ! owns rpm "$name"; then echo "  $name already installed; not managed"; continue; fi
    url=$(resolve "$src") && [[ -n $url ]] || { warn "can't find the newest $name"; continue; }
    src_is "$name" "$url" && continue
    fetch "$url" "$tmp/$name.rpm" || { warn "$name download failed"; continue; }
    rpm -q "$name" >/dev/null && swap+=("$name")
    add+=("$tmp/$name.rpm"); names+=("$name"); echo "$url" > "$tmp/$name.src"
  done
  local live=0 ok=0
  if ((${#swap[@]})); then   # upgrading a standalone RPM can't be applied live
    local args=(); for p in "${add[@]}"; do args+=("--install=$p"); done
    sudo rpm-ostree uninstall "${swap[@]}" "${args[@]}" && ok=1
  elif ((${#add[@]})); then
    if sudo rpm-ostree install -y --idempotent --apply-live "${add[@]}"; then ok=1 live=1
    # Live apply is refused when an OS update is already staged or a package changes an existing
    # directory ("Changed directories are not supported yet"); then it all lands at the next restart.
    elif sudo rpm-ostree install -y --idempotent "${add[@]}"; then ok=1; fi
  fi
  if ((ok)); then
    for name in "${names[@]}"; do
      own rpm "$name"; [[ -f $tmp/$name.src ]] && mv "$tmp/$name.src" "$STATE/src-$name"
    done
    if ((live)); then
      inlist nordvpn "${names[@]}" && sudo systemctl daemon-reload && sudo systemctl start nordvpnd.socket &&
        echo "  NordVPN is ready: nordvpn login"
    else echo "  These apply at the next restart: ${names[*]}"; fi
  elif ((${#add[@]})); then warn "rpm-ostree install failed: ${names[*]}"; fi

  say "WhatsApp: WasIstLos (AppImage, unpacked per user)"
  local wa=$DATA/wasistlos desk=$DATA/applications/wasistlos.desktop
  if [[ -e $wa ]] && ! owns path "$wa"; then echo "  already installed; not managed"
  elif url=$(gh_asset "$WHATSAPP" 'x86_64\.AppImage$') && [[ -n $url ]] && ! src_is wasistlos "$url"; then
    fetch "$url" "$tmp/wa.AppImage" && chmod +x "$tmp/wa.AppImage" &&
      (cd "$tmp" && ./wa.AppImage --appimage-extract >/dev/null) && {
        rm -rf "$wa"; mv "$tmp/squashfs-root" "$wa"; own path "$wa"
        local icon; icon=$(ls "$wa"/*.png "$wa"/*.svg 2>/dev/null | head -n1)
        mkdir -p "$DATA/applications"
        printf '[Desktop Entry]\nType=Application\nName=WhatsApp\nGenericName=WasIstLos\nExec=%s/AppRun %%U\nIcon=%s\nCategories=Network;Chat;\n' \
          "$wa" "${icon:-whatsapp}" > "$desk"
        own path "$desk"; echo "$url" > "$STATE/src-wasistlos"
      } || warn "WasIstLos failed"
  fi

  say "Figma font agent: start now and with every login"
  local fa=io.github.hominluo.FigmaFontAgent auto=$HOME/.config/autostart/io.github.hominluo.FigmaFontAgent.desktop
  if owns flatpak "$fa"; then
    [[ -e $auto ]] || { mkdir -p "$(dirname "$auto")"
      cp "$DATA/flatpak/exports/share/applications/$fa.desktop" "$auto" && own path "$auto"; }
    curl -fs -o /dev/null http://127.0.0.1:44950/figma/version || setsid -f flatpak run "$fa" >/dev/null 2>&1
    echo "  Connect Figma once per browser: see github.com/hominluo/figma-font-installer-for-linux#use-it-with-figma"
  fi

  say "$NERD_FONT Nerd Font"
  local fonts=$DATA/fonts/kevcops
  if url=$(gh_asset ryanoasis/nerd-fonts "^$NERD_FONT\\.tar\\.xz$") && [[ -n $url ]] && ! src_is nerdfont "$url"; then
    fetch "$url" "$tmp/nf.tar.xz" && rm -rf "$fonts" && mkdir -p "$fonts" && tar xJf "$tmp/nf.tar.xz" -C "$fonts" &&
      { own path "$fonts"; fc-cache -f "$fonts" >/dev/null; echo "$url" > "$STATE/src-nerdfont"; } || warn "Nerd Font failed"
  fi

  say "Pods (AirPods widget, official installer)"
  if [[ -d $DATA/pods ]] && ! owns pods -; then echo "  already installed; not managed"
  else curl -fsSL https://github.com/superultrainc/pods/releases/latest/download/install.sh | sh && own pods - || warn "Pods failed"; fi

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
  # The Flatpak has no `codium` command, and plasma-themer calls VSCodium "not installed" without one.
  local cb=$HOME/.local/bin/codium
  export PATH=$HOME/.local/bin:$PATH
  if ! command -v codium >/dev/null; then
    mkdir -p "$(dirname "$cb")"
    printf '#!/bin/sh\nexec flatpak run com.vscodium.codium "$@"\n' > "$cb"; chmod +x "$cb"; own path "$cb"
  fi

  say "plasma-themer ($THEME)"
  local src=$DATA/plasma-themer-src
  if [[ -d $src/.git ]]; then git -C "$src" checkout -q -- bin/themer; git -C "$src" pull -q --ff-only || warn "themer update failed"
  else git clone -q https://github.com/envy-vain/plasma-themer "$src" && own themer "$src"; fi
  # Python 3.14+ worker processes re-import bin/themer; without this guard its setup crashes. Drop once upstream has it.
  grep -q __main__ "$src/bin/themer" || sed -i 's/^sys\.exit(main())$/if __name__ == "__main__":\n    sys.exit(main())/' "$src/bin/themer"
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
  # The themer adds its own fastfetch config, which hides the NECD logo. Point at the system one instead: the
  # themer leaves any existing link alone. A config you wrote yourself is kept.
  local ff=$HOME/.config/fastfetch/config.jsonc
  if [[ $(readlink "$ff") == */plasma-themer/* || ( ! -e $ff && ! -L $ff ) ]]; then
    mkdir -p "$(dirname "$ff")"; ln -sfn /etc/xdg/fastfetch/config.jsonc "$ff"; own path "$ff"
  fi
  # Big enough for the welcome banner plus the whole fastfetch logo and info. Sizes you set yourself are kept.
  local al=$HOME/.config/alacritty/alacritty.toml size='dimensions = { columns = 110, lines = 38 }'
  if [[ -f $al ]] && ! grep -qE '^\[window\.dimensions\]|^ *(window\.)?dimensions' "$al"; then
    if grep -q '^\[window\]' "$al"; then sed -i "/^\[window\]/a $size" "$al"; else printf '\n[window]\n%s\n' "$size" >> "$al"; fi
  fi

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
  qdbus-qt6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

  say "KDE: dock and top bar"
  local pins=(applications:org.kde.dolphin.desktop applications:com.google.Chrome.desktop)
  pins+=(applications:Alacritty.desktop)   # may only exist after the restart that finishes the RPMs
  pins+=(applications:io.github.c9dev.PenguinMail.desktop)
  pins+=(applications:org.mozilla.thunderbird_esr.desktop applications:systemsettings.desktop
         applications:necd-carestack.desktop applications:com.vscodium.codium.desktop)
  pins+=(applications:wasistlos.desktop)
  pins+=(applications:com.github.IsmaelMartinez.teams_for_linux.desktop)
  local IFS=,
  if qdbus-qt6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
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
      flatpak)
        inlist "$id" "${FLATPAKS[@]}" $(bundle_ids) && continue
        if [[ $id == org.mozilla.Thunderbird ]]; then
          # Now preinstalled for everyone (as org.mozilla.thunderbird_esr, which Flathub rebased it to). Drop
          # this user copy once the shared one is there; mail and settings in ~/.var/app are shared by both.
          flatpak info --system org.mozilla.thunderbird_esr >/dev/null 2>&1 || continue
          say "Thunderbird is now preinstalled: removing your own copy"
          flatpak uninstall --user -y --noninteractive org.mozilla.thunderbird_esr 2>/dev/null || true
          flatpak uninstall --user -y --noninteractive "$id" 2>/dev/null || true
        else say "No longer listed: $id"; undo flatpak "$id"; fi
        disown_ flatpak "$id" ;;
      brew)    inlist "$id" "${BREWS[@]}"    || { say "No longer listed: $id"; undo brew "$id"; disown_ brew "$id"; } ;;
      rpm)     inlist "$id" "${REPO_RPMS[@]}" nordvpn nordvpn-gui "${URL_RPMS[@]%%|*}" || { say "No longer listed: $id"; undo rpm "$id"; disown_ rpm "$id"; } ;;
      claude)  disown_ claude - ;;   # now installed for every user at login (user-setup hook), so keep it
    esac
  done < <(cat "$LEDGER")
  flush_rpms
  [[ -x $BREW ]] && "$BREW" autoremove >/dev/null 2>&1 || true   # dependencies of formulas just removed
}

remove() {
  say "Removing what kevcops installed (newest first)"
  local kind id
  while read -r kind id; do
    echo "  - $kind $id"; undo "$kind" "$id"
  done < <(tac "$LEDGER")
  flush_rpms
  rm -rf "$STATE" "$DATA/kevcops"
  systemctl --user restart plasma-plasmashell.service 2>/dev/null || true
  qdbus-qt6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
  say "Done. Your files, app data and logins were kept."
}

case ${1:-} in
  apply)  apply; reconcile ;;
  remove) remove ;;
  *) echo "usage: $0 apply|remove" >&2; exit 2 ;;
esac
