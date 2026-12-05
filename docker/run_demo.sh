#!/usr/bin/env bash
# Headless KITTI-00 demo: roscore + modified ORB-SLAM2 (stereo, poses/keyframes/loops) + surfel_fusion
# (params of surfel_fusion/launch/kitti_orb.launch) + headless KITTI publisher (images + PSMNet depth).
# Env: DATA (default /data/00), NFRAMES (default 300), RATE (Hz, default 5 as in publisher.py), OUT (default /data/out)
set -u
DATA=${DATA:-/data/00}; NFRAMES=${NFRAMES:-300}; RATE=${RATE:-5}; OUT=${OUT:-/data/out}
PORT=$(echo "${ROS_MASTER_URI:-http://localhost:11461}" | sed 's|.*:||; s|/.*||')
mkdir -p "$OUT"; rm -f "$OUT"/*.log "$OUT"/kitti00.PCD "$OUT"/kitti00_mesh.PLY
source /opt/ros/kinetic/setup.bash; source /catkin_ws/devel/setup.bash
export ROS_PACKAGE_PATH=$ROS_PACKAGE_PATH:/opt/dsm/ORB_SLAM2/Examples/ROS
export ROS_HOME=/tmp/roshome ROS_LOG_DIR=/tmp/roslog

echo "[demo] data=$DATA frames=$NFRAMES rate=${RATE}Hz master port=$PORT"
roscore -p "$PORT" > "$OUT/roscore.log" 2>&1 &
RC=$!
for i in $(seq 60); do rostopic list >/dev/null 2>&1 && break; sleep 0.5; done

(cd "$OUT" && exec stdbuf -oL -eL /opt/dsm/ORB_SLAM2/Examples/ROS/ORB_SLAM2/Stereo \
    /opt/dsm/ORB_SLAM2/Vocabulary/ORBvoc.txt /opt/dsm/ORB_SLAM2/Examples/Stereo/KITTI00-02.yaml false \
    /camera/left/image_raw:=/left_image /camera/right/image_raw:=/right_image) > "$OUT/orb_slam2.log" 2>&1 &
ORB=$!

stdbuf -oL -eL /catkin_ws/devel/lib/surfel_fusion/surfel_fusion __name:=surfel_fusion \
    _cam_width:=1241 _cam_height:=376 _cam_fx:=718.856 _cam_cx:=607.1928 _cam_fy:=718.856 _cam_cy:=185.2157 \
    _fuse_far_distence:=30.0 _fuse_near_distence:=0.5 _drift_free_poses:=10 _save_name:="$OUT/kitti00" \
    ~image:=/left_image ~depth:=/depth_image ~loop_path:=/orb_slam/path ~this_pose:=/orb_slam/pose \
    ~loop_stamps:=/orb_slam/loop > "$OUT/surfel_fusion.log" 2>&1 &
SF=$!

T0=$(date +%s)
python /opt/dsm/docker/kitti_publisher_headless.py "$DATA" "$NFRAMES" "$RATE" 2>&1 | tee "$OUT/publisher.log"

# wait until surfel_fusion has drained its queue (no new fused frame for 15 s)
last=-1
for i in $(seq 120); do
  n=$(grep -c "fuse surfels cost" "$OUT/surfel_fusion.log")
  [ "$n" = "$last" ] && break; last=$n; sleep 15
done
echo "[demo] fused frames: $n; stopping surfel_fusion (SIGINT -> saves PCD + PLY)"
kill -INT $SF; for i in $(seq 300); do kill -0 $SF 2>/dev/null || break; sleep 1; done
kill -INT $ORB; for i in $(seq 60); do kill -0 $ORB 2>/dev/null || break; sleep 1; done; kill -9 $ORB 2>/dev/null
kill -INT $RC; wait $RC 2>/dev/null
echo "[demo] wall time $(( $(date +%s) - T0 )) s"
python3 /opt/dsm/docker/summarize.py "$OUT" "$NFRAMES" | tee "$OUT/summary.txt"
