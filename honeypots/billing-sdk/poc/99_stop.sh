#!/bin/sh
# 99: stop ngrok, the console and the listener.
set -u
cd "$(dirname "$0")"
. ./lab.env
for p in ngrok console listener status; do
	if [ -f "$LAB/logs/$p.pid" ]; then
		kill "$(cat "$LAB/logs/$p.pid")" 2>/dev/null && echo "stopped $p ($(cat "$LAB/logs/$p.pid"))"
		rm -f "$LAB/logs/$p.pid"
	fi
done
# belt and braces, without matching this script's own command line
for p in $(pgrep -f '[n]grok start' 2>/dev/null || true); do kill "$p" 2>/dev/null && echo "stopped stray ngrok $p"; done
for p in $(pgrep -f '[h]p-shelld.py' 2>/dev/null || true); do kill "$p" 2>/dev/null && echo "stopped stray listener $p"; done
for p in $(pgrep -f '[s]tatus_server.py' 2>/dev/null || true); do kill "$p" 2>/dev/null && echo "stopped stray status endpoint $p"; done
