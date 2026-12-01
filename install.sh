#!/bin/bash
# Build and install the squelch backend for the qqq.squelch shell plugin.
#
# The build directory lives outside the plugin folder on purpose: the shell
# watches ~/.config/omarchy/plugins/ and reloads on every file change there.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export CARGO_TARGET_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/squelch/target"

cargo build --release --manifest-path "$here/backend/Cargo.toml"
install -Dm755 "$CARGO_TARGET_DIR/release/squelch" "$HOME/.local/bin/squelch"
echo "Installed $HOME/.local/bin/squelch"

# Stop a running `squelch watch`: it keeps running the old binary, and an old one
# rewrites the watchdog store without the fields it does not know. The shell
# (SquelchService.qml) starts a new one from the installed binary within seconds.
# One-shot verbs catch SIGTERM and finish their step first.
pkill -x squelch || true
# The same for the binary's old name (qnet, until 2026-12-01), and remove it.
pkill -x qnet || true
rm -f "$HOME/.local/bin/qnet"

echo "Restart the shell to load QML changes: omarchy restart shell"
echo "First run: squelch pihole setup <pi-hole-address>   (in a terminal)"
