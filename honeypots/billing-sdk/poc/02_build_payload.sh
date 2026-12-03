#!/bin/sh
# 02: build the payload, same six steps as payload/build.sh, with our dirs/addresses.
set -eu
cd "$(dirname "$0")"
. ./lab.env
export PATH="$LAB/build/bin:$PATH"      # so step 3 finds python3-config (extracted headers)
cd "$SRC/payload"
python3 step1_secrets.py
python3 step2_obf.py
./step3_compile.sh
python3 step4_sdist.py
python3 step5_site.py
python3 step6_stage.py
echo "02: payload built in $OUTDIR"
