#!/bin/bash
# Builds dist/Seal.app, with yt-dlp, the glass icon and the share extension inside.
set -euo pipefail
cd "$(dirname "$0")/.."

Scripts/fetch-ytdlp.sh
swift build -c release

app=dist/Seal.app
share="$app/Contents/PlugIns/SealShare.appex"
rm -rf dist/Seal.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$share/Contents/MacOS"

cp "$(swift build -c release --show-bin-path)/Seal" "$app/Contents/MacOS/Seal"
cp Packaging/Info.plist "$app/Contents/Info.plist"
cp vendor/yt-dlp vendor/yt-dlp.version "$app/Contents/Resources/"

# The Icon Composer file becomes the app icon; flat renders of it let the Dock follow the system theme.
actool_info=$(mktemp)
xcrun actool Packaging/Seal.icon --compile "$app/Contents/Resources" --app-icon Seal \
    --output-partial-info-plist "$actool_info" --platform macosx --minimum-deployment-target 26.0 >/dev/null
ictool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
for pair in Default:Light Dark:Dark; do
    "$ictool" Packaging/Seal.icon --export-image --output-file "$app/Contents/Resources/Icon-${pair#*:}.png" \
        --platform macOS --rendition "${pair%:*}" --width 512 --height 512 --scale 1 >/dev/null
done

xcrun swiftc -O -swift-version 5 -parse-as-library -application-extension -module-name SealShare \
    -target "$(uname -m)-apple-macos26.0" -Xlinker -e -Xlinker _NSExtensionMain \
    -framework Cocoa Packaging/Share/ShareViewController.swift -o "$share/Contents/MacOS/SealShare"
cp Packaging/Share/Info.plist "$share/Contents/Info.plist"

codesign --force --sign - --entitlements Packaging/Share/Share.entitlements "$share"
codesign --force --sign - "$app"
echo "Built $app"
