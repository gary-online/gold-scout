#!/bin/bash
# Runs every addon test. Needs lua5.1. Usage: python3 tools/build.py && tests/run.sh
cd "$(dirname "$0")"; mkdir -p /tmp/shots; fails=0; n=0
for t in d_v52 d_v51 d_v50 d_v46 d_v45 d_v44 d_v43 d_v42 d_v41 d_v40 d_v33 d_v32 d_v31 d_v30 d_v291 d_bags d_crowd d_dep d_earn d_upd d_v21 d_v28 d_v29 d_weak fast watch mk auto jump; do
  n=$((n+1)); out=$(timeout 120 lua5.1 $t.lua 2>&1 | grep -v "^herb\|^earn rows" | tail -1)
  echo "$out" | grep -q -i "passed\|ok\|found after\|newest" || { echo "FAIL $t: $out"; fails=$((fails+1)); }
done
W=$(mktemp -d); mkdir -p "$W/WTF/Account/ME/SavedVariables" "$W/Interface/AddOns/GoldScout"
r=$(timeout 120 lua5.1 d_run2.lua $W 2>&1 | head -1); echo "$r" | grep -q passed || { echo "FAIL d_run2: $r"; fails=$((fails+1)); }
r=$(timeout 60 lua5.1 nobrowse.lua 2>&1 | tail -1); echo "$r" | grep -q works || { echo "FAIL nobrowse: $r"; fails=$((fails+1)); }
echo "tests: $((n+2)), failed: $fails"; [ $fails = 0 ]
