#!/bin/bash
# Run from the repo on macOS. No app delegate, event taps, windows on screen or screen recording.
set -eu
cd "$(dirname "$0")/.."
work=build/promo/offscreen
mkdir -p "$work" video/public
swift build --product Dokutsu
bin=$(swift build --show-bin-path)
# A stale file from a previous cut could otherwise be compiled into a later one.
rm -f "$work"/*.swift
cp Sources/Dokutsu/*.swift "$work/"
cp video/Capture.swift "$work/main.swift"
cp -R Resources/Scenes "$work/"
# Restrict fixture setters and the ephemeral defaults domain to the disposable build.
# Freeze media time and prevent the real audio devices replacing the staged ones.
perl -pi -e 's/private\(set\) var (items|micMuted|artwork|isPlaying|approvals|awakeUntil)\b/var $1/g; s/UserDefaults\.standard/fixtureDefaults/g; s/NSPasteboard\.general/fixtureBoard/g; s/quick.refreshMic\(\); quick.refreshOutputs\(\)//g; s/if isPlaying, let timestamp/if false, let timestamp/g' "$work"/*.swift
swiftc -j 3 -I "$bin/Modules" -F "$bin" -framework Sparkle -Xlinker -rpath -Xlinker "$bin" "$work"/*.swift "$bin"/NotchCore.build/*.swift.o -o "$work/FilmStage"
"$work/FilmStage"
