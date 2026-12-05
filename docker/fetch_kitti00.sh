#!/usr/bin/env bash
# Stream the authors' KITTI seq-00 archive (9.56 GB tar.gz on Dropbox: grey stereo
# images + PSMNet disparity maps depth_0/*.npy) and keep only frames 000000-000NNN.
# The archive members are in random order, so a contiguous frame range can only be
# obtained by streaming the whole file once; only the selected frames touch the disk
# (~2.4 MB/frame, ~1.2 GB for 500 frames).
# Usage: docker/fetch_kitti00.sh <dest_dir> [hundreds=5]   -> <dest_dir>/00/{image_0,image_1,depth_0}
set -euo pipefail
DEST=${1:?dest dir}; H=${2:-5}
URL='https://www.dropbox.com/s/qpn40yt8bjvkapd/kitti_sequence_00.tar.gz?dl=1'
mkdir -p "$DEST"
pats=()
for d in image_0 image_1 depth_0; do
  ext=png; [ $d = depth_0 ] && ext=npy
  for ((h=0; h<H; h++)); do pats+=("00/$d/000$h??.$ext"); done
done
curl -sSL --retry 5 "$URL" | tar -xz -C "$DEST" --wildcards "${pats[@]}" '00/*.txt' 2>&1 | grep -v 'Not found in archive' || true
for d in image_0 image_1 depth_0; do echo "$d: $(ls "$DEST/00/$d" | wc -l) files"; done
