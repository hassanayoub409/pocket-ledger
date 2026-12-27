#!/usr/bin/env bash
# Builds a release "Pocket Ledger.app" bundle in ./dist.
#
# Usage:
#   scripts/build-app.sh            # version from the VERSION file
#   scripts/build-app.sh 1.2.0      # explicit version
#
# The app is ad-hoc signed so it runs on this Mac. To share it with other
# Macs, sign it with a Developer ID certificate and notarize it.

set -euo pipefail

cd "$(dirname "$0")/.."

VERSION="${1:-$(cat VERSION)}"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
APP="dist/Pocket Ledger.app"

echo "→ Building release binary (version $VERSION, build $BUILD)"
swift build -c release --product PocketLedger
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "→ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/PocketLedger" "$APP/Contents/MacOS/PocketLedger"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"

echo "→ Signing (ad hoc)"
codesign --force --deep --sign - "$APP"

echo "✓ Built $APP"
echo "  Move it to /Applications, or run: open \"$APP\""
