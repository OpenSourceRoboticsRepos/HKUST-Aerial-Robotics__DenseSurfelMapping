#!/usr/bin/env python
# Headless version of kitti_publisher/scripts/publisher.py (same topics, same disparity->depth conversion,
# same 5 Hz rate), without the OpenCV window / "press any key to start". Python 2 (ROS Kinetic).
# Usage: kitti_publisher_headless.py <seq_dir> <n_frames> [rate_hz]
from __future__ import print_function
import os, sys, time
import rospy, numpy as np, cv2
from sensor_msgs.msg import Image
from cv_bridge import CvBridge

if __name__ == '__main__':
    path_name = sys.argv[1]
    n_frames = int(sys.argv[2])
    rate_hz = float(sys.argv[3]) if len(sys.argv) > 3 else 5.0
    rospy.init_node('kitti_publisher')
    br = CvBridge()
    left_pub = rospy.Publisher("left_image", Image, queue_size=100)
    right_pub = rospy.Publisher("right_image", Image, queue_size=100)
    depth_pub = rospy.Publisher("depth_image", Image, queue_size=100)
    # wait until ORB-SLAM2 (left+right) and surfel_fusion (left+depth) are connected
    t0 = time.time()
    while not rospy.is_shutdown() and (left_pub.get_num_connections() < 2 or right_pub.get_num_connections() < 1
                                       or depth_pub.get_num_connections() < 1) and time.time() - t0 < 120:
        time.sleep(0.2)
    print("[publisher] subscribers: left %d right %d depth %d" % (left_pub.get_num_connections(),
          right_pub.get_num_connections(), depth_pub.get_num_connections()))
    time.sleep(1.0)
    rate = rospy.Rate(rate_hz)
    sent = 0
    for image_index in range(n_frames):
        if rospy.is_shutdown():
            break
        l = path_name + "/image_0/%06d.png" % image_index
        r = path_name + "/image_1/%06d.png" % image_index
        d = path_name + "/depth_0/%06d.npy" % image_index
        if not (os.path.isfile(l) and os.path.isfile(r) and os.path.isfile(d)):
            print("[publisher] missing frame %d, stop" % image_index)
            break
        left_img = cv2.imread(l, 0)
        right_img = cv2.imread(r, 0)
        depth_np = 386.1448 / np.load(d)  # 00-02: fx*baseline / PSMNet disparity
        stamp = rospy.get_rostime()
        for pub, img, enc in ((left_pub, left_img, "mono8"), (right_pub, right_img, "mono8"),
                              (depth_pub, depth_np.astype(np.float32), "32FC1")):
            m = br.cv2_to_imgmsg(img, enc)
            m.header.stamp = stamp
            pub.publish(m)
        sent += 1
        if image_index % 50 == 0:
            print("[publisher] frame %d" % image_index)
        rate.sleep()
    print("[publisher] done, %d frames published" % sent)
