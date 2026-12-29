# Scout camera and Helios observations

Setting `enable_camera:=true` keeps the Gazebo depth sensor facing forward
along `camera_link` X. OpenNI image, depth, camera info and point cloud
headers refer to `camera_optical_frame`, with the configured `frame_prefix`.
The fixed joint maps optical right, down and forward to chassis −Y, −Z and
+X. The robot state publisher supplies this transform.

The single-robot `helios16.launch` pipeline publishes `/rslidar_points`.
With the default `rslidar_subscans:=1` the output remains XYZIR, one
snapshot per scan. To test motion distortion, add these arguments to an
existing launch with the native world, service reference and target ID.

    rslidar_rate_hz:=10 rslidar_subscans:=4 rslidar_hres:=360 rslidar_vres:=16

This requests 40 full ray grids per simulation second. Each 10 Hz output
sweep takes successive 90-column sectors from four different grids in order
of increasing azimuth. Budget for four times the raw ray and ROS traffic, or
reduce the grid resolution. Each return retains its sensor coordinates at
acquisition. No motion compensation is applied.

The PointCloud2 header carries the first sector's simulation time and the
laser frame. In timed mode each 32-byte point contains `x/y/z` float32 at
offsets 0/4/8, simulated `intensity` float32 at 16, `ring` uint16 at 20, and
`timestamp` float64 at 24 in absolute Gazebo seconds. The timestamp has
sector resolution. It comes from the block laser update, with no fabricated
intra-sector firing times. The converter drops incomplete sweeps on frame
changes, non-increasing times, gaps over 1.5 source periods or invalid grid
sizes. This tests a rolling sensor model and does not establish hardware
synchronization or an IMU-to-laser calibration.
