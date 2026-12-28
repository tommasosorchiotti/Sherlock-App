#!/bin/bash
# Redraws the README images from the HTML files in Artwork/source.
# Needs Google Chrome. Run it from the repository root: ./Artwork/render.sh
set -euo pipefail
cd "$(dirname "$0")"

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
if [[ ! -x "$CHROME" ]]; then
  echo "Google Chrome is missing: install it or open the HTML files and take the screenshots by hand."
  exit 1
fi

shot() { # source, output, width, height
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --window-size="$3,$4" --screenshot="$PWD/$2" "file://$PWD/source/$1" >/dev/null 2>&1
  echo "  $2"
}

echo "Drawing:"
shot hero.html   hero.png         2000 1125
shot flow.html   how-it-works.png 2000 760
shot social.html social-large.png 2000 1000
sips -z 640 1280 social-large.png --out social-preview.png >/dev/null
rm -f social-large.png
echo "  social-preview.png"
