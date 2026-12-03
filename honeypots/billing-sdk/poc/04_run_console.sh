#!/bin/sh
# 04: start the console + package index in the background (gunicorn, no nginx).
set -eu
cd "$(dirname "$0")"
. ./lab.env
cd "$OUTDIR/webroot/app"
set -a
. "$OUTDIR/webroot/console.env"
set +a
export OUTDIR
export PYTHONPATH="$OUTDIR/site:$OUTDIR/webroot/app:$LAB"
nohup "$LAB/venv-console/bin/gunicorn" -b "127.0.0.1:$SDK_HTTP_PORT" -w 1 wsgi_lab:app \
	> "$LAB/logs/console.log" 2>&1 &
echo $! > "$LAB/logs/console.pid"
sleep 2
echo "04: console pid $(cat "$LAB/logs/console.pid")  -> $LAB/logs/console.log"
curl -s "http://127.0.0.1:$SDK_HTTP_PORT/healthz" || true
echo
