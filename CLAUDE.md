# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

DenseSurfelMapping (Wang, Gao, Shen, "Real-time Scalable Dense Surfel Mapping", ICRA 2019). CPU-only dense mapping:
depth maps + grey images + camera poses/pose graph from a sparse SLAM system are fused into a globally consistent
map of superpixel-based surfels. Surfels are attached to keyframes; a local map of locally-consistent keyframes
(pose-graph distance) is fused each frame (O(1) fusion), and when the SLAM pose graph changes (bundle adjustment,
loop closure) all surfels are deformed with their keyframe's pose change.

Three parts (ROS 1 Kinetic, Ubuntu 16.04):

- `ORB_SLAM2/` -- modified ORB-SLAM2 (System::GetAllPoses / GetLoopInfo / GetRelativePose / GetKeyframeDecision).
  The rosbuild node `Examples/ROS/ORB_SLAM2/src/ros_stereo.cc` (`Stereo`) publishes `orb_slam/pose`
  (nav_msgs/Odometry; covariance[0]=is-keyframe, covariance[1]=reference keyframe index), `orb_slam/path`
  (all keyframe poses) and `orb_slam/loop` (PointCloud whose channel holds loop keyframe index pairs), all with
  the left image stamp.
- `surfel_fusion/` -- catkin package, node `surfel_fusion` (`src/ros_node.cpp`, `src/surfel_map.cpp`: pose
  database, deformation `warp_surfels`, local map extraction `move_add_surfels`, `fuse_map`;
  `src/fusion_functions.cpp`: superpixel extraction, surfel initialisation and fusion on CPU). Inputs `~image`,
  `~depth` (32FC1 metres), and the three ORB topics (ExactTime sync). On shutdown (Ctrl-C) with param
  `save_name` it writes `<save_name>.PCD` (surfel centres) and `<save_name>_mesh.PLY` (ASCII, one hexagon per surfel).
  Parameters: `surfel_fusion/launch/kitti_orb.launch`.
- `kitti_publisher/` -- catkin package, `scripts/publisher.py` publishes `left_image`, `right_image`, `depth_image`
  at 5 Hz from `<seq>/image_0`, `image_1` and PSMNet disparities `depth_0/*.npy` (depth = 386.1448 / disparity
  for seq 00-02). It opens an OpenCV window and waits for a key press (not headless).

The repo root contains an empty `CATKIN_IGNORE` (no explanation in the squashed history): cloning the whole repo
into a catkin `src/` builds nothing; link `surfel_fusion` and `kitti_publisher` into `src/` individually.
Hard-coded paths of the authors: `/home/wang/software/opencv/opencv-3.2.0.bin/OpenCVConfig.cmake` in both ORB_SLAM2
CMakeLists, `/hdd_6t/...` in publisher.py, `/home/wang/...` in `ORB_SLAM2/orb_kitti_launch.sh`.

## Data

Authors' KITTI odometry seq 00 archive (grey stereo + PSMNet disparity .npy, 9.56 GB tar.gz, Dropbox link in
README). Members are in random order, so `docker/fetch_kitti00.sh <dir> <hundreds>` streams the whole archive once
and keeps only frames 0..(hundreds*100-1).

## Build / run (native, as in the README)

ORB_SLAM2: `build.sh` (DBoW2, g2o, vocabulary, lib) then `build_ros.sh` (rosbuild, needs ORB_SLAM2/Examples/ROS on
ROS_PACKAGE_PATH; needs Pangolin). surfel_fusion/kitti_publisher: `catkin_make`. Run `orb_kitti_launch.sh`,
`roslaunch surfel_fusion kitti_orb.launch`, `rosrun kitti_publisher publisher.py`, rviz (`surfel_fusion/rviz_config.rviz`).

## Docker (replication)

- `Dockerfile`: ros:kinetic-ros-base-xenial, Pangolin v0.5, ORB_SLAM2 with OpenCV path replaced by ROS Kinetic's
  OpenCV 3 and the viewer switched off in the `Stereo` node (image copy only), catkin workspace `/catkin_ws`.
- `docker/run_demo.sh` (default CMD): roscore on the port of ROS_MASTER_URI, ORB-SLAM2 Stereo, surfel_fusion with the
  kitti_orb.launch parameters and `save_name=/data/out/kitti00`, `docker/kitti_publisher_headless.py`; after the
  frames are fused it SIGINTs surfel_fusion (saves PCD/PLY) and runs `docker/summarize.py` (timings, surfel counts,
  warp/deformation times, loops, `[demo] RESULT: PASS|FAIL`).

```bash
docker build --progress=plain -t osrr/hkust-aerial-robotics__densesurfelmapping:demo .
docker/fetch_kitti00.sh /path/to/data 5
docker run --rm --name osrr_surfel -e ROS_MASTER_URI=http://localhost:11461 -e NFRAMES=300 \
    -v /path/to/data:/data osrr/hkust-aerial-robotics__densesurfelmapping:demo
```

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/hkust-aerial-robotics__densesurfelmapping:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/hkust-aerial-robotics__densesurfelmapping:demo osrr/hkust-aerial-robotics__densesurfelmapping:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
