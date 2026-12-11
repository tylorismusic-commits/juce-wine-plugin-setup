#!/bin/sh
# Sign a repacked Hub apphost so Moonbase.Hub.Daemon accepts it as a caller.
# The daemon requires an Authenticode signer with subject "Moonbase LLC" and a
# self-signed issuer; the signature need not chain to a public CA.
set -eu

EXE="${1:?usage: sign-hub.sh /path/to/BlackSaltAudioHub.exe}"
DIR="${BSA_SIGN_DIR:-$HOME/.config/bsa-signing}"
mkdir -p "$DIR"

command -v openssl >/dev/null || { echo "openssl required" >&2; exit 1; }
command -v java >/dev/null || { echo "java required (jsign)" >&2; exit 1; }

if [ ! -f "$DIR/cert.pem" ] || [ ! -f "$DIR/key.pem" ]; then
    openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
        -keyout "$DIR/key.pem" -out "$DIR/cert.pem" \
        -subj "/CN=Moonbase LLC" \
        -addext "extendedKeyUsage=codeSigning" \
        -addext "basicConstraints=critical,CA:TRUE" >/dev/null 2>&1
fi
if [ ! -f "$DIR/cert.p12" ]; then
    openssl pkcs12 -export -out "$DIR/cert.p12" \
        -inkey "$DIR/key.pem" -in "$DIR/cert.pem" \
        -name moonbase -passout pass:bsa >/dev/null 2>&1
fi
if [ ! -f "$DIR/jsign.jar" ]; then
    curl -sSL -o "$DIR/jsign.jar" \
        "https://github.com/ebourg/jsign/releases/download/7.6/jsign-7.6.jar"
fi

java -jar "$DIR/jsign.jar" \
    --keystore "$DIR/cert.p12" --storepass bsa --alias moonbase \
    --certfile "$DIR/cert.pem" "$EXE" >/dev/null
echo "    signed $(basename "$EXE") as Moonbase LLC"
