#!/bin/sh
# Screenshots of the watch pages: shots.sh <app> <device type> <out dir> <mask> <languages> <pages>
# Mask "black" draws in the real outline of that watch's screen, so text cut by a corner shows. "ignored"
# gives the full rectangle the App Store wants.
set -eu
app=$1 type=$2 out=$3 mask=$4 langs=$5 pages=$6
mkdir -p "$out"
runtime=$(xcrun simctl list runtimes | awk '/watchOS/ {r=$NF} END {print r}')
id=$(xcrun simctl create shots "$type" "$runtime")
trap 'xcrun simctl delete "$id"' EXIT
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" "$app"
for lang in $langs; do
  for page in $pages; do
    xcrun simctl launch --terminate-running-process "$id" com.laflabs.haru.watchkitapp \
      -demoData -screen "$page" -AppleLanguages "($lang)"
    sleep 6
    xcrun simctl io "$id" screenshot --mask="$mask" "$out/$lang-$page.png"
  done
done
