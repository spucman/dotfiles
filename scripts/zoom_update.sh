#!/usr/bin/env bash
# Updates Zoom from the vendor download on Debian/Ubuntu (.deb, gpg-verified). Linux only.
# Usage: zoom_update.sh [--check-only]
#   --check-only  print the remote version and exit 0 without download, sudo or install.
# Env: ZOOM_VERSION_URL  URL whose redirect target carries the version (default: the package URL; for tests).

set -euo pipefail

UPDATE_DIR="$HOME/.local/share/zoom_update"
VERSIONS_TO_KEEP=3

CURL_OPTS=(--connect-timeout 15 --proto '=https' --proto-redir '=https')

# An overridden ZOOM_VERSION_URL may be file:// (tests), so the https-only restriction is dropped for that lookup only
VERSION_CURL_OPTS=("${CURL_OPTS[@]}")
if [ -n "${ZOOM_VERSION_URL:-}" ]; then
    VERSION_CURL_OPTS=(--connect-timeout 15)
fi

WORK_DIR=""
TMP_DL=""

cleanup() {
    if [ -n "$WORK_DIR" ]; then
        gpgconf --homedir "$WORK_DIR" --kill all >/dev/null 2>&1 || true
        rm -rf "$WORK_DIR"
    fi
    if [ -n "$TMP_DL" ]; then
        rm -f "$TMP_DL"
    fi
}
trap cleanup EXIT

die() {
    echo "$*" >&2
    exit 1
}

# Version from the redirect target of <url> (".../<version>/<file>"), empty if it does not look like a version
remoteVersion() {
    local url=$1 effective ver
    effective=$(curl -sIL "${VERSION_CURL_OPTS[@]}" -o /dev/null -w '%{url_effective}' "$url" || true)
    ver=$(basename "$(dirname "$effective")")
    if [[ "$ver" =~ ^[0-9][0-9.]*$ ]]; then
        echo "$ver"
    fi
}

# BEGIN linux (the only place `sort -V` is allowed)

DEB_URL="https://zoom.us/client/latest/zoom_amd64.deb"
DEB_NAME="${DEB_URL##*/}"
KEY_URL="https://zoom.us/linux/download/pubkey"

# Pinned signing key fingerprints; a new key must be reviewed and added here
KNOWN_KEY_IDS=(
    "84C365D6CC9A4886CA926BCC4F2197399706AC24" # current key, created 2026-01-15
    "AE446BAB33EA9862AA29FC3DDDE0E6222047091F" # retired key, can be dropped once Zoom no longer signs with it
)

renameFile() {
    local deb=$1 version pkg name
    version=$(dpkg -f "$deb" Version) || return 1
    pkg=$(dpkg -f "$deb" Package) || return 1
    if [ -z "$version" ] || [ -z "$pkg" ]; then
        return 1
    fi
    name="${pkg}_${version}_amd64.deb"
    mv "$deb" "$UPDATE_DIR/$name" || return 1
    echo "$UPDATE_DIR/$name"
}

# Kept debs, oldest first
listDebs() {
    local f
    for f in "$UPDATE_DIR"/zoom_*.deb; do
        if [ -e "$f" ]; then
            echo "$f"
        fi
    done | sort -V
}

# Version of the installed zoom package, empty if not installed
installedVersion() {
    local line
    line=$(dpkg-query -W -f='${Status}|${Version}' zoom 2>/dev/null) || return 0
    if [[ "$line" == "install ok installed|"* ]]; then
        echo "${line#*|}"
    fi
}

# Fingerprints of all primary keys in the fetched key file
KEY_FPRS=()

# Checks the deb signature against the pinned keys; sets SIG_FPR
verifyDeb() {
    local deb=$1 status line fpr
    SIG_FPR=""

    status=$(gpg --batch --status-fd 1 --verify "$deb") || return 1

    if grep -Eq '^\[GNUPG:\] (EXPKEYSIG|REVKEYSIG|EXPSIG|BADSIG|ERRSIG) ' <<<"$status"; then
        return 1
    fi
    if ! grep -q '^\[GNUPG:\] GOODSIG ' <<<"$status"; then
        return 1
    fi

    # Last VALIDSIG field is the primary key fingerprint
    line=$(awk '$2 == "VALIDSIG" { print $NF }' <<<"$status")
    for fpr in ${KEY_FPRS[@]+"${KEY_FPRS[@]}"}; do
        if [ "$line" = "$fpr" ]; then
            SIG_FPR=$fpr
            return 0
        fi
    done
    return 1
}

# Fetches the signing key into KEY_FPRS and requires every fingerprint to be pinned
fetchAndPinKey() {
    local key_file="$WORK_DIR/zoom.asc" import_out fpr id known

    curl -sS --fail -L "${CURL_OPTS[@]}" -o "$key_file" "$KEY_URL"

    if ! grep -q -- '^-----BEGIN PGP PUBLIC KEY BLOCK-----' "$key_file"; then
        die "Downloaded file from $KEY_URL is not a PGP public key."
    fi

    if ! import_out=$(gpg --batch --import "$key_file" 2>&1); then
        echo "$import_out" >&2
        die "Failed to import Zoom signing key."
    fi

    while IFS= read -r fpr; do
        KEY_FPRS+=("$fpr")
    done < <(gpg --batch --with-colons --fingerprint |
        awk -F: '$1 == "pub" { p = 1; next } p && $1 == "fpr" { print $10; p = 0 }')

    if [ "${#KEY_FPRS[@]}" -eq 0 ]; then
        die "No key found in the file from $KEY_URL."
    fi

    for fpr in "${KEY_FPRS[@]}"; do
        known=0
        for id in "${KNOWN_KEY_IDS[@]}"; do
            if [ "$id" = "$fpr" ]; then
                known=1
            fi
        done
        if [ "$known" -ne 1 ]; then
            echo "Zoom signing key '${fpr}' is not in KNOWN_KEY_IDS." >&2
            die "Review the new fingerprint and add it to KNOWN_KEY_IDS in $0."
        fi
    done
}

