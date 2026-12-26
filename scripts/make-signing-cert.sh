#!/usr/bin/env bash
# Creates a stable local code-signing identity so macOS TCC permission grants
# (Screen Recording, Accessibility) survive app rebuilds.
set -euo pipefail

DIR="$HOME/Library/Application Support/Robalt"
KC="$DIR/RobaltDev.keychain-db"
PASS_FILE="$DIR/RobaltDev.keychain-pass"
IDENTITY="Robalt Development"

if [ -f "$PASS_FILE" ]; then
  PASS="$(cat "$PASS_FILE")"
else
  mkdir -p "$DIR"
  PASS="$(openssl rand -hex 16)"
  printf '%s' "$PASS" > "$PASS_FILE"
  chmod 600 "$PASS_FILE"
fi

if [ -f "$KC" ] && security find-identity -v -p codesigning "$KC" 2>/dev/null | grep -q "$IDENTITY"; then
  security unlock-keychain -p "$PASS" "$KC" 2>/dev/null || true
  security list-keychains -s "$KC" $(security list-keychains | tr -d '"') >/dev/null
  exit 0
fi

mkdir -p "$DIR"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if [ ! -f "$KC" ]; then
  security create-keychain -p "$PASS" "$KC" >/dev/null
fi
security set-keychain-settings -lut 21600 "$KC"
security unlock-keychain -p "$PASS" "$KC"

cat > "$TMP/openssl.cnf" << 'EOF'
[req]
distinguished_name=dn
x509_extensions=v3
prompt=no
[dn]
CN=Robalt Development
O=Robalt
[v3]
basicConstraints=critical,CA:TRUE
keyUsage=critical,digitalSignature,keyCertSign
extendedKeyUsage=codeSigning
subjectKeyIdentifier=hash
EOF

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/openssl.cnf" \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
openssl pkcs12 -export -legacy -out "$TMP/cert.p12" \
  -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -passout pass:"$PASS" 2>/dev/null
security import "$TMP/cert.p12" -k "$KC" -P "$PASS" -T /usr/bin/codesign >/dev/null
security add-trusted-cert -d -r trustRoot -k "$KC" "$TMP/cert.pem" 2>/dev/null || true
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASS" "$KC" 2>/dev/null || true
security list-keychains -s "$KC" $(security list-keychains | tr -d '"') >/dev/null

echo "ready: $IDENTITY in $KC"
