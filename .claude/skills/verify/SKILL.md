---
name: verify
description: Prove a change to Haru works by running it, from a cloud session that cannot build iOS or watchOS.
---
# Verify a change

Do not start simulators on Yulmu's MacBook. GitHub's Macs run everything.

- **iPhone:** every pull request runs `.github/workflows/ci.yml` (lint, core tests, unit tests, UI walkthrough).
- **Watch:** every push to `claude/**` that touches the watch runs `.github/workflows/watch.yml`: the walkthrough
  (`HaruWatchUITests`) and screenshots of all pages on 40, 42, 46 and 49 mm, in Korean and German, with the
  screen's real round outline drawn in. Look at them at full size: text near a corner is where it breaks.
- **Getting the watch pictures:** each job leaves a notice with a git object id.
  `gh api repos/laf-labs/health-app/check-runs/<job id>/annotations`, then
  `gh api repos/laf-labs/health-app/git/blobs/<id> --jq .content | base64 -d | tar xz`.
- **Watch art:** after `python3 scripts/watch/render.py`, look at a few frames enlarged for hard ends and corners.
- **Add a step** to a walkthrough for each new gesture or screen, and a `-screen` value for its screenshot.

Not provable without a real watch: haptics, water following the wrist, battery, the double-tap gesture.
