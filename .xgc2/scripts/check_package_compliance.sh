#!/usr/bin/env bash
set -euo pipefail

descriptor=.xgc2/product.yml
[[ -f $descriptor ]] || descriptor=.xgc2/release.yml
grep -q '^id: xgc-gazebo-classic-scout$' "$descriptor"
grep -q '<name>gazebo_sim_scout</name>' scout/package.xml
grep -q 'ros-noetic-xgc-scout-description (>= 0.4.10-16)' "$descriptor"
test -f scout/launch/mini_description.launch
test -f scout/urdf/mini.xacro
test -f scout/rviz/navigation.rviz
test ! -e scout/launch/spawn_simple.launch
test ! -e scout/src/gazebo_model_odom.cpp
test ! -e scout/src/odom_to_tf.cpp

if grep -rInE '\$\(find scout_description\)/(launch|rviz|urdf)' scout/launch scout/urdf scout/rviz; then
  echo "gazebo_sim_scout still consumes nonvisual scout_description paths" >&2
  exit 1
else
  rc=$?
  [[ $rc == 1 ]] || exit "$rc"
fi

python3 -m unittest discover -s scout/test -v
# This boundary needs the versioned ROS/Gazebo build image; the separate
# control-core job intentionally runs its deterministic tests without ROS.
set +u
source /opt/ros/noetic/setup.bash
set -u
python3 scout/test/gazebo_surface_contract.py

# A non-empty world VRPN configuration selects the bridge, not the Scout model.
if grep -Fq 'gazebo_sim_vrpn_bridge' scout/package.xml ||
   grep -Fq 'xgc-gazebo-classic-vrpn-bridge' "$descriptor" ||
   grep -Fq 'ros-noetic-xgc-gazebo-sim-vrpn-bridge' .xgc2/scripts/package_debs.sh; then
  echo 'The selected world owns VRPN. Do not require the server for a Scout model.' >&2
  exit 1
fi
test -s LICENSES/BSD-3-Clause.txt
test -s LICENSES/westonrobot-scout_ros-LICENSE.txt
echo "Package compliance checks passed."
