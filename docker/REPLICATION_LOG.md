---
venue: ICRA
year: 2019
repo: HKUST-Aerial-Robotics__DenseSurfelMapping
url: https://github.com/HKUST-Aerial-Robotics/DenseSurfelMapping
commit: 77f65b1
paper: Real-time Scalable Dense Surfel Mapping
languages: C++, Python
ros: ROS 1 Kinetic
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/run_demo.sh, docker/kitti_publisher_headless.py, docker/summarize.py, docker/fetch_kitti00.sh
base_image: ros:kinetic-ros-base-xenial
gpu_required: "no"
data: "downloaded authors' KITTI seq 00 archive (9.56 GB streamed once, frames 0-499 kept: grey stereo + PSMNet disparity .npy, 1.2 GB on disk)"
demo: roscore + modified ORB-SLAM2 stereo (poses, keyframes, pose graph) + surfel_fusion + headless KITTI publisher on KITTI 00 frames 0-299 at 5 Hz; saves surfel PCD + PLY mesh, prints timing/surfel stats
run_command: docker build -t osrr/hkust-aerial-robotics__densesurfelmapping:demo . && docker/fetch_kitti00.sh /path/data 5 && docker run --rm --name osrr_surfel -e ROS_MASTER_URI=http://localhost:11461 -e NFRAMES=300 -v /path/data:/data osrr/hkust-aerial-robotics__densesurfelmapping:demo
result: success
result_detail: "KITTI 00 frames 0-299: 299/300 frames fused, per-frame fusion mean 90-102 ms (paper ~80 ms), of which surfel fusion 4.9-5.3 ms (paper <6 ms); 122k surfels saved (PCD 4.9 MB, PLY mesh 37 MB); map deformed on 83-86 pose-graph updates (max 23-35 ms); no true loop closure in this segment"
fixes: "OpenCV path hard-coded to /home/wang/... -> ROS Kinetic OpenCV 3; Stereo node link error \"libboost_system.so: DSO missing\" -> -lboost_system; Pangolin pinned v0.5; ORB-SLAM2 viewer hard-coded on -> off (headless); root CATKIN_IGNORE -> packages linked individually into catkin src; publisher.py needs a GUI window + key press -> headless publisher; data archive 9.56 GB in random member order -> streamed once keeping frames 0-499"
image_size: 2.37 GB
build_minutes: 12
work_minutes: 65
date: "2026-12-06"
---

## Summary

The surfel-fusion system of the paper (CPU only) was built in a ROS Kinetic container together with the authors' modified ORB-SLAM2 (stereo) and run headless on the first 300 frames of KITTI odometry sequence 00, using the PSMNet depth maps the authors provide. All three components run: ORB-SLAM2 tracks and publishes poses, keyframes and the pose graph; surfel_fusion fuses 299/300 frames and deforms the map whenever the pose graph changes; on SIGINT it saves the surfel cloud (.PCD) and the hexagon-surfel mesh (.PLY). Timing matches the paper: total per-frame time ~90-100 ms against the paper's ~80 ms (i7-7700; here a shared host with 5 other replications running), and the fusion step itself 4.9-5.3 ms mean against the paper's "<6 ms". Superpixel extraction takes most of the time, which the paper also says. No ORB-SLAM2 loop closure happens in frames 0-299 (the paper's loops in seq 00 are between frames 3000 and 4000), so loop-closure deformation was not exercised. Deformation after local bundle adjustment was exercised: 83-86 times, max 23-35 ms.

## Repository

- `surfel_fusion/` (catkin, C++): node `surfel_fusion`. Superpixel extraction, surfel initialisation and fusion in `fusion_functions.cpp`; pose database, local map extraction, `warp_surfels` deformation and PCD/PLY saving in `surfel_map.cpp`. Parameters are in `launch/kitti_orb.launch`.
- `ORB_SLAM2/`: modified ORB-SLAM2. Its rosbuild node `Stereo` publishes `orb_slam/pose` (keyframe flag and reference keyframe packed into the covariance), `orb_slam/path` (all keyframe poses) and `orb_slam/loop`. Despite its name, `orb_slam/loop` carries the latest keyframe's covisibility and spanning-tree edges, not loop closures.
- `kitti_publisher/` (catkin, Python 2): publishes the left/right grey images and depth = 386.1448 / PSMNet disparity at 5 Hz. It needs an OpenCV window and a key press to start.
- Root `CATKIN_IGNORE`: an empty file. The history is squashed into one commit, so no reason is recorded. Its effect is that cloning the repo into a catkin `src/` builds nothing, so `surfel_fusion` and `kitti_publisher` have to be linked into `src/` one by one. The Dockerfile does this.
- Data: the README links one Dropbox archive `kitti_sequence_00.tar.gz` (9.56 GB). It contains `00/image_0`, `00/image_1` (KITTI grey PNGs) and `00/depth_0/*.npy` (PSMNet disparities, float32 376x1241, 1.87 MB each). These are the precomputed stereo depth maps the README requires.

