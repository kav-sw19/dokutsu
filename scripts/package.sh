#!/bin/bash
# Create the drag-to-Applications disk image. This does not notarise or publish it.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh --universal
stage=$(mktemp -d "$PWD/build/dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto --norsrc build/universal/Isola.app "$stage/Isola.app"
ln -s /Applications "$stage/Applications"
cd build
hdiutil create -ov -volname Isola -srcfolder "$stage" -format UDZO Isola.dmg
hdiutil verify Isola.dmg
shasum -a 256 Isola.dmg > Isola.dmg.sha256
