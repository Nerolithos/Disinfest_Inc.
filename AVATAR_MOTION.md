# Avatar motion and camera

## Source
- **Quaternius (Paul Laulhé), Universal Animation Library, Standard edition**. The [publisher's pack page](https://quaternius.com/packs/universalanimationlibrary.html) and [publisher's release](https://quaternius.itch.io/universal-animation-library) both specify [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
- Public mirror used to fetch the unmodified Godot Standard glTF/BIN: [J-Ponzo/gltf-universal-animation-library](https://github.com/J-Ponzo/gltf-universal-animation-library/tree/main/glTF); [included CC0 text](https://github.com/J-Ponzo/gltf-universal-animation-library/blob/main/LICENSE).
- Source SHA-256: glTF `0ff075c7ad6855c5c2c37a171592ee8f0d6ab2f58259e2be77a9b63dd8027765`; BIN `6e65377d81558333c4093dbb144a48fd19019343d82b1a3a7992a98ec0e0543c`.

## Integration
`Walk_Loop`, `Sprint_Loop` and `Crouch_Fwd_Loop` are sampled from the original glTF animation channels. Source rotations and positions are evaluated with forward kinematics. Pelvis and shoulder transfer, foot position/pitch and arm directions are normalized into the VRoid actor's coordinate system and saved as editable packed curves; the source mannequin geometry is not included. Phase is matched at the leading left ankle. Godot uses source-derived poses for legs, torso and unoccupied arms, then solves the avatar's own hip/knee/ankle lengths, locks short planted contacts in world XZ, and reapplies its original hand grip and action layers. This is in-place motion, not root motion; live game collision and player speed still control travel. Foot placement is not personalized to stair risers. Hold **Shift + W/A/S/D** while standing with stamina to use the separate Sprint clip; release Shift to return to Walk.

To regenerate after obtaining the licensed glTF/BIN pair:

```sh
python3 src/player/bake_ual_motion.py PATH/AnimationLibrary_Godot_Standard.gltf assets/animations/quaternius_ual_locomotion.gd
```

The avatar itself remains the supplied VRoid model. Original weapon and interaction gestures are maintained as their own independent hand/stance layers.

Test on Mac or Godot CLI:

```sh
godot --headless --path . --script res://tests/check_avatar_locomotion.gd --quit-after 400
godot --headless --path . --script res://tests/check_avatar_gear.gd --quit-after 180
```

## Facial expressions and idle layers

The 57 source-model shape keys are retained. The original `standard.vrm` is VRM 1.0: `blink` resolves to `Fcl_EYE_Close`; the gaze mode is bone-based, and the artist's eye angle scale is about 9–13°. At runtime the Godot binder finds the active face mesh by named shapes (not export index); it preserves the supplied neutral at rest instead of layering on a smile. The eye/eyelash alpha cutoff is unchanged.

[UniVRM's Vrm10RuntimeExpression implementation](https://github.com/vrm-c/UniVRM/blob/master/Packages/VRM10/Runtime/Components/Vrm10Runtime/Vrm10RuntimeExpression.cs) informed separating expression intents, procedural eye motion, validation and applied morph values. The [VRM 1.0 procedural override specification](https://github.com/vrm-c/vrm-specification/blob/master/specification/VRMC_vrm-1.0/expressions.md#procedural-override) motivated separate eyelid/gaze/mouth priority so a blink does not stack on already-closing lids and exhaustion does not compete with pain. This is a GDScript implementation for the supplied Godot GLB, not pasted UniVRM code or a general-purpose VRM interpreter.

- Neutral: irregularly spaced blink cycles with faster close than reopen, no smile. After standing still the operator glances around briefly with the head and both eye bones, without moving the player's camera/aim.
- Concentration: brow/lid changes during attacks, interactions, dodges and sneaking. Sprint and depleted stamina drive shallow mouth opening, which subsides when stamina returns. Hurt gets brow and mouth precedence; death closes the eyes and cancels other expression layers.
- Idle motion: 48 actual source samples from Quaternius Standard CC0 `Idle_Loop` (2.50 s), `Idle_Torch_Loop` (1.25 s), `Pistol_Idle_Loop` (1.67 s) and `Crouch_Idle_Loop` (2.92 s). Centered pelvis translation, shoulder/torso movement and head pitch retarget to this model rather than importing the reference mannequin's proportions. The runtime chooses by current equipment and posture, blends in/out, and does not replace the hand mounts or introduce root motion. First-person excludes the full model, including the face, and does not apply the third-person idle sway.

The same generator command above writes both locomotion and idle samples. Headless integration test:

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/check_avatar_expression.gd --quit-after 800
```

Optional native test with real rendered closeups (creates no repository media):

```sh
mkdir -p /tmp/disinfest-face
godot --path . --resolution 850x540 --fixed-fps 60 --script res://tests/check_avatar_expression.gd --quit-after 800 -- --screens
```

## Occasional standing idles

- **Stretch and yawn:** Carnegie Mellon University Graphics Lab Motion Capture Database (NSF EIA-0196217), trial `141_13`. [Database terms](https://mocap.cs.cmu.edu/), [Bruce Hahne BVH conversion on GitHub](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/141/141_13.bvh). The database permits using this motion in products, not directly reselling the motion data even in a different format. Only the reduced, transformed game animation is bundled, not the source BVH.
- **Head scratch:** Atxa Landa, Rodriguez, Lazkano and Kucherenko, [StayStill code](https://github.com/Enekoassets/StayStill) and [dataset v1](https://zenodo.org/records/18741736), `lafan/actions/sc_hea_2_02.bvh`. MIT license and copyright retained in `assets/animations/STAYSTILL_LICENSE.txt`.
- Both clips are baked to 24 Hz non-looping upper-body direction samples in `assets/animations/staystill_idle.gd`. The feet, character position, camera, and equipped item state remain under gameplay control. Yawn uses the existing VRoid mouth/lid morphs; scratch uses a free hand, mirroring the take if needed. A crowbar may be carried during a moderated stretch; aiming a pistol is left undisturbed.
- The overlay follows the [Godot AnimationNodeOneShot source](https://github.com/godotengine/godot/blob/master/scene/animation/animation_blend_tree.cpp) FIRE/FADE_OUT behavior, implemented directly for this rig's CPU retargeter rather than adding a second skeleton driver. After 8–16 seconds of uninterrupted standing idle, it alternates available variations. Movement or interaction resets the timer and fades out the pose. First-person arms don't play these third-person idles.

To rebuild the sampled tracks after obtaining the two source files:

```sh
python3 src/player/bake_idle_flourish.py 141_13.bvh sc_hea_2_02.bvh \
  --yawn-frames 32 321 --scratch-frames 9 86 --output assets/animations/staystill_idle.gd
```

SHA-256: `141_13.bvh` is `0a8c44e0b03a8eb07b7a4a4b4c2e0210467df47af250bb23ef7b09db24140b6d`; `sc_hea_2_02.bvh` is `33eb81f90c991aa75c721f95debbf010223c286f7b38ae8baa821ea877143c90`.

## Sprint recovery and ground-action chain

- Sprint for at least a brief actual stride, release Shift and come to a stop in the same short release window. In third person the left palm settles onto the hip while the torso and mouth show about three short breaths. Movement, crouch, damage and another action interrupt recovery. This does not freeze the controls or alter stamina regeneration. A lit torch temporarily clips onto the chest to preserve orientation; a supported precision tool keeps both grips instead of moving its off hand to the hip.
- **Space** from an upright ground stance spends 22 stamina. One collision-driven step accelerates into a low heel skid, then releases through a weight-bearing step-out. It follows the movement direction or faces forward with no movement input. The short approach is invulnerable; the low skid has one narrow swept hit corridor and can tag only the first exposed enemy. A solid edge shortens the heel extension, glancing collisions project onto the wall tangent, and a head-on obstacle or ledge stops the skid. Neither the camera nor the collision capsule spins. The slide has no visual effects, no camera shake, and no motion interruption on a hit. Taking damage, entering water, or changing floors cancels the ground action.
- The sprint-recovery torso still uses [Quaternius Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) CC0 accents. The new slide resamples **Slide_Start / Slide_Loop / Slide_Exit** from [Quaternius Universal Animation Library 2](https://quaternius.com/packs/universalanimationlibrary2.html) (CC0), via the public [KinemIQ source previews](https://kinemiq.app/animations/move-slide/). We preserve local ankle and torso shape, discard source travel, retime the three pose curves to 0.88 seconds with eased overlaps, match the current VRoid pose at entry, and blend out to an active stride when movement is held. See [Grounded Action QA](docs/GROUNDED_ACTION_QA.md) for actual gameplay measurements.

  ```sh
  python3 src/player/bake_slide_motion.py slide_start.glb slide_loop.glb slide_exit.glb assets/animations/quaternius_ual2_slide.gd
  godot --headless --path . --fixed-fps 60 --script res://tests/check_ground_actions.gd
  ```


## Swimming pose

The same supplemental bake also samples 32 poses from each CC0 Quaternius `Swim_Idle_Loop` and `Swim_Fwd_Loop` (both named in `assets/animations/quaternius_ground_actions.gd`). The latter is normalized into the VRoid's upright local axes. The visual body then inclines as measured real horizontal travel rises, and relaxes toward vertical sculling/flutter during stillness or ascent. This never changes the capsule, gravity, air, water rules or camera. Hand-held tool models are temporarily stowed, without changing slot, inventory or ammunition. The equipped tool immediately reappears on land. If powered, the flashlight works independently from its chest clip; first-person keeps a modest visible arm stroke and no swim lean on the camera.

The water form uses a compact kick: the source lateral thigh and shin components are scaled to 30% and 25% respectively before normalizing, preserving the front/back bend and close. Both arm pulls share one phase and are paired from the source left/right samples, so they extend, sweep and recover together.

## First-sighting greeting

Spot an undisguised enemy inside the current camera, with an unobstructed eye ray, while standing still and not handling the scoped equipment. After a short quiet moment the player raises the left hand, gives a brief wave, then relaxes the hand and returns to the neutral expression. It is one-shot per distinct enemy on that floor. Movement buttons, an action, deliberate camera input, a blocked sight line, damage, or an enemy's imminent attack cut the gesture short. Tactical cutaway walls still block the player's sight rays. No AI/health/interaction/movement rules change. First person keeps the same camera and shows a restrained hand wave; the avatar's face is naturally out of view. An active flashlight is clipped to the chest while the hand is raised and then returned, with no battery changes.

Motion reference: **Carnegie Mellon University Graphics Lab Motion Capture Database**, trial **141_16 Wave Hello** (NSF EIA-0196217; [database terms](https://mocap.cs.cmu.edu/), [Bruce Hahne BVH conversion](https://github.com/una-dinosauria/cmu-mocap/blob/09a07f54f3bbb58797325f009282d0b2048a2871/data/141/141_16.bvh)). The shipped data is a reduced, mirrored sample of right-arm direction (frames 13–105, zero based) and a small head accent. Original BVH is not bundled. VRoid wrist articulation, the timing envelope, eye/mouth shape-key weights, and the visibility and interruption rules are original authored game layers. Raw BVH SHA-256: `d428d2c4fa8873d077537567ad32c95b9687a479a10522d314b203fddea37daf`.

```sh
python3 -B src/player/bake_greeting.py 141_16.bvh assets/animations/cmu_greeting.gd
godot --headless --path . --fixed-fps 60 --script res://tests/check_avatar_greeting.gd --quit-after 1500
```

## Handed tool correction

The source crowbar claw is the named `CrowbarClawTip` mesh above its straight tail; the flashlight's emissive `Cylinder` is its true emitting end. VRoid thumb/index positions are on local +Z for both hands, while distal finger axes are −X (right) and +X (left). The active props' forward ends are oriented towards those thumb sides. The crowbar's curved offset sits on the outward knuckle side, not against the arm. Both wrist frames align the projected finger axis with the actual elbow-to-wrist line; near a parallel axis, previous twist is transported instead of choosing a reversing fallback. The carry claw rises above the fist, the flashlight's low elbow keeps its forward light fixed, and the action arc preserves the same grip. Chest dock, hand-off and equipment hierarchy are not replaced.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/check_tool_handedness.gd --quit-after 900
godot --path . --resolution 1050x680 --fixed-fps 60 --script res://tests/check_avatar_gear.gd -- /tmp/tool-poses
```

## Two-hand long-prop carriage

Animation-only source: [Godot Third Person Shooter demo, player GLB](https://github.com/godotengine/tps-demo/blob/a82f15448e9b015440d3bbdf5e10801b260c4e9f/player/model/player.glb) (© 2018 Juan Linietsky and Fernando Miguel Calabró, [author's asset notice](https://github.com/godotengine/tps-demo/blob/a82f15448e9b015440d3bbdf5e10801b260c4e9f/LICENSE.md), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)). Source SHA-256: `16b783ec2e19245d034326d401796b9bd2635de75f4e38917854316abeee4f9c`. The four clips are `Idlecombatrest-cycle`, `walking_gun-cycle`, `running_gun-cycle`, and `Idlecombat-cycle`. Changes: sample each clip down to 32 body angles/elbow-pole pairs; remove source offsets and retarget to the supplied VRoid model. No source mesh, art, camera, weapons, project scripts, firing mechanics, or root motion is reused.

The original VRoid-specific layer poses the stock to the right of the animated torso, then solves both elbows and wrists against the same visual prop transform. First-person/scope blends to its own carriage pose. Recoil runs through the shared pose rather than moving the prop out of either hand. The active camera and combat direction remain independent; visual facing is constrained for avatar clearance at the most extreme view angles. The dedicated test uses the game's actual skinned shirt triangles and source prop geometry, including the rear pad and forward edge of its stock, rather than relying on a small palm offset alone.

```sh
python3 -B src/player/bake_prop_carriage.py player.glb assets/animations/godot_tps_carriage.gd
godot --headless --path . --fixed-fps 60 --script res://tests/check_prop_carriage.gd
```

### Back carry and draw

An owned slot-6 prop can now remain diagonal against the animated back when not selected. The exact same scene node moves to the right side and then to the two handheld sockets when selected. The reach precedes movement; the support hand closes near the end. Selecting another slot reverses the path from the current phase, without spawning a duplicate. Swim releases the visual hands, retaining inventory and ammunition. All animation timing is separate from the underlying equip state.

The shoulder and elbow accent is a reduced sample of the same attributed Godot TPS source's `Cannon_activation-noexp` clip, used only as an upper-body gesture. The back-to-hand trajectory and prop constraints are original, authored for these two game meshes. No robot, source visual, mirror prop, weapon model, or real-world technique was reused. `tests/check_long_prop_carry.gd` verifies back/hand positions, both contacts and source mesh extents against the animated torso in all three views.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/check_long_prop_carry.gd
```

## Furniture traversal and quiet water break

Walk or run toward an eligible chair/bench or table and press **Space**. A chair uses a compact supported step-over; a table uses a longer hand-assisted climb-over. A full capsule sweep under the ceiling, across the obstacle and into the landing, plus a final standing-volume and ground check, determines whether the move is available. A wall, adjacent furnishing or an unsafe landing vetoes the move; a detected piece of eligible furniture never triggers a slide if vaulting is unsafe. Ground Space still slides when the moving path is unobstructed and waves while stationary. Submerged Space remains swim rise. Chairs, desks, and tables with a known visual profile opt in; shelves, plants, beds, and objects floating on a fully flooded floor do not.

Approach a chair from its usable side and press **E** to sit on its fitted seat, take a sip from a small cup, and get up. This does not use a pickup slot, change HP or stamina, or display an E badge. Real doors, quest objects and pickups keep their normal interaction priority. E/Space during the seated portion can skip straight to the rising action. The chair hull is the only body excepted, and only during the validated seat sequence; the traversal never excepts its obstacle.

Motion sources: **Quaternius / Paul Laulhé**, [Universal Animation Library 1](https://quaternius.com/packs/universalanimationlibrary.html) and [Universal Animation Library 2](https://quaternius.com/packs/universalanimationlibrary2.html), both [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). These are the KinemIQ public retargeted previews — [SafetyVault](https://kinemiq.app/animations/move-vault/), [ClimbUp_1m](https://kinemiq.app/animations/move-climb-up-1-m/), `Sitting_Enter`, `Sitting_Idle_Loop`, `Sitting_Exit`, and `Consume` — resampled into local FK pose curves. All source geometry and root travel were discarded; each clip SHA-256 is recorded in `assets/animations/quaternius_furniture_actions.gd`. Godot owns travel and the floor; adapted wrist targets, foot placements, furniture mesh profiles, open-rim cup, and dedicated finger wrap are original project work.


Seat poses use different feet, pelvis and torso targets for the plastic chair, office chair, upholstered lounge chair and wooden bench. The two deepest chairs have matching depth limits in their model and collision hull. QA samples the actual deformed pelvis, shoe soles and lower legs against chair mesh triangles. It reports front and rear contact separately, so a single point of skirt contact cannot mask a floating seat.

While seated, the skirt uses its own skinned panel bones rather than following the upper-leg pivot as one stiff panel. The correction blends back to the original bind at stand-up. It does not remove body vertices or alter the avatar source. The cup uses a dedicated five-finger wrap, forearm-aware wrist rotation and mouth-facing outer rim; the prop appears after the grip closes.

The idle left hand follows a real armrest where one is available; otherwise its landing target samples the current deformed skirt under the palm and fingertips. The sit-down path approaches from outside and above, independently of the torso blend, to avoid sweeping through the skirt.

```sh
python3 src/player/bake_furniture_motion.py PATH_TO_CC0_PREVIEWS assets/animations/quaternius_furniture_actions.gd
godot --headless --path . --fixed-fps 60 --script res://tests/furniture_action_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/seat_fit_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/cup_grip_test.gd
godot --headless --path . --fixed-fps 60 --script res://tests/seated_skirt_fit_test.gd
```

### Seated skirt clearance

`SeatedSkirt.gd` starts from the original four front/side skirt joints. It folds them around the waist rather than around the thigh socket, follows each live knee direction, and offsets the side pleats just outside the thigh. The neighboring panels share one fold angle and belt reference so their original pleats stay connected. Back panels keep their original cushion contact. The correction blends with the real sitting controller and resets completely during stand-up. No leg or dress geometry is removed; the source asset, running and walking stay unchanged.

`tests/seated_skirt_fit_test.gd`: the actual E-key seat path on lounge, side chair, office chair and pool bench; skin-weight-selected hem and thigh samples, both garment sides, smooth transition, and restored original upright binding.

In a usable chair, E sits the player and drinks once. The sip, including cup handling, lasts 2.58 s; the entry and exit clips keep their original speeds. The player stays seated once the cup is put away. E again stands up; an early second press waits until the cup is lowered.

## Grounded travel and braking

The Quaternius source motion is still the base. The visual layer measures actual horizontal speed and body rotation (not camera orbit) to shorten the last step, settle the knees, bank into a change in direction, and let the head and eyes lead the shoulders. Hair overlap responds to the same turn. The display-only shoe correction uses bind-relative heel and toe tangents measured on this particular pair of shoes after FK blending. It is not per-stair IK, and it leaves first person, seating, swimming, vaulting and the airborne part of sprints alone. Changing the avatar requires re-measuring those tangents.

Run `godot --headless --path . --fixed-fps 60 --script res://tests/check_avatar_inertia.gd`. For the native comparison, omit `--headless` and append `-- --proof=/tmp/your-existing-capture-directory`. Seed 2701 walks forward, turns right, brakes and then tests a mirrored turn. Across 102 sampled walk/turn/stop frames, the lowest skinned sole relative to the player base went from −43.8…+13.4 mm to +0.5…+6.7 mm. The maximum fore-aft ankle gap below 1 m/s during this stop was 20.7 cm, down from 44.7 cm, with the same 2.567 m net displacement. This is a flat-ground comparison, not a claim of contact on arbitrary geometry.

## Ground travel and sound review

[Native street capture](docs/media/stride-review.mp4) · 4.6 seconds, 30 fps, silent, external inspection camera. The movement uses the real player controller and the equipped crowbar.

The controller accumulates horizontal travel after collision. Each whole step alternates the contact side. Walk and sprint share a phase, with the sprint curve sampled eight slots later to account for its airborne start. The first-person camera follows that phase with a damped amplitude. A stationary camera loses its walking offset without playing the step in reverse.

For third-person upright travel the leg solver gives early stance priority over joint smoothing. The trailing foot releases gradually when the capsule passes the reach of the planted leg. These adjustments target level ground. Stairs still use the original controller and do not have independent per-tread IK.

Enemy hearing uses the surface under the alternating shoe. Walking and crouching use 69% of the base radius on carpet, 86% on dirt or grass, and 119% on metal or water. Sprinting retains its 14 m base radius. Building awareness can amplify those radii. If the closest eligible target is a pickup, other pickups within 85 cm compete by distance to a point 36 cm ahead of the character.

Run from the Godot project directory with Godot 4.7.2.

```sh
godot --headless --fixed-fps 60 --path . -s res://tests/check_stride.gd
godot --headless --fixed-fps 60 --path . -s res://tests/check_avatar_inertia.gd
godot --headless --fixed-fps 60 --path . -s res://tests/check_interaction_reach.gd
```

The stride test measures ankle travel during early stance and the difference between a noise event and the animation's contact phase. It does not measure sound device latency. The interaction test pins an archive on floor 3 if the current theme rotation selects another environment.

## 0.8.3 · Stairs and overlapping motion

This revision supersedes the level-ground limitation above on PhysicalStairwell flights. The collision hull supplies the run, rise and tread count. Shoes sample the visible stair tops while the player still travels on the ramp. The torso anticipates the grade, and the hair and skirt have separate damped responses. Two-handed equipment moves at the common grip frame. Idle weight shifts and a downward glance precede longer gestures.

The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217. The [CMU Graphics Lab](https://mocap.cs.cmu.edu/) take [02_03](https://github.com/una-dinosauria/cmu-mocap/blob/master/data/002/02_03.bvh) contributes normalized upper-arm and forearm directions to sprinting. Rebuild with `python3 src/player/bake_run_overlap.py /path/to/02_03.bvh > assets/animations/cmu_run.gd`. The source recording is not bundled.
