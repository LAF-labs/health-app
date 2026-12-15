#!/bin/zsh
# usage: shoot.sh UDID outdir lang locale
U=$1; OUT=$2; LANG=$3; LOC=$4
APP=${HARU_APP:?set HARU_APP to the built Debug-iphonesimulator Haru.app}
mkdir -p $OUT
xcrun simctl boot $U 2>/dev/null; xcrun simctl bootstatus $U -b >/dev/null
xcrun simctl status_bar $U override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null
xcrun simctl install $U $APP
for s in water sleep walk run workout routine walk-insights calendar; do
  xcrun simctl terminate $U com.laflabs.haru 2>/dev/null
  xcrun simctl launch $U com.laflabs.haru -demoData -fixedDate 2026-03-14T09:41:00 -screen $s -AppleLanguages "($LANG)" -AppleLocale $LOC >/dev/null
  sleep 3.5
  xcrun simctl io $U screenshot --type=png $OUT/$s.png >/dev/null 2>&1
done
