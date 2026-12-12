# Shotgun game presentation

The fictional Gatekeeper's visual front aligns with the current game aim at
the frame of an admitted click. Small, warm cut-paper fragments then appear
at that mounted point and are gone by 0.18 s. The effect is owned by the
current floor. No sparks are emitted while drawing, on empty input, or by
other equipment. The active capsule is not moved by the presentation.

The 0.48 s authored in-game upper-body and ankle curves preserve both hands
on the carried prop. The first pulse shifts the visible pelvis back and
tilts the chest; the rear foot lifts and repositions as the lead foot keeps
contact. A final bend and step return to the prior stance. The source is
original local rig code, not a downloaded animation.

```sh
godot --headless --path . --fixed-fps 60 --script tests/shotgun_presentation_test.gd
godot --path . --fixed-fps 60 --script tests/shotgun_presentation_test.gd -- --stills
```

The real Main mouse-input test checks all three game cameras. Mac results:
37/37 headless; 39/39 with two native stills. The visible rear foot changes
position by about 0.30 m and lifts by 0.085–0.087 m, the visible pelvis moves
back by 0.176 m, and the visible chest changes angle by around 0.43 rad.
Both palms stay within 14 mm of their intended mounted contacts. No change
to damage, ammunition, camera modes, or the Space slide visual style.
