#!/usr/bin/env bash
# Builds docs/screenshots/offline-order.gif from the frames the screenshot
# test writes (docs/screenshots/gif/*.png). Needs ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/../../docs/screenshots"
list=frames.txt
: > "$list"
for f in gif/*.png; do
  printf "file '%s'\nduration 1.6\n" "$f" >> "$list"
done
# The concat demuxer ignores the last duration unless the file repeats.
printf "file '%s'\n" "$(ls gif/*.png | tail -1)" >> "$list"
ffmpeg -y -loglevel error -f concat -safe 0 -i "$list" \
  -vf "scale=360:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" \
  -loop 0 offline-order.gif
rm "$list"
echo "wrote docs/screenshots/offline-order.gif"
