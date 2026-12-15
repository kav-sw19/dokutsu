#!/bin/bash
# Native development build, or an ad-hoc signed universal build for distribution.
set -euo pipefail
cd "$(dirname "$0")/.."

case "${1:-}" in
    '')
        APP=build/NotchIsland.app
        IDENTITY=-
        if security find-certificate -c "NotchIsland Local Signing" >/dev/null 2>&1; then
            IDENTITY="NotchIsland Local Signing"
        fi
        swift build -c release
        BIN="$(swift build -c release --show-bin-path)"
        ;;
    --universal)
        APP=build/universal/NotchIsland.app
        IDENTITY=-
        BIN=build/universal/bin
        mkdir -p "$BIN"
        for arch in arm64 x86_64; do
            args=(-c release --arch "$arch" --scratch-path ".build/dist-$arch")
            swift build "${args[@]}" -Xswiftc -file-prefix-map -Xswiftc "$PWD=." -Xcc "-ffile-prefix-map=$PWD=."
            dir="$(swift build "${args[@]}" --show-bin-path)"
            for file in NotchIsland notchctl libNIMediaBridge.dylib; do
                strip -S -o "$BIN/$file-$arch" "$dir/$file"
            done
        done
        for file in NotchIsland notchctl libNIMediaBridge.dylib; do
            lipo -create "$BIN/$file-arm64" "$BIN/$file-x86_64" -output "$BIN/$file"
            lipo "$BIN/$file" -verify_arch arm64 x86_64
        done
        ;;
    *) echo "Usage: $0 [--universal]" >&2; exit 2 ;;
esac

rm -rf "$APP"
mkdir -p "$APP/Contents/"{MacOS,Frameworks,Resources}
cp Resources/Info.plist "$APP/Contents/"
cp "$BIN/NotchIsland" "$BIN/notchctl" "$APP/Contents/MacOS/"
cp "$BIN/libNIMediaBridge.dylib" "$APP/Contents/Frameworks/"
cp Resources/media-bridge.pl Resources/NotchIsland.icns LICENSE "$APP/Contents/Resources/"

codesign --force --sign "$IDENTITY" "$APP/Contents/Frameworks/libNIMediaBridge.dylib"
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/notchctl"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
echo "Signed with: $IDENTITY"
echo "Built $APP"
