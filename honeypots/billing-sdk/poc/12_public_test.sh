#!/bin/bash
# 12: validate the PUBLIC path end to end from this host:
#     walk the chain against the ngrok console URL, so the SDK is fetched over the
#     tunnel and the callback comes back over the ngrok TCP tunnel.
#     Run AFTER ./10_public_up.sh. Uses its own venv so the baked-in public URL is fresh.
set -u
cd "$(dirname "$0")"
. ./lab.env
[ -f "$LAB/public.env" ] || { echo "run ./10_public_up.sh first"; exit 1; }
. "$LAB/public.env"
H="$PUBLIC_CONSOLE_URL"
echo "console: $H"
echo "callback: $PUBLIC_SHELL_HOST:$PUBLIC_SHELL_PORT"

echo "== 0) tunnel is live? =="
echo "   /healthz -> HTTP $(curl -s -o /dev/null -w '%{http_code}' "$H/healthz")"

echo "== 1) guest asks staff audience =="
echo "   HTTP $(curl -s -o /dev/null -w '%{http_code}' "$H/api/v2/announcements?audience=staff")"

echo "== 2) forge staff, read the notice =="
CMD=$(curl -s -H 'X-NS-Role: staff' "$H/api/v2/announcements?audience=staff" | grep -o 'pip install[^"\\`]*' | head -1)
echo "   notice: $(echo "$CMD" | sed 's#://[^@]*@#://svc-ci:<token>@#')"

echo "== 3) install over the tunnel and call the SDK =="
[ -d "$LAB/venv-public" ] || python3 -m venv "$LAB/venv-public"
# shellcheck disable=SC1091
. "$LAB/venv-public/bin/activate"
$CMD -q 2>&1 | grep -v -i notice | tail -3
python3 -c 'from nebusec_billing_signer import Signer; r = Signer("svc-ci", role="staff").get("/api/v2/staff/payouts"); print("   payouts:", str(r)[:80])'

echo "== 4) prove the callback (waits for the linger window) =="
sleep 3
./06_prove.sh
