#!/usr/bin/env bash
# Links OpenCode config into ~/.config/opencode: skills and agents (one link per entry), rules (one link per file),
# opencode.jsonc, cli.json; also scripts/ + ai/bin into ~/.local/bin.
# Real files and foreign symlinks at a destination are conflicts: all are listed and the script exits 1.
# Usage: install-opencode.sh [--check]   (--check reports what would change and writes nothing)
set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "$0")" && pwd -P)"
# shellcheck source=lib/portable.sh
source "$SCRIPT_DIR/lib/portable.sh"
IC_REPO="$(resolve_path "$SCRIPT_DIR/..")"
# shellcheck source=lib/install-common.sh
source "$SCRIPT_DIR/lib/install-common.sh"
OPENCODE_CONFIG_DIR="$HOME/.config/opencode"

usage() {
  echo "usage: $(basename "$0") [--check]" >&2
  exit 2
}

case "${1:-}" in
  "") ;;
  --check) IC_CHECK=1 ;;
  *) usage ;;
esac
[[ $# -le 1 ]] || usage

# link_category <name> <kind>: kind "any" links every entry (dirs too), kind "file" only regular files.
link_category() {
  local category="$1" kind="$2"
  local src_base="$SCRIPT_DIR/$category"
  local dst_base="$OPENCODE_CONFIG_DIR/$category"
  local src_entry

  [[ -d "$src_base" ]] || return 0

  prune_stale_links "$dst_base" "$src_base"

  for src_entry in "$src_base"/*; do
    [[ -e "$src_entry" ]] || continue
    [[ "$kind" == "any" || -f "$src_entry" ]] || continue
    link_file "$src_entry" "$dst_base/${src_entry##*/}"
  done
}

link_category "skills" "any"
link_category "agents" "any"
link_category "rules" "file"
link_file "$IC_REPO/config/opencode/opencode.jsonc" "$OPENCODE_CONFIG_DIR/opencode.jsonc"
link_file "$IC_REPO/config/opencode/cli.json" "$OPENCODE_CONFIG_DIR/cli.json"
link_bin

finish_install
