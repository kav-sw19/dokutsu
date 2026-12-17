#!/bin/bash
# Creates a self-signed code-signing certificate, "Isola Local Signing", in your login keychain.
# The name predates the rename to Dōkutsu and stays: installed copies' permissions are tied to it.
# build-app.sh signs with it when it exists. With a stable signature macOS remembers the permissions
# (Downloads, Bluetooth, Calendar, Accessibility) across rebuilds instead of asking again every time.
set -euo pipefail
NAME="Isola Local Signing"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then echo "Already exists: $NAME"; exit 0; fi
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cfg" <<CFG
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CFG
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cfg" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
PASS=$(uuidgen)
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout "pass:$PASS" 2>/dev/null
security import "$TMP/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$PASS" -T /usr/bin/codesign >/dev/null
echo "Created: $NAME. Rebuild with ./scripts/build-app.sh, then grant permissions once more; they will stick from then on."
