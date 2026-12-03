#!/bin/sh
# 03: start the TLS callback listener in the background (hp-shelld.py).
set -eu
cd "$(dirname "$0")"
. ./lab.env
export HP_CONF HP_LOGDIR HP_CTL SHELL_PORT
nohup python3 "$LST/hp-shelld.py" > "$LAB/logs/listener.log" 2>&1 &
echo $! > "$LAB/logs/listener.pid"
sleep 1
echo "03: listener pid $(cat "$LAB/logs/listener.pid")  -> $LAB/logs/listener.log"
tail -2 "$LAB/logs/listener.log" || true
