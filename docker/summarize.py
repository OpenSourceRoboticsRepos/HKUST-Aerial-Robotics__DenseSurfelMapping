#!/usr/bin/env python3
"""Parse surfel_fusion / ORB-SLAM2 logs of run_demo.sh and the saved model; print stats and [demo] RESULT."""
import os, re, sys, statistics as st
out, nframes = sys.argv[1], int(sys.argv[2])
sf = open(os.path.join(out, 'surfel_fusion.log'), errors='replace').read()
orb = open(os.path.join(out, 'orb_slam2.log'), errors='replace').read()
f = lambda pat, s=sf: [float(x) for x in re.findall(pat, s)]
fuse_total = f(r'fuse surfels cost ([\d.]+) ms')        # move_add_surfels + fuse_map, per frame
fuse_core = f(r'fusing total cost ([\d.]+) ms')         # fuse_map only
warp = f(r'warp end! cost ([\d.]+) ms')                 # deformation (pose-graph update) per frame
local = [int(x) for x in re.findall(r'we now have (\d+) local surfels', sf)]
pub = re.findall(r'publish point cloud with (\d+) points, inactive (\d+) points', sf)
mem = f(r'the process comsumes ([\d.]+) KB')
loops = re.findall(r'the loop info (\d+) <---> (\d+)', orb)   # covisibility/spanning-tree edges sent as 'loop' topic
loop_closures = len(re.findall(r'Loop detected', orb))           # ORB-SLAM2 LoopClosing
warp_calls = len(re.findall(r'warp kernel 0,', sf))
kfs = re.findall(r'keyframe number (\d+)', orb)
def stat(name, v, unit='ms'):
    if v: print('%-34s n=%4d mean %8.2f median %8.2f max %8.2f %s' % (name, len(v), st.mean(v), st.median(v), max(v), unit))
print('==== DenseSurfelMapping KITTI-00 demo summary ====')
print('frames published: %d, fused by surfel_fusion: %d, ORB-SLAM2 keyframes: %s' % (nframes, len(fuse_total), kfs[-1] if kfs else '-'))
stat('per-frame fusion (total)', fuse_total); stat('per-frame fuse_map only', fuse_core)
for k in ('initialize superpixels', 'generate superpixels', 'fuse superpixels'):
    stat('  FusionFunctions::' + k, f(r'FusionFunctions::' + k + r' cost ([\d.]+) ms'))
stat('surfel deformation (warp)', warp)
print('frames where the pose graph changed -> all surfels warped: %d' % warp_calls)
nonzero = [w for w in warp if w > 1.0]
print('pose-graph edges sent on orb_slam/loop (covisibility/parent): %d unique' % len(set(loops)))
print('ORB-SLAM2 loop closures detected: %d' % loop_closures)
if local: print('local (active) surfels at end: %d (max %d)' % (local[-1], max(local)))
if pub: print('published cloud at end: active(update>=5)+inactive = %s points, inactive %s' % (pub[-1][0], pub[-1][1]))
if mem: print('map memory at end: %.1f MB' % (mem[-1] / 1024.0))
pcd = os.path.join(out, 'kitti00.PCD'); ply = os.path.join(out, 'kitti00_mesh.PLY')
npcd = nply = 0
if os.path.exists(pcd):
    with open(pcd, 'rb') as fh:
        for line in fh:
            if line.startswith(b'POINTS'): npcd = int(line.split()[1]); break
if os.path.exists(ply):
    with open(ply) as fh:
        for line in fh:
            if line.startswith('element vertex'): nply = int(line.split()[2]) // 6
            if line.startswith('end_header'): break
print('saved %s: %d points (%.1f MB); %s: %d surfels as hexagon mesh (%.1f MB)' % (
    pcd, npcd, os.path.getsize(pcd) / 1e6 if npcd else 0, ply, nply, os.path.getsize(ply) / 1e6 if nply else 0))
ok = len(fuse_total) >= 0.8 * (nframes - 2) and npcd > 0 and nply > 0
print('[demo] RESULT: %s' % ('PASS' if ok else 'FAIL'))
