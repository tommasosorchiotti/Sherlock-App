#!/bin/bash
# Builds Sherlock and creates build/Sherlock.app, then installs it in /Applications.
# Uses swiftc directly (no Xcode project, no Swift Package Manager).
#
#   ./build_app.sh               build, install in /Applications and open
#   ./build_app.sh --no-install  build only: the app stays in build/Sherlock.app
#   ./build_app.sh --universal   one app for Apple silicon and Intel (used by make_release.sh)
set -euo pipefail
cd "$(dirname "$0")"

INSTALL=1
UNIVERSAL=0
for arg in "$@"; do
  case "$arg" in
    --no-install) INSTALL=0 ;;
    --universal)  UNIVERSAL=1 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done

if ! command -v swiftc >/dev/null 2>&1; then
  echo "Swift is missing. Install the command line tools with: xcode-select --install"
  exit 1
fi

APP="build/Sherlock.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling…"
if [[ $UNIVERSAL -eq 1 ]]; then
  for ARCH in arm64 x86_64; do
    swiftc -O -parse-as-library -target "$ARCH-apple-macosx14.0" \
      Sources/Sherlock/*.swift -o "build/Sherlock-$ARCH"
  done
  lipo -create build/Sherlock-arm64 build/Sherlock-x86_64 -output "$APP/Contents/MacOS/Sherlock"
  rm -f build/Sherlock-arm64 build/Sherlock-x86_64
else
  swiftc -O -parse-as-library \
    -target "$(uname -m)-apple-macosx14.0" \
    Sources/Sherlock/*.swift \
    -o "$APP/Contents/MacOS/Sherlock"
fi

cp Support/Info.plist "$APP/Contents/Info.plist"

# App icon and menu bar icon
iconutil -c icns Support/Assets/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp Support/Assets/MenuBarIcon.png Support/Assets/MenuBarIcon@2x.png "$APP/Contents/Resources/"

# Font: "Not Today, AI" by Tommaso Sorchiotti (see Support/Fonts/LICENSE.txt)
mkdir -p "$APP/Contents/Resources/Fonts"
cp Support/Fonts/*.ttf "$APP/Contents/Resources/Fonts/"

# Local ad-hoc signature: enough to run it on your own Mac.
codesign --force --deep --sign - "$APP"

if [[ $INSTALL -eq 0 ]]; then
  echo ""
  echo "Done: build/Sherlock.app is ready. Open it with: open build/Sherlock.app"
  exit 0
fi

pkill -x Sherlock 2>/dev/null || true
rm -rf /Applications/Sherlock.app
cp -R "$APP" /Applications/
open /Applications/Sherlock.app

echo ""
echo "Done: Sherlock is in Applications and running. Look for the magnifying glass in the menu bar."
