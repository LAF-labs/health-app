#!/bin/sh
# Selects the Xcode named in .xcode-version on a CI runner, or the newest installed one if missing.
set -eu
want=$(cat "$(dirname "$0")/../.xcode-version")
app="/Applications/Xcode_${want}.app"
if [ ! -d "$app" ]; then
  app=$(ls -d /Applications/Xcode_*.app | sort -V | tail -1)
  echo "::warning::Xcode ${want} is not installed on this runner; using ${app}"
fi
sudo xcode-select -s "$app/Contents/Developer"
xcodebuild -version
