#!/usr/bin/env bash
# Every login: install Claude Code (CLI) for this user with the official installer if it isn't there yet.
# It lives in ~/.local and updates itself. Runs each login (no version-script) so a first login without
# network is retried; with claude already installed it exits at once.
set -euo pipefail

[[ -x $HOME/.local/bin/claude ]] && exit 0
command -v claude >/dev/null && exit 0
curl -fsSL https://claude.ai/install.sh | bash || true
