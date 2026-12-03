#!/bin/sh
# 01: generate the listener's secrets, mirroring listener/entrypoint.sh
#     (TLS P-256 key + self-signed cert, link.token, pin.hex, commands.sh, auto.list, linger)
#     and publish pin.hex + link.token into $LINK_DIR for step 6.
set -eu
cd "$(dirname "$0")"
. ./lab.env
C=$HP_CONF
mkdir -p "$C/tls" "$HP_LOGDIR" "$LINK_DIR"

if [ ! -f "$C/tls/privkey.pem" ]; then
	openssl ecparam -name prime256v1 -genkey -noout -out "$C/tls/privkey.pem"
	openssl req -new -x509 -key "$C/tls/privkey.pem" -days 3650 -subj "/CN=localhost" -out "$C/tls/fullchain.pem"
fi
[ -f "$C/link.token" ] || openssl rand -hex 16 > "$C/link.token"
[ -f "$C/commands.sh" ] || cp "$LST/commands.sh" "$C/commands.sh"
[ -f "$C/auto.list" ] || printf '0.0.0.0/0\n::/0\n' > "$C/auto.list"
[ -f "$C/linger" ] || echo 120 > "$C/linger"

# uncompressed P-256 public point (65 bytes, hex): the value the stage pins
openssl ec -in "$C/tls/privkey.pem" -pubout -outform DER 2>/dev/null | tail -c 65 | od -An -tx1 | tr -d ' \n' > "$C/tls/pin.hex"
echo >> "$C/tls/pin.hex"

cp "$C/tls/pin.hex" "$LINK_DIR/pin.hex"
cp "$C/link.token" "$LINK_DIR/link.token"
echo "01: listener secrets ready"
echo "    pin   $(cat "$C/tls/pin.hex")"
echo "    link  $(cat "$C/link.token")"
