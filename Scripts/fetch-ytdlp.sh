#!/bin/bash
# Fetches the official standalone yt-dlp into vendor/, checked against the release's SHA-256 list.
# Delete vendor/ to pick up a newer release.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -x vendor/yt-dlp ]] && exit 0
mkdir -p vendor
base=https://github.com/yt-dlp/yt-dlp/releases/latest/download
curl -fsSL "$base/yt-dlp_macos" -o vendor/yt-dlp.download
curl -fsSL "$base/SHA2-256SUMS" -o vendor/SHA2-256SUMS
want=$(awk '$2 == "yt-dlp_macos" { print $1 }' vendor/SHA2-256SUMS)
got=$(shasum -a 256 vendor/yt-dlp.download | awk '{ print $1 }')
if [[ -z "$want" || "$want" != "$got" ]]; then
    echo "yt-dlp checksum mismatch" >&2
    rm -f vendor/yt-dlp.download
    exit 1
fi
chmod +x vendor/yt-dlp.download
mv vendor/yt-dlp.download vendor/yt-dlp
vendor/yt-dlp --version > vendor/yt-dlp.version
