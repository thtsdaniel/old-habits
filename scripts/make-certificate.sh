#!/bin/bash
# Only for people who build Old Habits themselves. Downloads do not need this.
#
# macOS ties permissions to who signed an app. Without a certificate, every build looks like a new app and you
# have to allow it again. This makes a free one called "Old Habits Local Signing" in your own login keychain.
# It never leaves this Mac, and it does not make other people's Macs trust your build.
#
# Undo: open Keychain Access, search for "Old Habits Local Signing" and delete it.
set -euo pipefail
NAME="Old Habits Local Signing"
KEYCHAIN="${KEYCHAIN:-$HOME/Library/Keychains/login.keychain-db}"
if security find-identity -p codesigning "$KEYCHAIN" | grep -F "\"$NAME\"" >/dev/null; then
  echo "You already have it."; exit 0
fi
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS="$(/usr/bin/openssl rand -hex 16)"
cat > "$TMP/cert.conf" <<CONF
[req]
distinguished_name = who
x509_extensions = what
prompt = no
[who]
CN = $NAME
[what]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.conf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/both.p12" -passout "pass:$PASS"
security import "$TMP/both.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null
echo "Made \"$NAME\". The first build may ask to use it: choose Always Allow."
