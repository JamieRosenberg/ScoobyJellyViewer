#!/bin/sh
# Builds ScoobyJellyViewer.app into ~/Applications (Spotlight, Launchpad and `open -a` find it there).
# Rebuilding re-signs the app, so macOS may ask for Accessibility permission again.
set -e
cd "$(dirname "$0")"
app="$HOME/Applications/ScoobyJellyViewer.app"
mkdir -p "$HOME/Applications"

tmp=$(mktemp -d); mkdir "$tmp/i.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s ../assets/icon.png --out "$tmp/i.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) ../assets/icon.png --out "$tmp/i.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$tmp/i.iconset" -o "$tmp/app.icns"

osacompile -l JavaScript -o "$app" launcher.js
cp status.command "$app/Contents/Resources/"; chmod +x "$app/Contents/Resources/status.command"  # the session window
cp "$tmp/app.icns" "$app/Contents/Resources/applet.icns"
rm -f "$app/Contents/Resources/Assets.car"  # holds the default script icon, which would win over applet.icns
codesign --force -s - "$app" 2>/dev/null
touch "$app"  # nudge Finder/Dock to pick up the new icon
rm -rf "$tmp"
echo "Built $app"
