#!/bin/bash
# Builds dist/Seal.app.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
app=dist/Seal.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Seal" "$app/Contents/MacOS/Seal"
cp Packaging/Info.plist "$app/Contents/Info.plist"
cp Packaging/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
echo "Built $app"
