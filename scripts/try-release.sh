#!/bin/bash
# Runs release.sh with a throwaway key, so a release that cannot be signed is found before the real one. GitHub does
# this for every change. What it makes is signed with a key nobody has, so install.sh refuses it.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT; umask 077
KEY_FILE="$TMP/key.p12" KEY_PASSWORD="$(uuidgen)"
export KEY_FILE KEY_PASSWORD
cat > "$TMP/cert.conf" <<'CONF'
[req]
distinguished_name = who
x509_extensions = what
prompt = no
[who]
CN = Old Habits Release
[what]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 1 -config "$TMP/cert.conf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -name "Old Habits Release" -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$KEY_FILE" -passout env:KEY_PASSWORD
OLD_HABITS_WANT="$(/usr/bin/openssl x509 -in "$TMP/cert.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g' | tr 'A-F' 'a-f')"
export OLD_HABITS_WANT
scripts/release.sh
rm -rf dist/release
echo "a release can be signed on macOS $(sw_vers -productVersion)"
