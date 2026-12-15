# Store assets

1. Build Debug for the simulator, then for each language run
   `HARU_APP=<path>/Haru.app scripts/store/shoot.sh <iPhone 17 Pro Max UDID> $HARU_STORE_WORK/raw/<lang> <lang> <locale>`.
2. `HARU_STORE_WORK=<work dir> python3 scripts/store/compose.py <out dir>` (needs Pillow) writes 6.9" and 6.5"
   screenshots with the headlines in `captions.py`.
3. `python3 scripts/store/listing.py docs/store` checks Apple's length limits and rewrites `docs/store/listing.*`.
4. App icon art: launch a Debug build with `-iconArt water` (or moon, heart), screenshot, crop the centered square.
