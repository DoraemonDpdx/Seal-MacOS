#!/bin/bash
# Packs dist/Seal.app into dist/Seal-<version>.dmg with a laid-out installer window.
set -euo pipefail
if [[ "$(uname -s)" != Darwin ]]; then
    echo 'Run this on macOS after building Seal.app.' >&2
    exit 1
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/dist/Seal.app"
output="${1:-}"
if [[ ! -d "$app" ]]; then
    echo 'Build dist/Seal.app with Scripts/build-app.sh first.' >&2
    exit 1
fi
output="${output:-$root/dist/Seal-$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist").dmg}"
mkdir -p "$(dirname "$output")"
stage="$(mktemp -d)"
mount=""
attached=false
cleanup() {
    if $attached && ! hdiutil detach "$mount" >/dev/null; then
        echo "Detach the verification volume at $mount before removing $stage." >&2
        return
    fi
    rm -rf "$stage"
}
trap cleanup EXIT
# dmgbuild needs Python 3.10 or later; the system's python3 is older.
python=$(command -v python3.14 python3.13 python3.12 python3.11 python3.10 | head -1 || true)
"${python:?Install Python 3.10 or later, for example with brew install python}" -m venv "$stage/venv"
"$stage/venv/bin/python" -m pip --disable-pip-version-check install 'dmgbuild==1.6.7'
version=$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
swift "$root/Scripts/make-dmg-background.swift" "$version" "$stage/background@2x.png"
sips -s format tiff "$stage/background@2x.png" --out "$stage/background.tiff" >/dev/null
# Attaches an image where Finder will, at /Volumes/Seal, so the background alias is written for the
# path the person installing sees. A custom mount point gave an alias that Finder on macOS 26 never showed.
attach() {
    local plist="$stage/attach.plist"
    hdiutil attach "$@" -nobrowse -noautoopen -plist > "$plist"
    mount="$(/usr/bin/python3 -c 'import plistlib,sys; print(next(e["mount-point"] for e in plistlib.load(open(sys.argv[1],"rb"))["system-entities"] if "mount-point" in e))' "$plist")"
    attached=true
    if [[ "$mount" != /Volumes/Seal ]]; then
        echo "The image mounted at $mount. Eject any other volume named Seal and build again." >&2
        exit 1
    fi
}
# Build writable, fix the Finder window settings, then compress.
"$stage/venv/bin/dmgbuild" -s "$root/Packaging/dmg/installer.py" -D "app=$app" -D "background=$stage/background.tiff" \
    -D format=UDRW Seal "$stage/Seal-rw.dmg"
attach -readwrite "$stage/Seal-rw.dmg"
"$stage/venv/bin/python" "$root/Packaging/dmg/finish_dmg.py" patch "$mount" Seal
sync
hdiutil detach "$mount" >/dev/null
attached=false
hdiutil convert "$stage/Seal-rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$stage/Seal.dmg" >/dev/null
hdiutil verify "$stage/Seal.dmg"
attach -readonly "$stage/Seal.dmg"
"$stage/venv/bin/python" "$root/Packaging/dmg/finish_dmg.py" verify "$mount" Seal
# Resolve the alias the way Finder does. A wrong answer fails the build; a toolchain that can't run the
# check only warns.
"$stage/venv/bin/python" "$root/Packaging/dmg/finish_dmg.py" alias "$mount" Seal > "$stage/alias.bin"
if resolved="$(swift "$root/Packaging/dmg/resolve_alias.swift" "$stage/alias.bin" 2>"$stage/resolve.log")"; then
    if [[ "$resolved" != /Volumes/Seal/.background/background.tiff ]]; then
        echo "Finder would resolve the background to $resolved" >&2
        exit 1
    fi
    echo "Finder resolves the background to $resolved"
else
    echo "warning: could not resolve the background alias here:" >&2
    cat "$stage/resolve.log" >&2
fi
test -s "$mount/.DS_Store"
test "$(readlink "$mount/Applications")" = /Applications
test -s "$mount/.background/background.tiff"
cmp "$app/Contents/Resources/Seal.icns" "$mount/.VolumeIcon.icns"
cmp "$app/Contents/Resources/Seal.icns" "$mount/Seal.app/Contents/Resources/Seal.icns"
hdiutil detach "$mount" >/dev/null
attached=false
mv -f "$stage/Seal.dmg" "$output"
