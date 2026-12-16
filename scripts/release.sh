#!/bin/bash
# Cut a release: scripts/release.sh 0.4.0 notes.md
#   1. sets the version in Info.plist (and bumps the build number)
#   2. builds the universal disk image (scripts/package.sh)
#   3. signs it with the Sparkle EdDSA key from your login keychain (account "isola")
#   4. adds the update to appcast.xml, newest first
#   5. updates the Homebrew cask in ../homebrew-tap if it's there
# It does not commit, tag, upload or push; it prints the commands for that.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=${1:?usage: scripts/release.sh VERSION NOTES.md}
NOTES=${2:?usage: scripts/release.sh VERSION NOTES.md}
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "VERSION must look like 1.2.3" >&2; exit 2; }
[ -f "$NOTES" ] || { echo "No notes file: $NOTES" >&2; exit 2; }
REPO=kav-sw19/isola
BIN=.build/artifacts/sparkle/Sparkle/bin

PLIST=Resources/Info.plist
BUILD=$(( $(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$PLIST") + 1 ))
/usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $VERSION" -c "Set CFBundleVersion $BUILD" "$PLIST"

ISOLA_REQUIRE_CERT=1 ./scripts/package.sh
DMG=build/Isola.dmg
# Sparkle installs from the disk image. BRIDGE=1 (0.3.3 only) instead ships a zip whose app folder keeps the
# old name, which is how installs from before the rename (named NotchIsland) find the update.
ARCHIVE=$DMG; ASSET=Isola.dmg
if [ "${BRIDGE:-0}" = 1 ]; then
    rm -rf build/bridge && mkdir build/bridge && ditto build/universal/Isola.app build/bridge/NotchIsland.app
    (cd build/bridge && ditto -c -k --keepParent NotchIsland.app ../Isola-update.zip)
    ARCHIVE=build/Isola-update.zip; ASSET=Isola-update.zip
fi
SIG=$("$BIN/sign_update" --account isola "$ARCHIVE")   # sparkle:edSignature="…" length="…"

python3 - "$VERSION" "$BUILD" "$NOTES" "$SIG" "$REPO" "$ASSET" "${BRIDGE:-0}" <<'PY'
import sys, re, html, email.utils
version, build, notes, sig, repo, asset, bridge = sys.argv[1:]
# Builds from before the rename (4 and below) can't install a normal update; Sparkle sends them to the download page.
min_auto = "" if bridge == "1" else "      <sparkle:minimumAutoupdateVersion>5</sparkle:minimumAutoupdateVersion>\n"
lines = [l.strip() for l in open(notes) if l.strip()]
# Minimal Markdown: "- item" bullets and plain paragraphs, with **bold**.
def inline(t): return re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", html.escape(t))
body, in_list = [], False
for l in lines:
    if l.startswith(("- ", "* ")):
        if not in_list: body.append("<ul>"); in_list = True
        body.append(f"<li>{inline(l[2:])}</li>")
    else:
        if in_list: body.append("</ul>"); in_list = False
        body.append(f"<p>{inline(l.lstrip('# '))}</p>")
if in_list: body.append("</ul>")
item = f"""    <item>
      <title>Version {version}</title>
      <pubDate>{email.utils.formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
{min_auto}      <description><![CDATA[{"".join(body)}]]></description>
      <enclosure url="https://github.com/{repo}/releases/download/v{version}/{asset}" {sig} type="application/octet-stream"/>
    </item>
"""
s = open("appcast.xml").read()
anchor = "    <language>en</language>\n"
assert anchor in s and f"<sparkle:shortVersionString>{version}<" not in s, "appcast already has this version"
open("appcast.xml", "w").write(s.replace(anchor, anchor + item, 1))
PY

SHA=$(shasum -a 256 "$DMG" | awk '{print $1}')
CASK=../homebrew-tap/Casks/isola.rb
if [ -f "$CASK" ]; then
    sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/; s/^  sha256 \".*\"/  sha256 \"$SHA\"/" "$CASK"
    echo "Updated $CASK"
fi

cat <<EOF

Built Isola $VERSION (build $BUILD), sha256 $SHA
Next, in this order:
  git add Resources/Info.plist appcast.xml && git commit -m "chore(release): $VERSION"
  git tag v$VERSION && git push origin v$VERSION
  gh release create v$VERSION --repo $REPO --verify-tag --title "Isola $VERSION" \\
     --notes-file "$NOTES" build/Isola.dmg build/Isola.dmg.sha256 $( [ -f build/Isola.mp4 ] && echo build/Isola.mp4 ) $( [ "${BRIDGE:-0}" = 1 ] && echo build/Isola-update.zip )
  git push        # publishes appcast.xml: Sparkle users are offered the update from here
  (cd ../homebrew-tap && git commit -am "isola $VERSION" && git push)
Push appcast.xml only after the release assets are uploaded, or Sparkle will offer a missing download.
EOF
