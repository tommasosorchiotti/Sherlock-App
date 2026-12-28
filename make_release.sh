#!/bin/bash
# Builds a universal Sherlock.app and packs it for a GitHub release.
#
#   ./make_release.sh
#
# Output in release/:
#   Sherlock-<version>.zip         the app, ready to attach to the release
#   Sherlock-<version>.zip.sha256  its SHA-256 checksum, to paste in the release notes
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Support/Info.plist)

./build_app.sh --no-install --universal

mkdir -p release
ZIP="release/Sherlock-$VERSION.zip"
rm -f "$ZIP" "$ZIP.sha256"

# ditto keeps the signature and the bundle structure intact
ditto -c -k --sequesterRsrc --keepParent build/Sherlock.app "$ZIP"

( cd release && shasum -a 256 "Sherlock-$VERSION.zip" > "Sherlock-$VERSION.zip.sha256" )

echo ""
echo "Ready: $ZIP"
echo "SHA-256: $(cut -d' ' -f1 "$ZIP.sha256")"
echo ""
echo "Next: on GitHub, Releases > Draft a new release, tag v$VERSION, attach the zip and paste the checksum."
