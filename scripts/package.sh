#!/bin/bash
# Create the drag-to-Applications disk image. This does not notarise or publish it.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh --universal
stage=$(mktemp -d "$PWD/build/dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto --norsrc build/universal/Dokutsu.app "$stage/Dokutsu.app"
ln -s /Applications "$stage/Applications"
cd build
hdiutil create -ov -volname "Dōkutsu" -srcfolder "$stage" -format UDZO Dokutsu.dmg
hdiutil verify Dokutsu.dmg
shasum -a 256 Dokutsu.dmg > Dokutsu.dmg.sha256
