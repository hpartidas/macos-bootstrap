#!/bin/bash
#
# Bootstrap script: downloads this repo and runs macos-setup.sh.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/hpartidas/macos-bootstrap/main/bootstrap.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/hpartidas/macos-bootstrap/main/bootstrap.sh | bash -s -- --upgrade
#
# Safe to run again at any time. Every run fetches the latest version of the
# repo, so re-running is also how you pick up new tools and settings.
#
# Optional environment variables:
#   MACOS_BOOTSTRAP_REPO  GitHub owner/name to install from (for forks)
#   MACOS_BOOTSTRAP_REF   Branch or tag to install from (default: main)
#

set -euo pipefail

export MACOS_BOOTSTRAP_REPO="${MACOS_BOOTSTRAP_REPO:-hpartidas/macos-bootstrap}"
export MACOS_BOOTSTRAP_REF="${MACOS_BOOTSTRAP_REF:-main}"
REPO_URL="https://github.com/${MACOS_BOOTSTRAP_REPO}.git"
TEMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

if ! xcode-select -p &> /dev/null; then
    echo "📦 Xcode Command Line Tools are required (they provide git)."
    xcode-select --install || true
    echo "⚠️  Complete the installation dialog, then run this command again."
    exit 1
fi

echo "📥 Downloading macos-bootstrap ($MACOS_BOOTSTRAP_REPO@$MACOS_BOOTSTRAP_REF)..."
if ! git clone --quiet --depth 1 --branch "$MACOS_BOOTSTRAP_REF" "$REPO_URL" "$TEMP_DIR/repo"; then
    echo "❌ Failed to clone $REPO_URL"
    exit 1
fi

echo "🚀 Running setup script..."
echo ""

# When piped from curl, stdin is the script itself. Reattach the terminal so
# prompts work, but keep going without one (e.g. in CI or over plain ssh).
if { : < /dev/tty; } 2> /dev/null; then
    bash "$TEMP_DIR/repo/macos-setup.sh" "$@" < /dev/tty
else
    bash "$TEMP_DIR/repo/macos-setup.sh" "$@" < /dev/null
fi
