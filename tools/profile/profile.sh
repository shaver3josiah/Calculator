#!/bin/bash
# profile.sh <udid> <DerivedData> <label> : idle CPU with effects on/off, then flame graphs.
set -euo pipefail
udid=$1 dd=$2 label=$3 id=com.shaver.bloomcalculator out=/tmp/bloom-prof
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"; rm -f "$out"/go-*
app=$(find "$dd/Build/Products" -maxdepth 2 -name Bloom.app -type d | head -1)
xcrun simctl uninstall "$udid" $id || true
xcrun simctl install "$udid" "$app"

pid() { pgrep -f "Bloom.app/Bloom$" | head -1; }
cpu() { ps -o cputime= -p "$1" | awk -F'[:]' '{s=0; for(i=1;i<=NF;i++) s=s*60+$i; print s}'; }
flame() { # name seconds title
  sample "$(pid)" "$2" 1 -file "$out/$label-$1.raw" >/dev/null 2>&1
  xcrun swift-demangle < "$out/$label-$1.raw" > "$out/$label-$1.txt"
  python3 "$here/flame.py" "$out/$label-$1.txt" "$out/$label-$1.html" "Bloom, $3 ($label)" | tee "$out/$label-$1.top"
}

# One launch first so the app's data folder exists.
xcrun simctl launch "$udid" $id; sleep 4; xcrun simctl terminate "$udid" $id
data="$(xcrun simctl get_app_container "$udid" $id data)/Library/Application Support/Bloom"
mkdir -p "$data"
for mode in "all-on true true" "no-petals false true" "no-shimmer true false" "all-off false false"; do
  set -- $mode
  # Every tab already seen, so no first-visit petals muddy the reading.
  echo "{\"motion\":true,\"petals\":$2,\"shimmer\":$3,\"seenTabs\":[\"calc\",\"proj\",\"lists\",\"kitchen\",\"tools\",\"budget\",\"music\"],\"discovered\":[]}" > "$data/bloom_motion.json"
  xcrun simctl launch "$udid" $id >/dev/null
  sleep 14                       # past the splash and the 10s wait before controls glint
  p=$(pid); a=$(cpu "$p"); s=$(python3 -c 'import time;print(time.time())')
  sleep 10
  b=$(cpu "$p"); e=$(python3 -c 'import time;print(time.time())')
  python3 -c "print(f'IDLE $label $1: {100*($b-$a)/($e-$s):.2f}% of one core')" | tee -a "$out/idle.txt"
  [ "$1" = all-on ] && flame idle 8 "sitting still on the calculator"
  xcrun simctl terminate "$udid" $id
done
echo '{"motion":true,"petals":true,"shimmer":true,"seenTabs":["calc","proj","lists","kitchen","tools","budget","music"],"discovered":[]}' > "$data/bloom_motion.json"

for t in "keys testKeys" "tabs testTabs"; do
  set -- $t
  xcodebuild test-without-building -project Bloom.xcodeproj -scheme Bloom -configuration Release \
    -destination "id=$udid" -derivedDataPath "$dd" -only-testing:"BloomUITests/ProfileUITests/$2" \
    > "$out/$label-$1.log" 2>&1 & job=$!
  until [ -e "$out/go-$1" ]; do kill -0 $job 2>/dev/null || { tail -40 "$out/$label-$1.log"; exit 1; }; sleep 0.3; done
  p=$(pid); a=$(cpu "$p")
  flame "$1" 15 "$([ "$1" = keys ] && echo 'tapping calculator keys' || echo 'switching tabs')"
  b=$(cpu "$p")
  wait $job || { tail -40 "$out/$label-$1.log"; exit 1; }
  echo "ACTIVE $label $1: $(python3 -c "print(round($b-$a,2))")s CPU, $(cat "$out/steps-$1") steps in the 24s run" | tee -a "$out/idle.txt"
done
