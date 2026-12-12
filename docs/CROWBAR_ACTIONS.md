# Crowbar attack variations

With the crowbar selected, left click cycles through the tool swing, left
jab plus right uppercut, and a side kick. A rejected click during cooldown
or with insufficient stamina does not advance the cycle. The movement
changes the avatar, not the player's physical heading or camera. The left
hand temporarily docks a lit flashlight on the chest clip without turning
it off. The crowbar moves to the right belt loop so the uppercut uses an
empty hand, and then returns to its original grip.

The swing and side kick each contact once at 0.15 s. The two-hit sequence
contacts at 0.140 s and 0.300 s, for 14 and 20 damage respectively. The combo
has a 0.445 s action lock and 0.65 s cooldown. The swing and kick are unchanged
at 0.36 s and 0.58 s. All still cost 12 stamina.
Cover blocks each contact; the game clock is not slowed.

Run `tests/crowbar_variety_test.gd` from the isolated Godot project to
verify real left-click input, tool ownership, animation and collision.
See also [combat gestures and Space](COMBAT_GESTURE_QA.md).
