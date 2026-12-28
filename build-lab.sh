#!/bin/zsh
# Construit une version de laboratoire côte à côte : identifiant, dossier de support
# et service Trousseau distincts. Ne touche jamais à l'installation stable guez.app.
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="guez-lab"
DIST="dist-lab"
APP="$DIST/$APP_NAME.app"
CONTENTS="$APP/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

mkdir -p "$DIST"

ARCH="$(uname -m)"
swiftc \
    -O \
    -swift-version 5 \
    -target "$ARCH-apple-macos14.0" \
    -D GUEZ_LAB \
    -framework AppKit \
    -framework SwiftUI \
    -framework Combine \
    -framework ServiceManagement \
    -framework CoreText \
    -o "$DIST/$APP_NAME.bin" \
    Sources/*.swift

rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES"
mv "$DIST/$APP_NAME.bin" "$MACOS/$APP_NAME"
cp Resources/Info.plist "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier dev.guez.guez-lab" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName guez-lab" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName guez-lab" "$CONTENTS/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleExecutable guez-lab" "$CONTENTS/Info.plist"
cp Resources/AppIcon.icns "$RESOURCES/AppIcon.icns"
cp -R Resources/Icons "$RESOURCES/Icons"
cp -R Resources/Fonts "$RESOURCES/Fonts"
printf 'APPL????' > "$CONTENTS/PkgInfo"

codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "Construit : $(pwd)/$APP"
