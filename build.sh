#!/bin/bash
# Builds Headstart from source.
# Usage: ./build.sh          test, build, install into ~/Applications and open
#        ./build.sh test     tests only
#        ./build.sh dmg      test, then make build/Headstart.dmg for Apple and Intel Macs (needs uv)
#        ./build.sh remove   quits and removes the app, keeping your settings
set -euo pipefail
cd "$(dirname "$0")"

NAME="Headstart"
ID="local.headstart"
VERSION="1.0.0"
MACOS="14.4"
APP="$HOME/Applications/$NAME.app"
AGENT="$HOME/Library/LaunchAgents/$ID.plist"
BUILD="$PWD/build"

stop() {
  launchctl bootout "gui/$UID/$ID" 2>/dev/null || true
  pkill -f "$APP/Contents/MacOS/" 2>/dev/null || true
}

icon() {
  if [[ -f "$BUILD/AppIcon.icns" && "$BUILD/AppIcon.icns" -nt Tools/icon.swift ]]; then return; fi
  swiftc Tools/icon.swift -o "$BUILD/icon"
  "$BUILD/icon" "$BUILD/icon.png"
  mkdir -p "$BUILD/AppIcon.iconset"
  for size in 16 32 128 256 512; do
    sips -z $size $size "$BUILD/icon.png" --out "$BUILD/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$BUILD/icon.png" --out "$BUILD/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$BUILD/AppIcon.iconset" -o "$BUILD/AppIcon.icns"
}

# Usage: bundle <path to the .app> <architecture>...
bundle() {
  local app="$1" slices=() jobs=()
  shift
  for arch in "$@"; do
    swiftc -O -target "$arch-apple-macos$MACOS" Sources/*.swift -o "$BUILD/headstart-$arch" &
    jobs+=($!)
    slices+=("$BUILD/headstart-$arch")
  done
  for job in "${jobs[@]}"; do wait "$job"; done
  icon
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  lipo -create "${slices[@]}" -output "$app/Contents/MacOS/headstart"
  cp "$BUILD/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
  cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleExecutable</key><string>headstart</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MACOS</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Headstart reads your meetings so it can start Granola before each one.</string>
</dict></plist>
PLIST
  # An ad hoc signature, since there is no Apple developer account. A Developer ID and notarization would remove the warning on first open.
  codesign --force --sign - --identifier "$ID" "$app" 2>/dev/null
  codesign --verify --strict "$app"
}

if [[ "${1:-}" == "remove" ]]; then
  stop
  rm -rf "$APP" "$AGENT"
  echo "Removed. Settings are still in ~/.config/headstart"
  exit 0
fi

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Apple's command line tools are needed. Run: xcode-select --install"
  exit 1
fi

mkdir -p "$BUILD" "$HOME/Applications"
swiftc Sources/Rules.swift Sources/Config.swift Sources/Granola.swift Tests/main.swift -o "$BUILD/tests"
"$BUILD/tests"

case "${1:-}" in
  test) ;;
  dmg)
    bundle "$BUILD/release/$NAME.app" arm64 x86_64
    swiftc Tools/dmg-background.swift -o "$BUILD/dmg-background"
    "$BUILD/dmg-background" "$BUILD/background.png" 1
    "$BUILD/dmg-background" "$BUILD/background@2x.png" 2
    tiffutil -cathidpicheck "$BUILD/background.png" "$BUILD/background@2x.png" -out "$BUILD/background.tiff" 2>/dev/null
    rm -f "$BUILD/$NAME.dmg"
    uvx dmgbuild -s Tools/dmg.py -D app="$BUILD/release/$NAME.app" -D icon="$BUILD/AppIcon.icns" \
      -D background="$BUILD/background.tiff" "$NAME" "$BUILD/$NAME.dmg"
    echo "Made: $BUILD/$NAME.dmg"
    ;;
  *)
    bundle "$BUILD/local/$NAME.app" "$(uname -m)"
    stop
    rm -rf "$APP"
    cp -R "$BUILD/local/$NAME.app" "$APP"
    if [[ -f "$AGENT" ]]; then launchctl bootstrap "gui/$UID" "$AGENT"; else open "$APP"; fi
    echo "Installed: $APP"
    ;;
esac
