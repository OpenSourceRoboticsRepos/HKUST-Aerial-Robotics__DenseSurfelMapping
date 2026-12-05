# DenseSurfelMapping (Wang, Gao, Shen, "Real-time Scalable Dense Surfel Mapping", ICRA 2019)
# CPU-only, headless replication image: ROS Kinetic (Ubuntu 16.04, the authors' platform),
# Pangolin v0.5 (only linked; the ORB-SLAM2 viewer is switched off in the image copy),
# the modified ORB_SLAM2 (rosbuild node "Stereo" publishing /orb_slam/{pose,path,loop}),
# and the catkin packages surfel_fusion + kitti_publisher.
#
# Build (from the repo root; ~4 parallel jobs):
#   docker build --progress=plain -t osrr/hkust-aerial-robotics__densesurfelmapping:demo .
# Data: the authors' KITTI odometry seq. 00 archive (grey stereo PNGs + PSMNet disparity maps depth_0/*.npy,
# 9.56 GB tar.gz on Dropbox, members in random order) is streamed once and only frames 0-499 are kept (~1.2 GB):
#   docker/fetch_kitti00.sh /path/to/data 5          # -> /path/to/data/00/{image_0,image_1,depth_0}
# Run (roscore + ORB-SLAM2 stereo + surfel_fusion + headless KITTI publisher; prints [demo] RESULT: PASS|FAIL,
# saves the surfel cloud (.PCD), mesh (.PLY), node logs and a stats summary in /data/out):
#   docker run --rm --name osrr_surfel -e ROS_MASTER_URI=http://localhost:11461 -e NFRAMES=300 \
#       -v /path/to/data:/data osrr/hkust-aerial-robotics__densesurfelmapping:demo
FROM ros:kinetic-ros-base-xenial

ARG JOBS=4
ENV DEBIAN_FRONTEND=noninteractive

# Expired ROS 1 apt key -> refresh it
RUN (curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /tmp/ros.key \
      || wget -qO /tmp/ros.key https://raw.githubusercontent.com/ros/rosdistro/master/ros.key) 2>/dev/null; \
    if [ -s /tmp/ros.key ]; then apt-key add /tmp/ros.key; fi; \
    apt-get update -o Acquire::AllowInsecureRepositories=true || true; \
    apt-get install -y --no-install-recommends --allow-unauthenticated \
      build-essential cmake git wget ca-certificates \
      libglew-dev libgl1-mesa-dev libboost-all-dev libeigen3-dev \
      python-numpy \
      ros-kinetic-rosbuild ros-kinetic-cv-bridge ros-kinetic-image-transport ros-kinetic-tf \
      ros-kinetic-pcl-ros ros-kinetic-message-filters ros-kinetic-nav-msgs ros-kinetic-sensor-msgs \
      ros-kinetic-geometry-msgs ros-kinetic-visualization-msgs ros-kinetic-cmake-modules && \
    rm -rf /var/lib/apt/lists/*

# Pangolin v0.5 (last release that builds on 16.04)
RUN cd /opt && for i in 1 2 3 4 5; do rm -rf Pangolin; git clone --depth 1 --branch v0.5 https://github.com/stevenlovegrove/Pangolin && break; sleep 10; done && \
    cd Pangolin && mkdir build && cd build && \
    cmake .. -DCMAKE_BUILD_TYPE=Release -DBUILD_EXAMPLES=OFF -DBUILD_TESTS=OFF -DBUILD_PANGOLIN_PYTHON=OFF -DBUILD_PANGOLIN_FFMPEG=OFF && \
    make -j${JOBS} && make install && cd /opt && rm -rf Pangolin

COPY ORB_SLAM2 /opt/dsm/ORB_SLAM2
COPY surfel_fusion /opt/dsm/surfel_fusion
COPY kitti_publisher /opt/dsm/kitti_publisher
COPY README.md CATKIN_IGNORE /opt/dsm/
WORKDIR /opt/dsm

# ORB_SLAM2 (image copy only): the authors' hard-coded OpenCV 3.2 path
# include(/home/wang/software/opencv/opencv-3.2.0.bin/OpenCVConfig.cmake) -> ROS Kinetic's OpenCV 3.3 (same as cv_bridge)
RUN cd ORB_SLAM2 && \
    sed -i 's|^include(/home/wang/software/opencv/opencv-3.2.0.bin/OpenCVConfig.cmake)|find_package(OpenCV 3 REQUIRED)|' \
        CMakeLists.txt Examples/ROS/ORB_SLAM2/CMakeLists.txt && \
    . /opt/ros/kinetic/setup.sh && \
    cd Thirdparty/DBoW2 && mkdir -p build && cd build && cmake .. -DCMAKE_BUILD_TYPE=Release && make -j${JOBS} && \
    cd ../../g2o && mkdir -p build && cd build && cmake .. -DCMAKE_BUILD_TYPE=Release && make -j${JOBS} && \
    cd ../../../Vocabulary && tar -xf ORBvoc.txt.tar.gz && cd .. && \
    mkdir -p build && cd build && cmake .. -DCMAKE_BUILD_TYPE=Release && make -j${JOBS} ORB_SLAM2

# ROS (rosbuild) node: viewer hard-coded on in ros_stereo.cc -> off (headless); link error
# "libboost_system.so: DSO missing from command line" -> add -lboost_system to LIBS (image copy only)
RUN cd ORB_SLAM2 && sed -i 's|ORB_SLAM2::System::STEREO,true)|ORB_SLAM2::System::STEREO,false)|' Examples/ROS/ORB_SLAM2/src/ros_stereo.cc && \
    sed -i 's|^\${PROJECT_SOURCE_DIR}/../../../lib/libORB_SLAM2.so|&\n-lboost_system|' Examples/ROS/ORB_SLAM2/CMakeLists.txt && \
    . /opt/ros/kinetic/setup.sh && export ROS_PACKAGE_PATH=${ROS_PACKAGE_PATH}:/opt/dsm/ORB_SLAM2/Examples/ROS && \
    cd Examples/ROS/ORB_SLAM2 && mkdir -p build && cd build && \
    cmake .. -DROS_BUILD_TYPE=Release -DCMAKE_MODULE_PATH=/opt/dsm/ORB_SLAM2/cmake_modules && make -j${JOBS} Stereo && \
    ls -la ../Stereo

# catkin workspace: the repo root carries an (empty) CATKIN_IGNORE, so cloning the whole repo into src/ builds nothing;
# link the two catkin packages individually instead.
RUN mkdir -p /catkin_ws/src && ln -s /opt/dsm/surfel_fusion /catkin_ws/src/surfel_fusion && \
    ln -s /opt/dsm/kitti_publisher /catkin_ws/src/kitti_publisher && \
    . /opt/ros/kinetic/setup.sh && cd /catkin_ws && catkin_make -DCMAKE_BUILD_TYPE=Release -j${JOBS} && \
    ls -la devel/lib/surfel_fusion/surfel_fusion

# demo scripts last (copied separately so editing them does not rebuild everything)
COPY docker /opt/dsm/docker

ENV ROS_PACKAGE_PATH=/opt/ros/kinetic/share:/opt/dsm/ORB_SLAM2/Examples/ROS \
    LD_LIBRARY_PATH=/opt/dsm/ORB_SLAM2/lib:/opt/dsm/ORB_SLAM2/Thirdparty/DBoW2/lib:/opt/dsm/ORB_SLAM2/Thirdparty/g2o/lib:/usr/local/lib \
    ROS_MASTER_URI=http://localhost:11461

CMD ["bash", "/opt/dsm/docker/run_demo.sh"]
