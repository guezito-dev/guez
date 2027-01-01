#!/bin/zsh
# Construit guez.app dans dist/, sans dépendance externe.
# Usage : ./build.sh [--install]
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="guez"
DIST="dist"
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
cp Resources/AppIcon.icns "$RESOURCES/AppIcon.icns"
cp -R Resources/Icons "$RESOURCES/Icons"
cp -R Resources/Fonts "$RESOURCES/Fonts"
printf 'APPL????' > "$CONTENTS/PkgInfo"

# Préférer un certificat local stable : la signature ad hoc change à chaque
# build et le Trousseau redemande l'accès aux clés à chaque fois.
SIGN_IDENTITY="${GUEZ_SIGN_IDENTITY:-guez Local Signing}"
if security find-certificate -c "$SIGN_IDENTITY" "$HOME/Library/Keychains/login.keychain-db" >/dev/null 2>&1; then
    codesign --force --sign "$SIGN_IDENTITY" "$APP" >/dev/null 2>&1 || codesign --force --sign - "$APP" >/dev/null 2>&1 || true
else
    codesign --force --sign - "$APP" >/dev/null 2>&1 || true
fi

echo "Construit : $(pwd)/$APP"

if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    rm -rf "$HOME/Applications/$APP_NAME.app"
    cp -R "$APP" "$HOME/Applications/$APP_NAME.app"
    echo "Installé : $HOME/Applications/$APP_NAME.app"
fi
