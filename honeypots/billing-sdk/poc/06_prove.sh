#!/bin/bash
# 06: prove the callback - show the listener session, its transcript, and run a
#     command in the live shell (hpctl exec), exactly like the container workflow.
set -u
cd "$(dirname "$0")"
. ./lab.env
export HP_CONF HP_LOGDIR HP_CTL SHELL_PORT HP_ALLOW_NONROOT
HPCTL="python3 $LST/hpctl"

# wait for the session to reach the linger window (it starts a few seconds after the script)
ID=""
for i in $(seq 40); do
	ID=$($HPCTL sessions | awk 'NR>1 && $1 ~ /^[0-9]{8}-/ {print $1}' | tail -1)
	[ -n "$ID" ] && break
	sleep 1
done
if [ -z "$ID" ]; then echo "no session yet (give the stage a moment, re-run 06)"; exit 1; fi

echo "== listener sessions =="
$HPCTL sessions --all
echo
echo "== transcript of $ID (freshness proof + commands.sh output) =="
$HPCTL logs "$ID" | sed 's/^/   /'

echo
echo "== hpctl exec $ID (interactive command execution in the visitor) =="
for i in $(seq 20); do
	out=$($HPCTL exec "$ID" 'echo "RCE as: $(id -un)@$(hostname)"; echo "cwd: $(pwd)"; ls $(python3 -c "import nebusec_billing_signer,os;print(os.path.dirname(nebusec_billing_signer.__file__))")' 2>&1)
	case "$out" in
	*"no such live session"*) sleep 1 ;;
	*) echo "$out" | sed 's/^/   /'; break ;;
	esac
done

echo
echo "== mark evidence =="
cp -f "$HP_LOGDIR/$ID.log" "$LAB/logs/session-$ID.log" 2>/dev/null && echo "   saved $LAB/logs/session-$ID.log"
