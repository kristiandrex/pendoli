#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-0.1.0}"
APP_NAME="Pendoli"
BUNDLE_ID="com.kristiandrex.pendoli"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME.dmg"
CASK_PATH="$ROOT_DIR/Casks/pendoli.rb"

cd "$ROOT_DIR"

echo "Building $APP_NAME $VERSION (release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/pendoli"

rm -rf "$DIST_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/$APP_NAME"
chmod +x "$APP_DIR/Contents/MacOS/$APP_NAME"

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

# Build AppIcon.icns from Assets/app-icon.svg when QuickLook rendering is available.
ICON_SVG="$ROOT_DIR/Assets/app-icon.svg"
if [[ -f "$ICON_SVG" ]] && command -v qlmanage >/dev/null 2>&1; then
    ICON_TMP="$(mktemp -d)"
    trap 'rm -rf "$ICON_TMP"' EXIT

    if qlmanage -t -s 1024 -o "$ICON_TMP" "$ICON_SVG" >/dev/null 2>&1; then
        BASE_PNG="$ICON_TMP/app-icon.svg.png"
        if [[ -f "$BASE_PNG" ]]; then
            ICONSET="$ICON_TMP/AppIcon.iconset"
            mkdir -p "$ICONSET"

            for size in 16 32 128 256 512; do
                double=$((size * 2))
                sips -z "$size" "$size" "$BASE_PNG" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
                sips -z "$double" "$double" "$BASE_PNG" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
            done

            iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
        fi
    fi
fi

echo "Signing $APP_NAME.app (ad-hoc)..."
codesign --force --deep --sign - "$APP_DIR"

echo "Creating $APP_NAME.dmg..."
DMG_STAGING="$DIST_DIR/dmg-staging"
mkdir -p "$DMG_STAGING"
cp -R "$APP_DIR" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null

rm -rf "$DMG_STAGING"

SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"

if [[ -f "$CASK_PATH" ]]; then
    sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/" "$CASK_PATH"
    sed -i '' -E "s/^  sha256 \".*\"/  sha256 \"$SHA256\"/" "$CASK_PATH"
fi

echo ""
echo "Done:"
echo "  App:    $APP_DIR"
echo "  DMG:    $DMG_PATH"
echo "  SHA256: $SHA256"
echo ""
echo "Next steps for GitHub Release v$VERSION:"
echo "  1. Upload dist/$APP_NAME.dmg to https://github.com/kristiandrex/pendoli/releases/tag/v$VERSION"
echo "  2. Copy Casks/pendoli.rb to https://github.com/kristiandrex/homebrew-tap"
