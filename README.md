# Gazebo Classic Scout

Simulate a Scout Mini with Gazebo Classic 11 and ROS Noetic on Ubuntu 20.04.
The package includes wheel and unicycle dynamics, a robot description
launcher, ground-truth telemetry, and optional simulated sensors.

## Install and inspect

```bash
sudo apt install ros-noetic-xgc-gazebo-sim-scout
source /opt/ros/noetic/setup.bash
roslaunch --files gazebo_sim_scout mini_description.launch
```

## Run

The simulation host supplies a prepared world path, its simulation-v1
service reference and the target ID. In an isolated simulation environment
with those inputs and a ROS master, start the wheel model with

```bash
roslaunch --wait gazebo_sim_scout accurate.launch \
  world_name:="$SIMULATION_PREPARED_WORLD" \
  simulation_service_ref_json:="$SIMULATION_SERVICE_REF_JSON" \
  target_id:="$SIMULATION_TARGET_ID" dynamics_mode:=wheel_physics
```

Use `dynamics_mode:=unicycle` for prescribed planar motion. Model
selection takes effect at spawn. The experimental implicit wheel model
has known normal-load limitations. Verify chassis motion independently
of commanded wheel speed. See [dynamics](scout/docs/dynamics_modes.md),
[HOLD](scout/docs/hold_contract.md) and
[validation limits](scout/docs/native-validation.md).

## Build and check

Run `bash .xgc2/scripts/build_debs_in_docker.sh` from the repository root
with Docker and the signed archive available. The build uses the installed
scene SDK, math control headers and Scout messages. The geometry check
compares wheel contact surfaces against the retained CAD and converts
the robot description to SDFormat. Runtime visual assets come from
`ros-noetic-xgc-scout-description`.

See [NOTICE](NOTICE) for the upstream projects and license scopes.
