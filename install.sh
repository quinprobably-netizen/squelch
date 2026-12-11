#!/usr/bin/env bash
# Build the squelch backend and deploy the thin qqq.squelch QML bundle.
#
# Both the Cargo target directory and the staging directory live under
# ~/.cache/squelch/ so the live ~/.config/omarchy/plugins/qqq.squelch folder
# only ever receives the validated runtime QML/JS/manifest/i18n/assets bundle
# (never backend/, tests/, tools/, docs/, .git/, target/, or backup files).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
plugin_dir="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/qqq.squelch"
bin_dir="$HOME/.local/bin"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/squelch"

if [[ -L "$plugin_dir" ]]; then
  target="$(readlink "$plugin_dir" 2>/dev/null || true)"
  echo "install.sh: refusing to deploy because $plugin_dir is a symlink${target:+ (-> $target)}; remove the symlink first so the target is not modified" >&2
  exit 1
fi

if [[ -e "$plugin_dir" && ! -d "$plugin_dir" ]]; then
  echo "install.sh: refusing to deploy because $plugin_dir exists and is not a directory" >&2
  exit 1
fi

if [[ -e "$plugin_dir" ]] && [[ "$(realpath "$plugin_dir")" == "$here" ]]; then
  echo "install.sh: refusing to deploy from inside the live plugin folder ($plugin_dir); run from a source checkout (e.g. ~/Work/squelch)" >&2
  exit 1
fi

export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$cache_dir/target}"

cargo build --release --manifest-path "$here/backend/Cargo.toml"

mkdir -p "$cache_dir"
stage="$(mktemp -d "$cache_dir/stage.XXXXXX")"
bin_tmp=""
cleanup() {
  rm -rf "$stage"
  if [[ -n "$bin_tmp" ]]; then
    rm -f "$bin_tmp"
  fi
}
trap cleanup EXIT

# Stage ONLY the thin runtime bundle: no backend/, tests/, tools/, docs/,
# .git/, target/, README.md, SPEC.md, install.sh, or backup files.
runtime_files=(
  manifest.json
  qmldir
  Panel.qml
  SquelchService.qml
  Model.js
)
runtime_dirs=(
  assets
  components
  i18n
  lib
  pages
)

for f in "${runtime_files[@]}"; do
  src="$here/$f"
  if [[ -L "$src" || ! -f "$src" ]]; then
    echo "install.sh: missing or non-regular runtime file: $src" >&2
    exit 1
  fi
  install -Dm644 "$src" "$stage/$f"
done

for d in "${runtime_dirs[@]}"; do
  src="$here/$d"
  if [[ -L "$src" || ! -d "$src" ]]; then
    echo "install.sh: missing or non-directory runtime asset dir: $src" >&2
    exit 1
  fi
  bad_link="$(find "$src" -type l -print -quit)"
  if [[ -n "$bad_link" ]]; then
    echo "install.sh: symlink not allowed in runtime bundle: $bad_link" >&2
    exit 1
  fi
  mkdir -p "$stage/$d"
  rsync -rt --chmod=F644,D755 --exclude='*.bak' --exclude='*.bak.*' --exclude='.*.bak*' "$src/" "$stage/$d/"
done

# Validate the staged bundle before mutating the live installation.
omarchy plugin validate "$stage"

# Install the binary atomically with explicit error propagation.
mkdir -p "$bin_dir"
bin_tmp="$(mktemp "$bin_dir/.squelch.XXXXXX")"
install -m755 "$CARGO_TARGET_DIR/release/squelch" "$bin_tmp"
mv -f "$bin_tmp" "$bin_dir/squelch"
bin_tmp=""
echo "Installed $bin_dir/squelch"

# Replace the live plugin folder with the validated thin bundle, pruning any
# stale source/build/test/git files left from earlier full-repo checkouts.
if [[ -L "$plugin_dir" ]]; then
  echo "install.sh: refusing to deploy because $plugin_dir became a symlink" >&2
  exit 1
fi
mkdir -p "$plugin_dir"
rsync -rt --delete --force "$stage/" "$plugin_dir/"
omarchy plugin validate "$plugin_dir"
echo "Deployed thin bundle to $plugin_dir"

# Stop a running `squelch watch`: it keeps running the old binary, and an old one
# rewrites the watchdog store without the fields it does not know. The shell
# (SquelchService.qml) starts a new one from the installed binary within seconds.
# One-shot verbs catch SIGTERM and finish their step first.
pkill -x squelch 2>/dev/null || true
# The same for the binary's old name (qnet), and remove it.
pkill -x qnet 2>/dev/null || true
rm -f "$bin_dir/qnet"

echo "Restart the shell to load QML changes: omarchy restart shell"
echo "First run: squelch pihole setup <pi-hole-address>   (in a terminal)"