## Steps

1. Read the README, launch files, the ORB-SLAM2 ROS node and the System.cc additions. Downloaded the paper PDF (Dropbox link in the README) to get the KITTI numbers: about 80 ms per frame on average, surfel fusion under 6 ms, i7-7700, loops in seq 00 between frames 3000 and 4000.
2. Data: the HEAD of the Dropbox file shows 9,559,109,076 bytes. Listing the first 20 MB showed the tar members are in random order (`image_0/004439.png`, `depth_0/004384.npy`, ...), so a contiguous frame range cannot be cut from a partial download. `docker/fetch_kitti00.sh` pipes `curl | tar -xz --wildcards '00/{image_0,image_1,depth_0}/000[0-4]??.*'`. Only frames 0-499 (1.2 GB) are written to disk, but the whole 9.56 GB archive is transferred once (about 19 min at about 8 MB/s). This goes over the 2 GB guideline for downloads; on disk the sample is under it.
3. Dockerfile (ros:kinetic-ros-base-xenial; ROS key refresh as in earlier Kinetic replications; Pangolin v0.5; DBoW2, g2o, vocabulary, libORB_SLAM2 with 4 jobs). The authors' `include(/home/wang/software/opencv/opencv-3.2.0.bin/OpenCVConfig.cmake)` was replaced with `find_package(OpenCV 3 REQUIRED)`, which picks up ROS Kinetic's OpenCV 3.3, the same one cv_bridge uses. This was done in the image copy only.
4. First build failed when linking the rosbuild node: `/usr/lib/x86_64-linux-gnu/libboost_system.so: error adding symbols: DSO missing from command line`. Fixed by appending `-lboost_system` to `LIBS` in the image copy. The viewer flag hard-coded in `ros_stereo.cc` (`ORB_SLAM2::System::STEREO,true`) was set to `false` so the node runs headless. After that the catkin workspace built without changes. Image size: 2.37 GB.
5. Demo scripts. `docker/kitti_publisher_headless.py` is publisher.py with the same topics, conversion and 5 Hz rate, minus the GUI; it waits for its subscribers and stops after a frame limit. `docker/run_demo.sh` starts roscore on port 11461, ORB-SLAM2 Stereo, and surfel_fusion with the kitti_orb.launch parameters plus `save_name`. It waits until the fusion queue drains, sends SIGINT to surfel_fusion (which saves the files), then stops ORB-SLAM2 and roscore. `docker/summarize.py` parses the logs and the saved files.
6. Run 1 (300 frames) passed. A check of `System::GetLoopInfo` showed that the "loop info" pairs are covisibility edges. The summary now counts real loop closures instead, using ORB-SLAM2's `Loop detected!` message: 0 in this segment. The FusionFunctions time breakdown was added. Rebuilt and ran again (run 2, below).
7. Checked the outputs. The ASCII PCD has 122,308 points; its bounding box is about 110 x 175 x 12 m, consistent with ORB's trajectory ending about 154 m forward and 70 m lateral at frame 299. The PLY has 733,848 vertices (6 per surfel); 258 of them (43 surfels) are NaN, from degenerate surfels in the upstream code.

## Result

Run 2 (final image), `docker run ... -e NFRAMES=300`:

