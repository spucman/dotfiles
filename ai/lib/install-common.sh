# shellcheck shell=bash
# Sourced by the installers (needs bash 3.2+). Requires portable.sh to be sourced first and IC_REPO (resolved repo
# root) to be set by the caller. A symlink at a destination counts as ours when it points into IC_REPO.
# No side effects on source beyond the state variables below.

IC_CHECK=0
IC_CHANGES=0
IC_CONFLICTS=()

# add_conflict <path> <message>: records the path, prints the message, keeps going so all conflicts get listed.
add_conflict() {
  IC_CONFLICTS+=("$1")
  echo "CONFLICT: $2"
}

# count_change: one write (or, in --check mode, one write that would happen).
count_change() {
  IC_CHANGES=$((IC_CHANGES + 1))
}

# prune_stale_links <dir> <repo-source-dir>: removes dangling links in dir that point into the source dir.
prune_stale_links() {
  local dst_base="$1" src_base="$2" dst target

  for dst in "$dst_base"/*; do
    [[ -L "$dst" ]] || continue

    # live links are the common case: skip them before paying for a readlink fork
    [[ -e "$dst" ]] && continue
    target="$(readlink "$dst")"
    [[ "$target" == "$src_base/"* ]] || continue

    count_change
    if [[ $IC_CHECK -eq 1 ]]; then
      echo "would prune: $dst"
    else
      rm "$dst"
      echo "pruned: $dst"
    fi
  done
}

# link_file <src> <dst>: links dst -> src. Missing source is fatal; a real file or a symlink pointing outside the
# repo at dst is a conflict (recorded, not replaced); a dst that already resolves to src is left alone.
link_file() {
  local src="$1" dst="$2" src_real action RESOLVED target

  if [[ ! -e "$src" ]]; then
    echo "ERROR: source missing: $src" >&2
    exit 1
  fi
  # -ef (same device+inode, symlinks followed) also covers a dst reached through a linked parent dir
  # (e.g. ~/.claude -> repo) without any fork
  if [[ -e "$dst" && "$dst" -ef "$src" ]]; then
    return 0
  fi
  resolve_path_var "$src" || exit 1
  src_real="$RESOLVED"

  if [[ -L "$dst" ]]; then
    target="$(readlink "$dst")"
    if [[ "$target" != "$IC_REPO/"* ]]; then
      add_conflict "$dst" "$dst is a symlink to $target outside the repo — not replaced"
      return 0
    fi
    action="relinked"
  elif [[ -e "$dst" ]]; then
    add_conflict "$dst" "$dst exists and is not a symlink — not replaced"
    return 0
  else
    action="linked"
  fi

  count_change
  if [[ $IC_CHECK -eq 1 ]]; then
    echo "would link: $dst -> $src_real"
    return 0
  fi
  [[ -d "${dst%/*}" ]] || mkdir -p "${dst%/*}"
  ln -sfn "$src_real" "$dst"
  echo "$action: $dst -> $src_real"
}

# bin_install_name <file-name>: sets BIN_NAME to the name a script gets in ~/.local/bin.
bin_install_name() {
  case "$1" in
    jdt-ls) BIN_NAME="jdtls" ;;
    typescript-ls) BIN_NAME="typescript-language-server" ;;
    zoom_update.sh) BIN_NAME="zoom-update" ;;
    *) BIN_NAME="$1" ;;
  esac
}

# link_bin: links scripts/* and ai/bin/* (files only, missing or empty dirs are fine) into ~/.local/bin.
link_bin() {
  local bin_dir="$HOME/.local/bin" src_dir src BIN_NAME

  for src_dir in "$IC_REPO/scripts" "$IC_REPO/ai/bin"; do
    [[ -d "$src_dir" ]] || continue
    prune_stale_links "$bin_dir" "$src_dir"
    for src in "$src_dir"/*; do
      [[ -f "$src" ]] || continue
      bin_install_name "${src##*/}"
      link_file "$src" "$bin_dir/$BIN_NAME"
      [[ -x "$src" ]] || echo "WARN: $src is not executable (chmod +x)" >&2
    done
  done
}

# finish_install: prints all conflicts and exits 1, else a one-line summary.
finish_install() {
  local conflict

  if [[ ${#IC_CONFLICTS[@]} -gt 0 ]]; then
    echo "${#IC_CONFLICTS[@]} conflict(s), left untouched:"
    for conflict in ${IC_CONFLICTS[@]+"${IC_CONFLICTS[@]}"}; do
      echo "  $conflict"
    done
    exit 1
  fi

  if [[ $IC_CHANGES -eq 0 ]]; then
    echo "no changes"
  elif [[ $IC_CHECK -eq 1 ]]; then
    echo "$IC_CHANGES change(s) would be made (--check, nothing written)"
  else
    echo "$IC_CHANGES change(s) made"
  fi
}
