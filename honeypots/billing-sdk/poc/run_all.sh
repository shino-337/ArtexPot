#!/bin/bash
# One-shot local PoC: setup -> build -> run -> walk the chain -> prove.
# Loopback only. For public exposure use ./10_public_up.sh afterwards.
set -eu
cd "$(dirname "$0")"
./00_setup.sh
./01_listener_secrets.sh
./02_build_payload.sh
./03_run_listener.sh
./04_run_console.sh
./05_visitor.sh
sleep 6
./06_prove.sh
echo
echo "Done. Console + listener stay up. Stop with ./99_stop.sh"
