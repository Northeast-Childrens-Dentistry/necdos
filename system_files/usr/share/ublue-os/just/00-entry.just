set allow-duplicate-recipes := true
set ignore-comments := true

_default:
    #!/usr/bin/bash
    ujust --list --list-heading $'Available commands:\n' --list-prefix $' - '

# NECD OS overrides. Recipes defined in this root file win over the imported upstream ones.
# Keep the imports below in sync with upstream's 00-entry.just when the base image changes.

# Not available on NECD OS: it would move this machine off the NECD image
toggle-devmode:
    #!/usr/bin/bash
    echo "Developer mode is not available on NECD OS."

# Not available on NECD OS
devmode:
    #!/usr/bin/bash
    echo "Developer mode is not available on NECD OS."

# Not available on NECD OS: it can switch this machine to a different image
rebase-helper:
    #!/usr/bin/bash
    echo "Switching images is not available on NECD OS. Ask your administrator."

# Release notes are not published
changelogs:
    #!/usr/bin/bash
    echo "No changelog is published. Use: ujust changelogs-fedora"

# Start over with a fresh setup (administrators only). Does NOT securely erase: old files stay on the disk
powerwash:
    #!/usr/bin/bash
    set -eu
    if ! id -nG | tr ' ' '\n' | grep -qx wheel; then
        echo "Only an administrator can reset this computer. Ask your administrator."
        exit 1
    fi
    host=$(hostname)
    cat <<EOF
    WARNING: this starts this computer over with a fresh setup.
      Every user account, file, setting, app and saved login will be gone from
      the new setup. Back up anything you need first.

      This does NOT erase the disk. The old files, including any patient data,
      can still be read from it. Before this computer is sold, given away or
      moved to someone else, reinstall NECD OS from the USB installer instead.
    EOF
    read -rp "Type the computer name ($host) to continue: " answer
    if [ "$answer" != "$host" ]; then
        echo "Cancelled. Nothing was changed."
        exit 1
    fi
    sudo -k  # always ask for the administrator password, even if cached
    sudo bootc install reset --experimental
    echo "Reset prepared. Restart the computer to finish."

# Show a new recovery key for this computer's encrypted disk; the old key stops working (administrators only)
disk-recovery-key:
    #!/usr/bin/bash
    set -eu
    if ! id -nG | tr ' ' '\n' | grep -qx wheel; then
        echo "Only an administrator can do this. Ask your administrator."
        exit 1
    fi
    sudo /usr/libexec/necd/disk-recovery-key

# Install Microsoft's Arial and Times New Roman on this computer (downloads them; administrators only)
install-ms-fonts:
    #!/usr/bin/bash
    set -eu
    if ! id -nG | tr ' ' '\n' | grep -qx wheel; then
        echo "Only an administrator can install fonts. Ask your administrator."
        exit 1
    fi
    # Microsoft's license allows downloading these but not redistributing them, so they are
    # fetched onto this computer and never shipped in the NECD OS image.
    base="https://downloads.sourceforge.net/project/corefonts/the%20fonts/final"
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
    cd "$work"
    curl -fSL -o arial32.exe "$base/arial32.exe"
    curl -fSL -o times32.exe "$base/times32.exe"
    sha256sum -c - <<SUMS
    85297a4d146e9c87ac6f74822734bdee5f4b2a722d7eaa584b7f2cbf76f478f6  arial32.exe
    db56595ec6ef5d3de5c24994f001f03b2a13e37cee27bc25c58f6f43e8f807ab  times32.exe
    SUMS
    cabextract -q -L -F '*.ttf' arial32.exe times32.exe
    sudo install -d /usr/local/share/fonts/necd-ms
    sudo install -m 0644 ./*.ttf /usr/local/share/fonts/necd-ms/
    sudo fc-cache -f /usr/local/share/fonts/necd-ms
    fc-match Arial | grep -qi '^arial' || { echo "Arial was not picked up by the font system."; exit 1; }
    fc-match "Times New Roman" | grep -qi '^times' || { echo "Times New Roman was not picked up by the font system."; exit 1; }
    echo "Installed Arial and Times New Roman. Restart open apps to see them."

# Connect this computer to the NECD mini PC: Tailscale, SSH login and the necd command (fetches the newest tools)
necd-box:
    #!/usr/bin/bash
    exec /usr/libexec/necd/necd-box

[private]
aurora-cli:
    #!/usr/bin/bash
    echo "Not available."

[private]
aurora-fonts:
    #!/usr/bin/bash
    echo "Not available."

[private]
toggle-dinosaurs hemisphere="north":
    #!/usr/bin/bash
    echo "Not available."

[private]
setup-sunshine ACTION="":
    #!/usr/bin/bash
    echo "Not available."

# Imports
import "/usr/share/ublue-os/just/changelog.just"
import "/usr/share/ublue-os/just/system.just"
import "/usr/share/ublue-os/just/apps.just"
import "/usr/share/ublue-os/just/default.just"
import "/usr/share/ublue-os/just/shared.just"
import "/usr/share/ublue-os/just/update.just"
import? "/usr/share/ublue-os/just/60-custom.just"
