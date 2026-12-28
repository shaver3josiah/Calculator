#!/bin/bash
# profile.sh idle|use <udid> <folder of builds> : release vs fixes on one machine, taking turns.
set -euo pipefail
part=$1 udid=$2 builds=$3 id=com.shaver.bloomcalculator out=/tmp/bloom-prof
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"

pid() { pgrep -f "Bloom.app/Bloom$" | head -1; }
flame() { # label seconds title
  sample "$(pid)" "$2" 1 -mayDie -file "$out/$1.raw" >/dev/null 2>&1
  xcrun swift-demangle < "$out/$1.raw" > "$out/$1.txt"; rm "$out/$1.raw"
  python3 "$here/flame.py" "$out/$1.txt" "$out/$1.html" "$3" > "$out/$1.top"
  head -1 "$out/$1.top" | tee -a "$out/result.txt"
}
install() { # build petals shimmer
  xcrun simctl terminate "$udid" $id 2>/dev/null || true
  xcrun simctl install "$udid" "$(find "$builds/$1" -maxdepth 2 -name Bloom.app -type d | head -1)"
  data="$(xcrun simctl get_app_container "$udid" $id data)/Library/Application Support/Bloom"
  mkdir -p "$data"
  # Every tab already seen, so no first-visit petals muddy the reading.
  echo "{\"motion\":true,\"petals\":$2,\"shimmer\":$3,\"seenTabs\":[\"calc\",\"proj\",\"lists\",\"kitchen\",\"tools\",\"budget\",\"music\"],\"discovered\":[]}" > "$data/bloom_motion.json"
}

idle() { # label build petals shimmer
  install "$2" "$3" "$4"
  xcrun simctl launch "$udid" $id >/dev/null
  sleep 14                       # past the splash and the 10s wait before controls glint
  python3 "$here/cpu.py" "$1" 12 | tee -a "$out/result.txt"
}
shots() { for i in 0 1 2 3 4 5 6 7 8 9; do xcrun simctl io "$udid" screenshot "$out/$1-$i.png" >/dev/null 2>&1; done; }

if [ "$part" = idle ]; then
  sudo mdutil -a -i off >/dev/null 2>&1 || true   # Spotlight indexing drowns the reading
  for round in 1 2 3; do
    for v in before canvas layers; do
      idle "$v-$round" $v true true
      [ $round = 1 ] && shots $v
      [ $round = 3 ] && flame "$v-idle" 20 "$v, sitting still"
    done
  done
  idle before-glint-only before false true
  idle layers-glint-only layers false true
  idle before-no-effects before false false
else
  for t in "keys testKeys tapping_keys" "tabs testTabs switching_tabs"; do
    for v in before layers; do
      set -- $t
      install $v true true; rm -f "$out/go-$1"
      xcodebuild test-without-building -xctestrun "$(ls "$builds/$v"/*.xctestrun | head -1)" -destination "id=$udid" \
        -only-testing:"BloomUITests/ProfileUITests/$2" > "$out/$v-$1.log" 2>&1 & job=$!
      until [ -e "$out/go-$1" ]; do kill -0 $job 2>/dev/null || { tail -40 "$out/$v-$1.log"; exit 1; }; sleep 0.3; done
      flame "$v-$1" 12 "$v, ${3/_/ }"
      wait $job || { tail -40 "$out/$v-$1.log"; exit 1; }
      echo "USE $v $1: $(cat "$out/steps-$1") steps" | tee -a "$out/result.txt"
    done
  done
fi
