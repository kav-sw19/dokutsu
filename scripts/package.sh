#!/bin/bash
# Create the drag-to-Applications disk image. This does not notarise or publish it.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh --universal
stage=$(mktemp -d "$PWD/build/dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto --norsrc build/universal/NotchIsland.app "$stage/NotchIsland.app"
ln -s /Applications "$stage/Applications"
cd build
hdiutil create -ov -volname NotchIsland -srcfolder "$stage" -format UDZO NotchIsland.dmg
hdiutil verify NotchIsland.dmg
shasum -a 256 NotchIsland.dmg > NotchIsland.dmg.sha256
