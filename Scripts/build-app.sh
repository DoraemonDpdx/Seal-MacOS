#!/bin/bash
# Builds dist/Seal.app, with yt-dlp, the glass icon and the share extension inside.
set -euo pipefail
cd "$(dirname "$0")/.."

# An Apple certificate, if this Mac has one, so Safari accepts the extension. Otherwise "-" (ad hoc).
# SEAL_SIGN_IDENTITY=- signs ad hoc, so that a build to be published carries no personal certificate.
identity=${SEAL_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')}
identity=${identity:--}

Scripts/fetch-ytdlp.sh
swift build -c release

# Assembled out of sight and moved into place once signed: Safari watches the installed app, and blocks
# an extension it happens to read while it is still unsigned.
app=.build/staging/Seal.app
share="$app/Contents/PlugIns/SealShare.appex"
rm -rf .build/staging
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$share/Contents/MacOS"

cp "$(swift build -c release --show-bin-path)/Seal" "$app/Contents/MacOS/Seal"
cp "$(swift build -c release --show-bin-path)/SealBridge" "$app/Contents/MacOS/SealBridge"
# The symbol table records the full source paths of the machine that built them.
strip -S -x "$app/Contents/MacOS/Seal" "$app/Contents/MacOS/SealBridge"
cp Packaging/Info.plist "$app/Contents/Info.plist"
cp vendor/yt-dlp vendor/yt-dlp.version LICENSE "$app/Contents/Resources/"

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

# One copy of the browser extension for each engine, with its manifest, and a package to share.
dark="$app/Contents/Resources/Icon-Dark.png"
for engine in chromium firefox safari; do
    out="$app/Contents/Resources/Extensions/$engine"
    mkdir -p "$out/icons"
    cp Extension/{background.js,content.js,popup.js,popup.html,popup.css} "$out/"
    cp "Extension/manifest.$engine.json" "$out/manifest.json"
    for size in 16 32 48 128; do sips -z $size $size "$dark" --out "$out/icons/$size.png" >/dev/null; done
    case $engine in
        chromium) package=Seal-Chromium.zip ;;
        firefox) package=Seal-Firefox.xpi ;;
        safari) package=Seal-Safari.zip ;;
    esac
    (cd "$out" && zip -qr -X "$OLDPWD/$app/Contents/Resources/$package" .)
done

safari="$app/Contents/PlugIns/SealSafari.appex"
mkdir -p "$safari/Contents/MacOS" "$safari/Contents/Resources"
cp -R "$app/Contents/Resources/Extensions/safari/." "$safari/Contents/Resources/"
cp Packaging/Safari/Info.plist "$safari/Contents/Info.plist"
xcrun swiftc -O -swift-version 5 -parse-as-library -application-extension -module-name SealSafari \
    -target "$(uname -m)-apple-macos26.0" -Xlinker -e -Xlinker _NSExtensionMain \
    -framework AppKit -framework SafariServices Packaging/Safari/SafariWebExtensionHandler.swift \
    -o "$safari/Contents/MacOS/SealSafari"

codesign --force --sign "$identity" --entitlements Packaging/Share/Share.entitlements "$share"
codesign --force --sign "$identity" --entitlements Packaging/Share/Share.entitlements "$safari"
codesign --force --sign "$identity" "$app/Contents/MacOS/SealBridge"
codesign --force --sign "$identity" "$app"
mkdir -p dist
rm -rf dist/Seal.app
mv "$app" dist/Seal.app
echo "Built dist/Seal.app, signed with: ${identity/#-/no certificate (ad hoc)}"

# --install puts it in Applications, where Safari and the share menu find it.
if [[ "${1:-}" == --install ]]; then
    ditto dist/Seal.app /Applications/.Seal-new.app
    rm -rf /Applications/Seal.app
    mv /Applications/.Seal-new.app /Applications/Seal.app
    lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
    "$lsregister" -u "$PWD/dist/Seal.app" 2>/dev/null || true  # fails when it was never registered
    "$lsregister" -f /Applications/Seal.app
    echo "Installed /Applications/Seal.app"
fi
