#!/bin/sh
# Builds ScoobyJellyViewer.app into ~/Applications (Spotlight, Launchpad and `open -a` find it there).
set -e
cd "$(dirname "$0")"
app="$HOME/Applications/ScoobyJellyViewer.app"
mkdir -p "$HOME/Applications"

tmp=$(mktemp -d); mkdir "$tmp/i.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s ../assets/icon-app.png --out "$tmp/i.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) ../assets/icon-app.png --out "$tmp/i.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$tmp/i.iconset" -o "$tmp/app.icns"

rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -swift-version 5 -O app/*.swift -o "$app/Contents/MacOS/ScoobyJellyViewer"
cp "$tmp/app.icns" "$app/Contents/Resources/app.icns"
for k in phone desktop; do  # scrcpy reads <SCRCPY_ICON_DIR>/scrcpy.png (and disconnected.png) for its window/Dock icon
  mkdir -p "$app/Contents/Resources/icon-$k"
  sips -z 256 256 "../assets/icon-$k.png" --out "$app/Contents/Resources/icon-$k/scrcpy.png" >/dev/null
  cp "$app/Contents/Resources/icon-$k/scrcpy.png" "$app/Contents/Resources/icon-$k/disconnected.png"
done
cat > "$app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>ScoobyJellyViewer</string>
  <key>CFBundleIdentifier</key><string>local.scoobyjellyviewer</string>
  <key>CFBundleExecutable</key><string>ScoobyJellyViewer</string>
  <key>CFBundleIconFile</key><string>app.icns</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>2.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSAppleEventsUsageDescription</key><string>Tiles the phone windows into Split View through System Events.</string>
</dict></plist>
EOF
# A stable identity keeps the Accessibility grant across rebuilds (ad hoc signing changes every build); see make-cert.sh.
id=$(security find-identity -p codesigning 2>/dev/null | awk '/"ScoobyJellyViewer Local"/{print $2; exit}')
codesign --force -s "${id:--}" "$app" 2>/dev/null
[ -z "$id" ] && echo "Signed ad hoc: run mac/make-cert.sh once so rebuilds keep the Accessibility permission." 
touch "$app"  # nudge Finder/Dock to pick up the new icon
rm -rf "$tmp"
echo "Built $app"