```
[publisher] subscribers: left 2 right 1 depth 1
[publisher] done, 300 frames published
[demo] fused frames: 299; stopping surfel_fusion (SIGINT -> saves PCD + PLY)
[demo] wall time 91 s
==== DenseSurfelMapping KITTI-00 demo summary ====
frames published: 300, fused by surfel_fusion: 299, ORB-SLAM2 keyframes: 86
per-frame fusion (total)           n= 299 mean   102.02 median    98.05 max   176.20 ms
per-frame fuse_map only            n= 299 mean   101.84 median    97.74 max   176.16 ms
  FusionFunctions::initialize superpixels n= 299 mean     0.10 median     0.09 max     0.39 ms
  FusionFunctions::generate superpixels n= 299 mean    96.00 median    91.69 max   167.30 ms
  FusionFunctions::fuse superpixels n= 299 mean     5.28 median     4.24 max    31.35 ms
surfel deformation (warp)          n= 299 mean     1.28 median     0.00 max    23.05 ms
frames where the pose graph changed -> all surfels warped: 83
pose-graph edges sent on orb_slam/loop (covisibility/parent): 335 unique
ORB-SLAM2 loop closures detected: 0
local (active) surfels at end: 78594 (max 85307)
published cloud at end: active(update>=5)+inactive = 49728 points, inactive 72580
map memory at end: 6.4 MB
saved /data/out/kitti00.PCD: 122308 points (4.9 MB); /data/out/kitti00_mesh.PLY: 122308 surfels as hexagon mesh (37.0 MB)
[demo] RESULT: PASS
```

Run 1 (same data): 299 frames fused, per-frame mean 90.5 ms (median 84.4), superpixel generation 85.1 ms, fusion 4.9 ms, 86 warps (max 34.5 ms), 122,517 surfels saved, 88 keyframes.

Comparison with the paper (KITTI 00, i7-7700, the whole sequence):

| | paper | replication (frames 0-299) |
|---|---|---|
| average time per frame | ~80 ms (>10 Hz) | 90-102 ms mean, 84-98 ms median (shared host) |
| surfel fusion step | < 6 ms | 4.9-5.3 ms mean |
| main cost | superpixel extraction / surfel init | superpixel generation 85-96 ms (~94%) |
| map deformation | on ORB pose-graph updates + loops (frames 3000-4000) | 83-86 deformations from local BA, max 23-35 ms; no loop closure in segment |
| memory | grows with scale (Fig. 7, MB range) | 6.4 MB after 300 frames |

ORB-SLAM2 also writes `FrameTrajectory_KITTI_Format.txt` and `KeyFrameTrajectory_TUM_Format.txt` to `/data/out`.

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/HKUST-Aerial-Robotics__DenseSurfelMapping.git
cd HKUST-Aerial-Robotics__DenseSurfelMapping
docker build --progress=plain -t osrr/hkust-aerial-robotics__densesurfelmapping:demo .
docker/fetch_kitti00.sh /path/to/data 5        # streams 9.56 GB once, keeps frames 0-499 (1.2 GB)
docker run --rm --name osrr_surfel -e ROS_MASTER_URI=http://localhost:11461 -e NFRAMES=300 \
    -v /path/to/data:/data osrr/hkust-aerial-robotics__densesurfelmapping:demo
# outputs: /path/to/data/out/{kitti00.PCD,kitti00_mesh.PLY,summary.txt,*.log}
```

Build log: `/data/ecervera/replication_scratch/HKUST-Aerial-Robotics__DenseSurfelMapping/build2.log`; run logs: `run1.log` and `run2.log` in the same folder.

## Limitations / notes

- Only frames 0-299 of seq 00 were processed. ORB-SLAM2 detects no loop closure there, so the loop-closure deformation shown in the paper's Fig. 5 was not reproduced. To reach the paper's loops (frames 3000-4000), extract more frames with `fetch_kitti00.sh <dir> 46`: the whole sequence is about 11 GB on disk. The deformation code path (`warp_surfels`) was exercised, triggered by local bundle adjustment changing keyframe poses.
- ORB-SLAM2 is multithreaded and the host was shared, so per-frame times differ between runs (90 vs 102 ms mean). Built with `-march=native`.
- The PSMNet depth maps are the authors' precomputed ones, so no neural network was run. The GPU was not used; the method is CPU-only.
- Upstream quirks, left as they are: `surfel_fusion` busy-waits in `while(ros::ok()) spinOnce()` and uses a full core even when idle; the `synchronize_msgs` image/depth loops can spin forever if a frame's stamp is newer than the pose stamp (did not happen here); 43 surfels with NaN coordinates are saved.
- No upstream tracked files were modified. All changes are made in the image copy (sed in the Dockerfile) or are new untracked files.
