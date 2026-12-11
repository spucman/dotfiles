# shellcheck shell=bash
# Sourced helpers that behave the same on macOS /bin/bash 3.2 and Linux bash >= 4.
# No side effects on source: only function definitions.

# resolve_path_var <path>: like resolve_path but stores the result in $RESOLVED (no subshell; one readlink fork per
# symlink hop). Changes directory and restores it, so call it directly, not inside $( ).
resolve_path_var() {
  local p="$1" dir link base hops=0 old="$PWD"

  while [[ -L "$p" ]]; do
    hops=$((hops + 1))
    if [[ $hops -gt 40 ]]; then
      echo "resolve_path: too many symlink levels: $1" >&2
      return 1
    fi
    link="$(readlink "$p")"
    case "$link" in
      /*) p="$link" ;;
      *)
        case "$p" in
          */*) p="${p%/*}/$link" ;;
          *) p="./$link" ;;
        esac
        ;;
    esac
  done

  if [[ -d "$p" ]]; then
    cd -P "$p" >/dev/null 2>&1 || { cd "$old" >/dev/null 2>&1; return 1; }
    RESOLVED="$PWD"
    cd "$old" >/dev/null 2>&1
    return 0
  fi

  case "$p" in
    */*) dir="${p%/*}" base="${p##*/}" ;;
    *) dir="." base="$p" ;;
  esac
  [[ -n "$dir" ]] || dir="/"
  if ! cd -P "$dir" >/dev/null 2>&1; then
    cd "$old" >/dev/null 2>&1
    echo "resolve_path: no such directory for: $1" >&2
    return 1
  fi
  dir="$PWD"
  cd "$old" >/dev/null 2>&1
  RESOLVED="${dir%/}/$base"
}

# resolve_path <path>: prints the physical absolute path, following symlinked files and dirs (no realpath/readlink -f).
# The last component need not exist, its parent dir must.
resolve_path() {
  local RESOLVED

  resolve_path_var "$1" || return 1
  printf '%s\n' "$RESOLVED"
}

# sha256 [file...]: prints the hex digest of the file (or of stdin); shasum on macOS, sha256sum on Linux.
sha256() {
  local out

  if command -v shasum >/dev/null 2>&1; then
    out="$(shasum -a 256 "$@")" || return 1
  elif command -v sha256sum >/dev/null 2>&1; then
    out="$(sha256sum "$@")" || return 1
  else
    echo "sha256: neither shasum nor sha256sum found" >&2
    return 1
  fi
  printf '%s\n' "${out%% *}"
}

# os_arch: the one place that branches on uname. Prints darwin-arm64|darwin-x86_64|linux-x86_64|linux-aarch64.
os_arch() {
  local os arch

  os="$(uname -s)"
  arch="$(uname -m)"
  case "$os-$arch" in
    Darwin-arm64) echo "darwin-arm64" ;;
    Darwin-x86_64) echo "darwin-x86_64" ;;
    Linux-x86_64) echo "linux-x86_64" ;;
    Linux-aarch64) echo "linux-aarch64" ;;
    *)
      echo "os_arch: unsupported platform: $os $arch" >&2
      return 1
      ;;
  esac
}
