#!/bin/sh
# 3dfetch installer for Linux and macOS.
#
#   curl -fsSL https://raw.githubusercontent.com/Rutytoi220/3dfetch/main/install.sh | sh
#
# Options can be passed through a pipe with `sh -s -- ...`:
#
#   ... | sh -s -- --prefix /usr/local
#   ... | sh -s -- --version v0.5.2
#   ... | sh -s -- --no-verify
#
# Environment: VERSION, PREFIX, BIN_DIR, NO_VERIFY=1, INSTALL_FETCH=auto|always|never
set -eu

REPO="Rutytoi220/3dfetch"
PROG="3dfetch"

die() {
  printf '%s: %s\n' "$PROG" "$*" >&2
  exit 1
}

warn() {
  printf '%s: warning: %s\n' "$PROG" "$*" >&2
}

info() {
  printf '%s: %s\n' "$PROG" "$*" >&2
}

usage() {
  cat <<'EOF'
Install 3dfetch from the latest (or a chosen) GitHub release.

Usage:
  install.sh [options]

Options:
  -v, --version <tag>   Release tag to install (default: latest)
      --prefix <dir>    Install under <dir>/bin (default: ~/.local, or /usr/local as root)
      --bin-dir <dir>   Install directly into <dir>
      --no-verify       Skip SHA256 checksum verification
      --with-fetch      Also install a `fetch` alias/symlink
      --no-fetch        Do not install the `fetch` alias
  -h, --help            Show this help

Examples:
  curl -fsSL https://raw.githubusercontent.com/Rutytoi220/3dfetch/main/install.sh | sh
  curl -fsSL https://raw.githubusercontent.com/Rutytoi220/3dfetch/main/install.sh | sh -s -- --prefix /usr/local
  curl -fsSL https://raw.githubusercontent.com/Rutytoi220/3dfetch/main/install.sh | sh -s -- --version v0.5.2
EOF
}

VERSION="${VERSION:-}"
PREFIX="${PREFIX:-}"
BIN_DIR="${BIN_DIR:-}"
VERIFY=1
[ "${NO_VERIFY:-0}" = "1" ] && VERIFY=0
INSTALL_FETCH="${INSTALL_FETCH:-auto}"

while [ $# -gt 0 ]; do
  case "$1" in
    -v|--version)
      [ $# -ge 2 ] || die "$1 needs a value"
      VERSION="$2"
      shift 2
      ;;
    --prefix)
      [ $# -ge 2 ] || die "$1 needs a value"
      PREFIX="$2"
      shift 2
      ;;
    --bin-dir)
      [ $# -ge 2 ] || die "$1 needs a value"
      BIN_DIR="$2"
      shift 2
      ;;
    --no-verify)
      VERIFY=0
      shift
      ;;
    --with-fetch)
      INSTALL_FETCH=always
      shift
      ;;
    --no-fetch)
      INSTALL_FETCH=never
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown option: $1 (try --help)"
      ;;
  esac
done

command -v curl >/dev/null 2>&1 || die "curl is required"

OS=$(uname -s)
ARCH=$(uname -m)

case "$OS" in
  Linux)
    case "$ARCH" in
      x86_64|amd64) TARGET="linux-x86_64" ;;
      aarch64|arm64) TARGET="linux-aarch64" ;;
      armv7l|armv7|armhf|armv6l) TARGET="linux-armv7" ;;
      *) die "unsupported Linux architecture: $ARCH" ;;
    esac
    ;;
  Darwin)
    case "$ARCH" in
      x86_64|amd64) TARGET="macos-x86_64" ;;
      arm64|aarch64) TARGET="macos-arm64" ;;
      *) die "unsupported macOS architecture: $ARCH" ;;
    esac
    ;;
  *)
    die "unsupported OS: $OS (3dfetch supports Linux and macOS)"
    ;;
esac

ASSET="3dfetch-$TARGET"

if [ -z "$VERSION" ]; then
  info "Looking up the latest release..."
  latest_url=$(curl -fsSL -o /dev/null -w '%{url_effective}' \
    "https://github.com/$REPO/releases/latest") || \
    die "could not determine the latest release"
  VERSION=${latest_url##*/tag/}
  case "$VERSION" in
    ""|releases|latest) die "could not determine the latest release" ;;
  esac
fi

case "$VERSION" in
  v*) ;;
  *) VERSION="v$VERSION" ;;
esac

BASE_URL="https://github.com/$REPO/releases/download/$VERSION"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/3dfetch.XXXXXX") || die "could not create a temp directory"
trap 'rm -rf "$WORK"' EXIT INT HUP TERM

download() {
  curl -fsSL --retry 3 --retry-delay 1 --proto '=https' -o "$2" "$1"
}

info "Downloading $ASSET ($VERSION)..."
download "$BASE_URL/$ASSET" "$WORK/$ASSET" || \
  die "no $ASSET asset for $VERSION. See https://github.com/$REPO/releases"

if [ "$VERIFY" -eq 1 ]; then
  if download "$BASE_URL/SHA256SUMS" "$WORK/SHA256SUMS"; then
    expected=$(grep -E "[[:space:]]${ASSET}\$" "$WORK/SHA256SUMS" | awk '{print $1}' | head -n 1 || true)
    if [ -n "$expected" ]; then
      if command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$WORK/$ASSET" | awk '{print $1}')
      elif command -v shasum >/dev/null 2>&1; then
        actual=$(shasum -a 256 "$WORK/$ASSET" | awk '{print $1}')
      elif command -v openssl >/dev/null 2>&1; then
        actual=$(openssl dgst -sha256 "$WORK/$ASSET" | awk '{print $NF}')
      else
        actual=""
      fi
      if [ -z "$actual" ]; then
        warn "no SHA256 tool found; skipping verification"
      elif [ "$actual" != "$expected" ]; then
        die "checksum verification failed for $ASSET"
      else
        info "Checksum verified."
      fi
    else
      warn "$ASSET is not listed in SHA256SUMS; skipping verification"
    fi
  else
    warn "could not download SHA256SUMS; skipping verification"
  fi
fi

if [ -n "$BIN_DIR" ]; then
  :
elif [ -n "$PREFIX" ]; then
  BIN_DIR="$PREFIX/bin"
elif [ "$(id -u)" -eq 0 ]; then
  BIN_DIR="/usr/local/bin"
else
  BIN_DIR="$HOME/.local/bin"
fi

mkdir -p "$BIN_DIR" 2>/dev/null || \
  die "cannot create $BIN_DIR (try --prefix \"\$HOME/.local\" or run as root)"

if ! install -m 755 "$WORK/$ASSET" "$BIN_DIR/$PROG" 2>/dev/null; then
  die "cannot write to $BIN_DIR (try --prefix /usr/local with sudo)"
fi
info "Installed $BIN_DIR/$PROG"

case "$INSTALL_FETCH" in
  always)
    ln -sf "$PROG" "$BIN_DIR/fetch"
    info "Linked $BIN_DIR/fetch"
    ;;
  auto)
    if [ ! -e "$BIN_DIR/fetch" ] && [ ! -L "$BIN_DIR/fetch" ]; then
      ln -sf "$PROG" "$BIN_DIR/fetch"
      info "Linked $BIN_DIR/fetch (use --no-fetch to skip)"
    fi
    ;;
  never) ;;
esac

case ":${PATH:-}:" in
  *":$BIN_DIR:"*) ;;
  *)
    printf '\n%s: add %s to your PATH:\n  export PATH="%s:$PATH"\n' \
      "$PROG" "$BIN_DIR" "$BIN_DIR" >&2
    ;;
esac

info "Done. Run: $PROG"
