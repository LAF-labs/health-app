#!/bin/sh
# Screenshots of every watch page as the round-cornered screen shows them: shots.sh <app> <device type> <out dir>
set -eu
app=$1 type=$2 out=$3
mkdir -p "$out"
runtime=$(xcrun simctl list runtimes | awk '/watchOS/ {r=$NF} END {print r}')
id=$(xcrun simctl create shots "$type" "$runtime")
trap 'xcrun simctl delete "$id"' EXIT
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" "$app"
for lang in ko de; do
  for page in water water-amount sleep walk run workout routine; do
    xcrun simctl launch --terminate-running-process "$id" com.laflabs.haru.watchkitapp \
      -demoData -screen "$page" -AppleLanguages "($lang)"
    sleep 6
    # The mask is the real outline of that watch's screen; a plain screenshot hides text cut by a corner.
    xcrun simctl io "$id" screenshot --mask=black "$out/$lang-$page.png"
  done
done
