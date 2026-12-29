# Experimental implicit four-wheel force backend

The experimental backend couples tangential tire contact and motor control.
It uses `implicit_wheel_contact.hpp` from `libxgc-math-control-dev`.
See the normal-load limitation below before interpreting any results.

## Selection

For an existing simulation world, supply the service reference and target
provided by its host.

```bash
roslaunch --wait gazebo_sim_scout spawn_selectable.launch ns:=ugv1 \
  simulation_service_ref_json:="$SIMULATION_SERVICE_REF_JSON" \
  target_id:="$SIMULATION_TARGET_ID" dynamics_mode:=wheel_physics \
  wheel_physics_backend:=implicit_brush
```

Use `wheel_physics_backend:=ode` for the standard model. The unicycle
does not accept implicit brush contact. Switching models requires a respawn.

## Physical changes

The new backend owns motor AND tangential contact forces. It does not start
ros_control, the old four wheel controllers, the skid-steer allocator, or the
unicycle plugin. Wheel ODE tangential/torsional friction is disabled locally;
normal collision support and obstacle normal impulses remain in ODE. No global
world friction/solver setting changes. Optional passive drag is applied once by
the coupled kernel, not also by joint damping.

Each step obtains whole-assembly COM, mass and yaw inertia from actual link
inertias, including parallel-axis terms. Wheel spin inertias are projected on
actual joint axes. Collision cylinder radii, contact positions and wheel axis
signs are read from Gazebo. The kernel uses the exact planar spin moment arm at
the selected contact centroid, not mounting-joint track or an extra -R*Fx torque.

The new nominal allocator uses contact-center geometry with explicit unity
`brush_allocation_gain` and `brush_yaw_calibration`. The old 1.01/1.46 calibration
is NOT transplanted onto a new tire law. Those new scalars are calibration
parameters, not evidence that physical wheel-rate differences equal chassis yaw.
Changing the tire law requires new joint-response comparison before calibration.

The high-fidelity path keeps ONE 5 ms pure command delay and NO extra command
lag (`DelayedPlanarVelocity({delay,0,0})`). The new wheel impedance and real wheel
inertia themselves create dynamic response.

## Normal feedback and co-simulation boundary

Contacts are collected on WorldUpdateEnd. Gazebo's raw Contact.hh documents
wrenches in world coordinates; the appropriate body1/body2 force is selected.
For each wheel, positive world-Z force is summed and a force-weighted contact
centroid retained. The next Begin uses this completed-step normal load, rejecting
stale samples and detached geometry. No constant mg/4 fallback is supplied.
Support changes reset tread state. Contact filtering/subscription is local to
this model; SetNeverDropContacts is not changed globally.

**Known limitation (observed with Gazebo 11.15.1, ODE).** The plugin takes the normal load from the
Z component of `Contact::wrench`, which Contact.hh documents in world coordinates. In the HOLD fixture
(`test/native/verify.py`) the same component followed the angle of the rotating wheel link instead: a half
sine of the wheel angle, zero for half a wheel revolution, while rotating the force by the pose of the
wheel link gave a constant load of mg/4. The tires then have grip only for half of the wheel angles, and a
vehicle that has been commanded to stop can keep sliding. The fixture therefore reads the rest of this
model from the speed of its wheels, which the plugin does control. A corrected load needs the wrench
expressed in world coordinates (or the force projected on the contact normal) and a replay on the Gazebo
versions in use.

The kernel predicts velocity while solving forces; those velocities are never
written to Gazebo. Only `wheel->AddForceAtWorldPosition` and `joint->SetForce`
are used. ODE integrates actual motion. Thus obstacle impulses are not erased
by a following velocity command, unlike the intentionally simplified mode.

However, this is a **partitioned co-simulation**. Previous-step normal load,
ODE normal-contact smoothing, full 3D constraints and the reduced tangential
inertia can cause differences from the standalone kernel. Its discrete energy
proof does NOT establish the whole ODE/plugin system's stability. This must be
checked with real SDK compilation and joint-response/step-size replays.

## Validity, stops and diagnostics

Initial scope is static, near-horizontal hard support and near-planar motion.
Roll/pitch above 5 degrees, moving support, invalid parameters, nonfinite feedback,
unsupported step (>20 ms), bad wheel geometry or solver nonconvergence latch a
fault. A fault stops drive writes rather than silently changing model. This is
not a terrain/rollover/deformable-ground simulator, and the isotropic brush is
not a complete pneumatic tire or independently identified Scout firmware.

Normal Stop uses the delay then physical braking. Hold clears delayed commands
and motor tracking state even while paused; force writes remain on the physics
thread, and a held robot uses zero wheel references (not an instantaneous
kinematic halt). Reset clears prior-epoch contact/motor states. Fault/Hold are
not a replacement for real-robot safety systems. No real robot is touched.

Published `joint_states` are actual joints. `simulation/implicit_wheels` reports
four rows: physics time, target/measured wheel speed, normal load, applied Fx/Fy,
motor torque, **predicted** surface slip, tread deformation, motor error, KKT
residual and iteration count. `simulation/dynamics_fault` is latched and must be
checked alongside ground truth; a model existing in Gazebo is not proof it moves.

## Verification

The source wiring checks are in `test/test_implicit_wheel_wiring.py`.
The separate `test/implicit_wheel_runtime.test` requires an isolated Gazebo
world. Inspect normal loads before evaluating torque or motion.
See [native validation](native-validation.md) for known limitations.