linux_main() {
    local f i new_file="" remote_ver installed_ver local_ver last_deb debs=()

    if ! command -v dpkg >/dev/null; then
        die "dpkg not found, this script only supports Debian/Ubuntu."
    fi

    if ! (command -v gpg && command -v curl) >/dev/null; then
        echo Some required packages are missing, installing ...
        sudo apt install -y gpg curl
    fi

    mkdir -p -m 700 "$UPDATE_DIR"

    WORK_DIR=$(mktemp -d)
    chmod 700 "$WORK_DIR"
    TMP_DL=$(mktemp "$UPDATE_DIR/.download.XXXXXX")

    # Hermetic gpg: never touches the user's keyring
    export GNUPGHOME="$WORK_DIR"

    # Clean up from earlier versions
    if [ -f "$UPDATE_DIR/$DEB_NAME" ]; then
        if ! renameFile "$UPDATE_DIR/$DEB_NAME" >/dev/null; then
            echo "Ignoring corrupt legacy file '$UPDATE_DIR/$DEB_NAME', renaming to .bad" >&2
            mv "$UPDATE_DIR/$DEB_NAME" "$UPDATE_DIR/$DEB_NAME.bad"
        fi
    fi

    # Check for a newer version

    remote_ver=$(remoteVersion "${ZOOM_VERSION_URL:-$DEB_URL}")

    # If Zoom's dpkg Version format differs from the URL version, the comparison
    # reports "older" and we fall through to the download (never a wrong skip)
    if [ -n "$remote_ver" ]; then
        installed_ver=$(installedVersion)
        if [ -n "$installed_ver" ] && dpkg --compare-versions "$installed_ver" ge "$remote_ver"; then
            echo "No new version available."
            exit 0
        fi

        # Reuse a stored, previously verified deb that is not installed yet
        while IFS= read -r f; do
            debs+=("$f")
        done < <(listDebs)

        if [ "${#debs[@]}" -gt 0 ]; then
            last_deb="${debs[${#debs[@]} - 1]}"
            local_ver=$(basename "$last_deb" _amd64.deb)
            local_ver="${local_ver#zoom_}"
            if [ -f "$last_deb.fpr" ] && dpkg --compare-versions "$local_ver" ge "$remote_ver"; then
                echo "Using stored package: $last_deb"
                new_file=$last_deb
            fi
        fi
    fi

    if [ -z "$new_file" ]; then
        curl -# --fail -L "${CURL_OPTS[@]}" -o "$TMP_DL" "$DEB_URL"

        fetchAndPinKey

        if ! verifyDeb "$TMP_DL"; then
            echo "Failed to verify package! Renaming to avoid accidental use." >&2
            mv "$TMP_DL" "$UPDATE_DIR/$DEB_NAME.bad"
            TMP_DL=""
            exit 1
        fi

        new_file=$(renameFile "$TMP_DL") || die "Failed to read package metadata of the download."
        TMP_DL=""
        echo "$SIG_FPR" >"$new_file.fpr"
    fi

    # The stored file and its .fpr marker are user-writable: verify again right before sudo
    if [ "${#KEY_FPRS[@]}" -eq 0 ]; then
        fetchAndPinKey
    fi
    verifyDeb "$new_file" || die "Signature check of '$new_file' failed right before install; refusing to run sudo."

    echo "Trying to install new file: 'sudo dpkg -i -E -G \"${new_file}\"'"
    sudo dpkg -i -E -G "$new_file"

    # Keep the newest VERSIONS_TO_KEEP debs
    debs=()
    while IFS= read -r f; do
        debs+=("$f")
    done < <(listDebs)

    for ((i = 0; i < ${#debs[@]} - VERSIONS_TO_KEEP; i++)); do
        rm -f "${debs[i]}" "${debs[i]}.fpr"
    done
}

# END linux

main() {
    local check_only=0 os version_url

    while [ "$#" -gt 0 ]; do
        case "$1" in
            --check-only) check_only=1 ;;
            *) die "Usage: $0 [--check-only]" ;;
        esac
        shift
    done

    # The one place that branches on the OS
    os=$(uname -s)
    case "$os" in
        Linux) version_url="${ZOOM_VERSION_URL:-$DEB_URL}" ;;
        *) die "zoom-update supports Linux (deb-based) only" ;;
    esac

    if [ "$check_only" -eq 1 ]; then
        command -v curl >/dev/null || die "curl not found."
        REMOTE_VER=$(remoteVersion "$version_url")
        if [ -z "$REMOTE_VER" ]; then
            die "Could not determine the remote Zoom version."
        fi
        echo "$REMOTE_VER"
        exit 0
    fi

    linux_main
}

main "$@"
