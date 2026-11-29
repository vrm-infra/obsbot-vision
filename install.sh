#!/bin/sh
# Install the ObsVision helper (the `obsbot` binary) for your user. No sudo, no root.
#
#   curl -fsSL https://vrm-infra.github.io/obsbot-vision/install.sh | sh
#   curl -fsSL https://vrm-infra.github.io/obsbot-vision/install.sh | sh -s -- --uninstall
#
# It downloads the binary for your CPU from the latest release of vrm-infra/obsbot-vision,
# checks its SHA-256 against the release's SHA256SUMS, installs it to ~/.local/bin/obsbot
# and adds the ObsVision launcher to the app grid. The launcher starts the helper with an
# icon in the top bar (obsbot tray). Run `obsbot service install` to start it at every login.
#
# Test hook: OBSBOT_VISION_BASE_URL replaces the release download URL.
set -eu

REPO="vrm-infra/obsbot-vision"
PAGE="https://vrm-infra.github.io/obsbot-vision/"
BASE="${OBSBOT_VISION_BASE_URL:-https://github.com/$REPO/releases/latest/download}"
BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/obsbot"

say() { printf '%s\n' "$*"; }
die() { printf 'obsbot-vision: %s\n' "$*" >&2; exit 1; }

usage() {
    say "Usage: install.sh [--uninstall]"
    say "  (no option)   install or update the helper for your user"
    say "  --uninstall   remove the launcher, stop the service and remove the helper"
}

fetch() { # fetch URL FILE
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -o "$2" "$1" || die "download failed: $1"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$2" "$1" || die "download failed: $1"
    else
        die "curl or wget is needed to download the helper"
    fi
}

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        die "sha256sum is needed to check the download"
    fi
}

uninstall() {
    if [ -x "$BIN" ]; then
        "$BIN" desktop uninstall </dev/null || say "Could not remove the launcher; delete ~/.local/share/applications/obsvision.desktop"
        "$BIN" service uninstall </dev/null || say "Could not remove the service; run: systemctl --user disable --now obsbot.service"
        rm -f "$BIN"
        say "Removed $BIN."
    else
        say "Nothing to remove: $BIN does not exist."
    fi
    say "Your profiles in ~/.config/obsbot are kept. Delete that folder if you do not want them."
}

install_helper() {
    [ "$(uname -s)" = "Linux" ] || die "Linux only. This system is $(uname -s)."
    case "$(uname -m)" in
        x86_64 | amd64) arch="x86_64" ;;
        aarch64 | arm64) arch="aarch64" ;;
        *) die "unsupported CPU $(uname -m): only x86_64 and aarch64 are built" ;;
    esac
    asset="obsbot-linux-$arch"

    tmp="$(mktemp -d)" || die "cannot create a temporary folder"
    trap 'rm -rf "$tmp"' EXIT INT TERM

    say "Downloading $asset ..."
    fetch "$BASE/SHA256SUMS" "$tmp/SHA256SUMS"
    fetch "$BASE/$asset" "$tmp/$asset"

    want="$(awk -v f="$asset" '$2 == f || $2 == "*" f { print $1; exit }' "$tmp/SHA256SUMS")"
    [ -n "$want" ] || die "SHA256SUMS has no entry for $asset"
    got="$(sha256_of "$tmp/$asset")"
    [ "$got" = "$want" ] || die "checksum mismatch for $asset (expected $want, got $got). Nothing was installed."
    say "Checksum OK."

    mkdir -p "$BIN_DIR"
    chmod 0755 "$tmp/$asset"
    mv -f "$tmp/$asset" "$BIN.new"
    mv -f "$BIN.new" "$BIN"
    say "Installed $BIN."

    "$BIN" desktop install </dev/null || say "The helper is installed, but the launcher was not added. Start the helper with: $BIN tray"
    # An update must restart a service that runs the old binary. A new install adds no service.
    if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet obsbot.service; then
        "$BIN" service install </dev/null || say "The service did not restart. Run: systemctl --user restart obsbot.service"
    fi

    case ":$PATH:" in
        *":$BIN_DIR:"*) ;;
        *)
            say ""
            say "Note: $BIN_DIR is not in your PATH, so the 'obsbot' command is not found yet."
            say "The launcher works anyway. To use the command, add this line to ~/.profile and log in again:"
            say "  export PATH=\"\$HOME/.local/bin:\$PATH\""
            ;;
    esac

    say ""
    say "Done. Open ObsVision from the app grid: it starts the helper with an icon in the top bar."
    say "Or run: $BIN tray"
    say "To start the helper at every login instead, run: $BIN service install"
    say "Page: $PAGE"
    say "Remove it again with: curl -fsSL ${PAGE}install.sh | sh -s -- --uninstall"
}

[ "$(id -u)" -ne 0 ] || die "do not run this as root or with sudo: it installs for your user only"

case "${1:-}" in
    "") install_helper ;;
    --uninstall) uninstall ;;
    -h | --help) usage ;;
    *) usage >&2; exit 2 ;;
esac
