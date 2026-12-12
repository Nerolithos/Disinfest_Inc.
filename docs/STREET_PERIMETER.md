# 00F street

The playable street/lobby is a closed 92 × 88 m area. The continuous foundation is level with the asphalt and still supports the side alleys around the back of the building. Four overlapping invisible hulls are on collision layer 6 (the player mask includes this layer; camera and line-of-sight rays intentionally do not). The original glass entrance, reception desk, gates and east stair remain on the real level.

Outside the collision limits, a single continuous ground surface, repeated avenue lamps, transit shelters and deterministic, batched mid-rise façades fade into overcast distance haze. This is original Godot art, not an external panorama. The background is visual rather than an infinitely walkable world.

Run `Godot --headless --path . --script tests/street_perimeter_test.gd` from the game directory. This enters the actual main scene, probes 182 ground points, walks or sprints into all four sides and corners, checks that camera rays pass, and then walks in through the original lobby entrance. To capture native frames, remove `--headless` and set `DISINFEST_STREET_CAPTURE=/tmp/disinfest-city`.
