#!/bin/bash
# profile.sh idle|use <udid> <before dir> <after dir> : release vs fix on one machine, taking turns.
set -euo pipefail
part=$1 udid=$2 before=$3 after=$4 id=com.shaver.bloomcalculator out=/tmp/bloom-prof
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"

pid() { pgrep -f "Bloom.app/Bloom$" | head -1; }
flame() { # label seconds title
  sample "$(pid)" "$2" 1 -mayDie -file "$out/$1.raw" >/dev/null 2>&1
  xcrun swift-demangle < "$out/$1.raw" > "$out/$1.txt"; rm "$out/$1.raw"
  python3 "$here/flame.py" "$out/$1.txt" "$out/$1.html" "$3" > "$out/$1.top"
  head -1 "$out/$1.top" | tee -a "$out/result.txt"
}
install() { # dir effects-on
  xcrun simctl terminate "$udid" $id 2>/dev/null || true
  xcrun simctl install "$udid" "$(find "$1" -maxdepth 2 -name Bloom.app -type d | head -1)"
  data="$(xcrun simctl get_app_container "$udid" $id data)/Library/Application Support/Bloom"
  mkdir -p "$data"
  # Every tab already seen, so no first-visit petals muddy the reading.
  echo "{\"motion\":true,\"petals\":$2,\"shimmer\":$2,\"seenTabs\":[\"calc\",\"proj\",\"lists\",\"kitchen\",\"tools\",\"budget\",\"music\"],\"discovered\":[]}" > "$data/bloom_motion.json"
}

idle() { # label dir effects-on
  install "$2" "$3"
  xcrun simctl launch "$udid" $id >/dev/null
  sleep 14                       # past the splash and the 10s wait before controls glint
  python3 "$here/cpu.py" "$1" 15 | tee -a "$out/result.txt"
}
shots() { for i in 0 1 2 3 4 5 6 7 8 9; do xcrun simctl io "$udid" screenshot "$out/$1-$i.png" >/dev/null 2>&1; done; }

if [ "$part" = idle ]; then
  idle before-1 "$before" true;  shots before
  idle after-1  "$after"  true;  shots after
  idle before-2 "$before" true;  flame before-idle 25 "Release, sitting still"
  idle after-2  "$after"  true;  flame after-idle 25 "With the fix, sitting still"
  # Leave the app and come back: the sparkle must still be running.
  xcrun simctl launch "$udid" com.apple.Preferences >/dev/null; sleep 4
  xcrun simctl launch "$udid" $id >/dev/null; sleep 3; shots after-return
  idle before-no-effects "$before" false
else
  for t in "keys testKeys tapping_keys" "tabs testTabs switching_tabs"; do
    for v in before after; do
      set -- $t
      install "${!v}" true; rm -f "$out/go-$1"
      xcodebuild test-without-building -xctestrun "$(ls "${!v}"/*.xctestrun | head -1)" -destination "id=$udid" \
        -only-testing:"BloomUITests/ProfileUITests/$2" > "$out/$v-$1.log" 2>&1 & job=$!
      until [ -e "$out/go-$1" ]; do kill -0 $job 2>/dev/null || { tail -40 "$out/$v-$1.log"; exit 1; }; sleep 0.3; done
      flame "$v-$1" 12 "$([ $v = before ] && echo Release || echo 'With the fix'), ${3/_/ }"
      wait $job || { tail -40 "$out/$v-$1.log"; exit 1; }
      echo "USE $v $1: $(cat "$out/steps-$1") steps" | tee -a "$out/result.txt"
    done
  done
fi
