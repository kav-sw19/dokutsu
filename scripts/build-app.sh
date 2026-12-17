#!/bin/bash
# Native development build, or a universal build for distribution.
# Both sign with the local certificate when it's in the keychain (scripts/make-signing-cert.sh), else ad hoc.
# Releases must use the certificate: macOS remembers permissions (Accessibility, Calendar…) by signing
# identity, and an ad-hoc build is a different app to macOS every time, so every update would lose them.
# DOKUTSU_REQUIRE_CERT=1 (set by scripts/release.sh) refuses to build ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
# Named before the app became Dōkutsu. Keep it: a new identity would make every copy ask for permissions again.
CERT="Isola Local Signing"

case "${1:-}" in
    '')
        APP=build/Dokutsu.app
        IDENTITY=-
        if security find-certificate -c "$CERT" >/dev/null 2>&1; then
            IDENTITY="$CERT"
        fi
        swift build -c release
        BIN="$(swift build -c release --show-bin-path)"
        ;;
    --universal)
        APP=build/universal/Dokutsu.app
        IDENTITY=-
        if security find-certificate -c "$CERT" >/dev/null 2>&1; then
            IDENTITY="$CERT"
        fi
        BIN=build/universal/bin
        mkdir -p "$BIN"
        for arch in arm64 x86_64; do
            args=(-c release --arch "$arch" --scratch-path ".build/dist-$arch")
            swift build "${args[@]}" -Xswiftc -file-prefix-map -Xswiftc "$PWD=." -Xcc "-ffile-prefix-map=$PWD=."
            dir="$(swift build "${args[@]}" --show-bin-path)"
            for file in Dokutsu notchctl libNIMediaBridge.dylib; do
                strip -S -o "$BIN/$file-$arch" "$dir/$file"
            done
            # Sparkle ships as a universal binary framework; take it from either build.
            rm -rf "$BIN/Sparkle.framework"; ditto "$dir/Sparkle.framework" "$BIN/Sparkle.framework"
        done
        for file in Dokutsu notchctl libNIMediaBridge.dylib; do
            lipo -create "$BIN/$file-arm64" "$BIN/$file-x86_64" -output "$BIN/$file"
            lipo "$BIN/$file" -verify_arch arm64 x86_64
        done
        ;;
    *) echo "Usage: $0 [--universal]" >&2; exit 2 ;;
esac

if [ "$IDENTITY" = - ] && [ "${DOKUTSU_REQUIRE_CERT:-0}" = 1 ]; then
    echo "Refusing to build a release ad hoc: '$CERT' isn't in the keychain." >&2
    echo "Restore it from your backup (see docs/Development.md) rather than making a new one." >&2
    exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/"{MacOS,Frameworks,Resources}
cp Resources/Info.plist "$APP/Contents/"
cp "$BIN/Dokutsu" "$BIN/notchctl" "$APP/Contents/MacOS/"
cp "$BIN/libNIMediaBridge.dylib" "$APP/Contents/Frameworks/"
ditto "$BIN/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp Resources/media-bridge.pl Resources/Dokutsu.icns LICENSE "$APP/Contents/Resources/"
cp Resources/Brand/seal-256.png "$APP/Contents/Resources/Seal.png"
ditto Resources/Scenes "$APP/Contents/Resources/Scenes"
# Shows "Dōkutsu" in Finder: a display name that differs from the folder name has to come from a localisation.
ditto Resources/en.lproj "$APP/Contents/Resources/en.lproj"

codesign --force --sign "$IDENTITY" "$APP/Contents/Frameworks/libNIMediaBridge.dylib"
# Sign Sparkle's helpers inside out, then the framework (the same identity as the app, so the installer trusts them).
SPK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
for part in "$SPK/XPCServices/Installer.xpc" "$SPK/XPCServices/Downloader.xpc" "$SPK/Autoupdate" "$SPK/Updater.app"; do
    [ -e "$part" ] && codesign --force --sign "$IDENTITY" "$part"
done
codesign --force --sign "$IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/notchctl"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"
echo "Signed with: $IDENTITY"
echo "Built $APP"
