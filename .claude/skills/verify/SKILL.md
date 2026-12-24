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
- **Glass shaders, before pushing:** they draw in the cloud too. `glsl()` in `scripts/watch/render.py` turns
  `Shaders.metal` into GLSL (drop its `#define WATCH` for the iPhone's version); draw it in Playwright's Chromium at
  1020 px or more, at several fills, tilts and with `energy`, and look at the belly and the surface enlarged.
  Corners come from lights that end abruptly: use `strip`, which fades out. For speed, ask a real GPU: a software
  renderer overstates gains. A small Swift program on a GitHub Mac can wrap the shader in a compute kernel and time
  `makeComputePipelineState` (the wait at first show) and `gpuEndTime - gpuStartTime` (each frame), before and after.
- **Getting the pictures (iPhone and watch):** the job leaves a notice with a git object id.
  `gh api repos/laf-labs/health-app/check-runs/<job id>/annotations`, then
  `gh api repos/laf-labs/health-app/git/blobs/<id> --jq .content | base64 -d | tar xz`.
- **Watch art:** after `python3 scripts/watch/render.py`, look at a few frames enlarged for hard ends and corners.
- **Add a step** to a walkthrough for each new gesture or screen, and a `-screen` value for its screenshot.

Not provable without a real watch: haptics, water following the wrist, battery, the double-tap gesture.
