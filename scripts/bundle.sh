#!/bin/bash
# Builds STOPit and wraps the binary in a .app bundle at build/STOPit.app
set -euo pipefail

CONFIG="${1:-release}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

swift build -c "$CONFIG" --product STOPit

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
APP="$ROOT/build/STOPit.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/STOPit" "$APP/Contents/MacOS/STOPit"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

plutil -lint "$APP/Contents/Info.plist" >/dev/null

# Ad-hoc signature keeps macOS happy about the bundle identity; it is not a
# Developer ID signature, so Gatekeeper still warns on downloaded copies.
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || true

echo "Built $APP"
