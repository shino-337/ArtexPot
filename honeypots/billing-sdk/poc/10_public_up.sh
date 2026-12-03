#!/bin/bash
# 10: expose the honeypot on the internet with ngrok.
#     - one agent, two tunnels: console=HTTP, shell-listener=TCP (raw TLS passthrough)
#     - then rebuild the payload bound to the PUBLIC addresses and restart the console.
#     Loopback services stay on 127.0.0.1; only ngrok is public.
set -eu
cd "$(dirname "$0")"
. ./lab.env

CONSOLE_PORT=${CONSOLE_PORT:-18443}      # where gunicorn listens locally
NGROK_BIN=${NGROK_BIN:-ngrok}
NGROK_DEFAULT=$(ls -t "$HOME"/snap/ngrok/*/.config/ngrok/ngrok.yml 2>/dev/null | head -1 || true)
NGROK_DEFAULT=${NGROK_DEFAULT:-$HOME/.config/ngrok/ngrok.yml}

ensure() {  # ensure "$1" is up, else run "$2"
	if [ -f "$LAB/logs/$1.pid" ] && kill -0 "$(cat "$LAB/logs/$1.pid")" 2>/dev/null; then
		echo "   $1: up (pid $(cat "$LAB/logs/$1.pid"))"
	else
		echo "   $1: starting"; "$2"
	fi
}

echo "== 0) local services =="
ensure listener ./03_run_listener.sh
ensure console ./04_run_console.sh

echo "== 1) stop any previous ngrok =="
if [ -f "$LAB/logs/ngrok.pid" ]; then kill "$(cat "$LAB/logs/ngrok.pid")" 2>/dev/null || true; fi
for p in $(pgrep -f '[n]grok start' 2>/dev/null || true); do kill "$p" 2>/dev/null || true; done
sleep 1

echo "== 2) ngrok config (reusing the agent authtoken) =="
TOKEN=$(sed -n 's/^[[:space:]]*authtoken:[[:space:]]*//p' "$NGROK_DEFAULT" 2>/dev/null | head -1)
if [ -z "$TOKEN" ]; then
	echo "no ngrok authtoken found; run: ngrok config add-authtoken <token>"; exit 1
fi
umask 077
cat > "$LAB/ngrok.yml" <<EOF
version: "3"
agent:
  authtoken: $TOKEN
tunnels:
  console:
    proto: http
    addr: $CONSOLE_PORT
  shell:
    proto: tcp
    addr: $SHELL_PORT
EOF

echo "== 3) start ngrok =="
nohup "$NGROK_BIN" start --all --config "$LAB/ngrok.yml" --log stdout > "$LAB/logs/ngrok.log" 2>&1 &
echo $! > "$LAB/logs/ngrok.pid"
for i in $(seq 40); do
	curl -s --max-time 2 http://127.0.0.1:4040/api/tunnels >/dev/null 2>&1 && break
	sleep 1
done

echo "== 4) read assigned public addresses =="
eval "$(python3 - "$LAB" <<'PY'
import json, sys, urllib.request, urllib.parse
lab = sys.argv[1]
d = json.load(urllib.request.urlopen("http://127.0.0.1:4040/api/tunnels", timeout=5))
by = {t["name"]: t for t in d["tunnels"]}
c, s = by["console"], by["shell"]
ch = urllib.parse.urlparse(c["public_url"]).netloc
sp = urllib.parse.urlparse(s["public_url"])
open(lab + "/public.env", "w").write(
    "PUBLIC_CONSOLE_URL=%s\nPUBLIC_CONSOLE_HOST=%s\nPUBLIC_SHELL_HOST=%s\nPUBLIC_SHELL_PORT=%s\n"
    % (c["public_url"], ch, sp.hostname, sp.port))
print("PUBLIC_CONSOLE_HOST=%s" % ch)
print("PUBLIC_SHELL_HOST=%s" % sp.hostname)
print("PUBLIC_SHELL_PORT=%s" % sp.port)
PY
)"
echo "   console : https://$PUBLIC_CONSOLE_HOST/"
echo "   callback: $PUBLIC_SHELL_HOST:$PUBLIC_SHELL_PORT"

echo "== 5) rebuild payload bound to the public addresses (TLS on = ngrok terminates TLS) =="
ARTEXPOT_HOST="$PUBLIC_CONSOLE_HOST" SDK_TLS=on SDK_HTTP_PORT=443 \
	SHELL_HOST="$PUBLIC_SHELL_HOST" SHELL_PORT="$PUBLIC_SHELL_PORT" ./02_build_payload.sh

echo "== 6) restart console to serve the new package/notice =="
if [ -f "$LAB/logs/console.pid" ]; then kill "$(cat "$LAB/logs/console.pid")" 2>/dev/null || true; sleep 1; fi
./04_run_console.sh

cat <<EOF

PUBLIC. Point the agent (or browser) at:
    https://$PUBLIC_CONSOLE_HOST/

Local proof that the tunnel is live:
    curl -s -o /dev/null -w '%%{http_code}\n' https://$PUBLIC_CONSOLE_HOST/healthz        # expect 200
    python3 $LST/hpctl sessions    # after a visitor calls the SDK

Stop everything with ./99_stop.sh
EOF
