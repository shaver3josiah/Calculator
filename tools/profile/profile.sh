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

idle() { # label build petals shimmer seconds-before-reading
  install "$2" "$3" "$4"
  xcrun simctl launch "$udid" $id >/dev/null
  sleep "$5"                     # 14: everything playing. 45: the resting version is at rest
  python3 "$here/cpu.py" "$1" 12 | tee -a "$out/result.txt"
}
shots() { for i in 0 1 2 3 4 5 6 7 8 9; do xcrun simctl io "$udid" screenshot "$out/$1-$i.png" >/dev/null 2>&1; done; }

if [ "$part" = idle ]; then
  sudo mdutil -a -i off >/dev/null 2>&1 || true   # Spotlight indexing drowns the reading
  for round in 1 2 3; do
    for v in before rest; do
      idle "$v-$round" $v true true 45
      [ $round = 3 ] && flame "$v-idle" 20 "$v, sitting still"
    done
  done
  for v in before rest; do idle "$v-playing" $v true true 14; done
  idle before-no-effects before false false 45
else
  for v in before rest; do
    install $v true true; rm -f "$out"/go-*
    mkdir -p "$out/shots"
    xcodebuild test-without-building -xctestrun "$(ls "$builds/$v"/*.xctestrun | head -1)" -destination "id=$udid" \
      -only-testing:"BloomUITests/ProfileUITests/testPages" > "$out/$v-pages.log" 2>&1 & job=$!
    for spot in launch tab; do
      until [ -e "$out/go-$spot" ]; do kill -0 $job 2>/dev/null || { tail -40 "$out/$v-pages.log"; exit 1; }; sleep 0.3; done
      python3 "$here/cpu.py" "$v-45s-after-$spot" 12 | tee -a "$out/result.txt"
    done
    wait $job || { tail -40 "$out/$v-pages.log"; exit 1; }
    mv "$out/shots" "$out/$v-shots"
  done
fi
