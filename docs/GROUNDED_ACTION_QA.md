# Grounded Space action: sprint into slide tackle

While walking or running upright, press Space to spend 22 stamina and flow
through acceleration, low heel contact and a step-out. Movement controls the
approach. Standing still, Space instead plays a brief wave and smile without
spending stamina. Water keeps Space for rising.

- A real collision capsule generates the travel. The ankle pose contracts
  near low obstacles; glancing collisions project along the surface, and a
  direct obstruction ends the driven travel.
- Only the first uncovered enemy in the low shoe corridor receives contact.
  A successful hit does not interrupt the character's motion or pose. No
  visual effects, camera shake, world-clock changes or forced camera turns
  are emitted by the slide. The retained surface and contact sounds are audio only.
- Pose overlaps use monotone Hermite resampling and smooth eased joins. The
  action matches the current bones on entry; holding movement blends directly
  back to the active walk/run and avoids a neutral pause at the end.
- The three retargeted pose clips are Quaternius UAL 2 CC0, resampled without
  source travel. The local data file includes all three source digests.

## Reproduce

```sh
godot --headless --path . --fixed-fps 60 --script tests/check_ground_actions.gd
godot --path . --fixed-fps 60 --script tests/check_ground_actions.gd -- --screens
godot --headless --path . --script tests/submerged_floor_test.gd
```

The fixture starts at the real Main entry and sends mapped keyboard events.
Mac Godot 4.7.2 / Metal: 27 checks, no failures; 4.13 m travel, 9.55 m/s peak,
0.49 m pelvis drop, 0.62 m lead heel, first/second targets 1/0. Glancing wall contact preserves safe tangent motion. Neither a full
wall nor a 0.44 m furniture surrogate lets the player or attack through.
The native side capture is written to `/tmp/disinfest-ground-slide-clean-side.png`.
