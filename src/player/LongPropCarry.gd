extends RefCounted
## Pure presentation state for one worn game prop. Transform is rig-space.
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
const HELD_SCALE := 0.80
const DRAW_SEC := 0.83
const STOW_SEC := 0.66
const BACK_AXIS := Vector3(0.54, -0.842, 0.0)
const BACK_ROLL := PI * 0.5
# Rig-space artwork offsets calibrated against the skinned shirt. The two
# imported visual profiles have different lateral breadth after the roll.
const RIFLE_BACK := Vector3(0.0, 0.053, -0.132)
const SHOTGUN_BACK := Vector3(0.0, 0.053, -0.122)

var id := ""
var phase := 0.0
var wanted := false
var hard_stow := false

func select(owned: String, in_hands: bool, emergency_stow: bool) -> void:
	if id != owned:
		id = owned
		phase = 0.0
	wanted = in_hands and not id.is_empty()
	hard_stow = emergency_stow or id.is_empty()
	if hard_stow:
		phase = 0.0

func tick(delta: float) -> void:
	if not hard_stow:
		phase = move_toward(phase, 1.0 if wanted else 0.0, delta / (DRAW_SEC if wanted else STOW_SEC))

func busy() -> bool:
	return not hard_stow and (wanted or phase > 0.0)

func ready() -> bool:
	return wanted and not hard_stow and phase >= 0.995

func right_weight() -> float:
	return smoothstep(0.045, 0.208, phase)

func left_weight() -> float:
	return smoothstep(0.65, 0.925, phase)

# Arms start traveling before fingers close. These two grip envelopes also
# reverse on stow: the support lets go out front; the main hand only opens
# once the prop is already docked.
func right_grip() -> float:
	return smoothstep(0.173, 0.223, phase)

func left_grip() -> float:
	return smoothstep(0.905, 0.985, phase)

func right_elbow(resting: Vector3) -> Vector3:
	# Trace the elbow around the outside of the shoulder first, then let it
	# hang as the object comes forward. No rigid raised elbow through the turn.
	var elbow_up := Vector3(-0.85, 0.18, -0.24)
	var elbow_clear := Vector3(-0.88, -0.44, -0.19)
	var elbow_front := Vector3(-0.61, -0.84, -0.15)
	var trail := elbow_up.lerp(elbow_clear, smoothstep(0.24, 0.58, phase))
	trail = trail.lerp(elbow_front, smoothstep(0.54, 0.82, phase))
	return trail.lerp(resting, smoothstep(0.78, 1.0, phase))

func left_hover() -> float:
	# Approach from on-screen below the prop; the palm meets it before the
	# fingers curl. Keeping it out of the rear half also keeps the arms apart.
	return 1.0 - smoothstep(0.68, 0.91, phase)

func transform_in(chest: Transform3D, held: Transform3D) -> Transform3D:
	# The object remains docked while the right hand reaches. It then travels
	# around the outside of the shoulder before rotating into the front pose.
	# Putting it back reverses the identical curve, including hand contact.
	# Quarter-turn along the prop's own long axis: same diagonal, but the
	# broad side rests against the back. Keep the roll during the initial
	# shoulder lift; the front pose still uses the unchanged grip frame.
	var worn_offset := SHOTGUN_BACK if id == "shotgun" else RIFLE_BACK
	var back := _pose(worn_offset, BACK_AXIS, Vector3.FORWARD, BACK_ROLL)
	# Clear the shear of the shirt before swiveling toward the shoulder; the
	# previous one-stage lateral path would skim through the torso with a flat dock.
	var released := _pose(Vector3(0.0, 0.064, -0.255), BACK_AXIS, Vector3.FORWARD, BACK_ROLL)
	var side_back := _pose(Vector3(-0.285, 0.035, -0.238), Vector3(0.09, -0.995, 0.0), Vector3.FORWARD, BACK_ROLL * 0.78)
	var side_mid := _pose(Vector3(-0.308, 0.052, -0.021), Vector3(0.06, -0.97, 0.24), Vector3.LEFT)
	var side_front := _pose(Vector3(-0.244, 0.021, 0.132), Vector3(0.30, -0.73, 0.62), Vector3.UP)
	var local_held := chest.affine_inverse() * held
	var t := phase
	if t < 0.23:
		return chest * back
	if t < 0.35:
		return chest * back.interpolate_with(released, smoothstep(0.23, 0.35, t))
	if t < 0.52:
		return chest * released.interpolate_with(side_back, smoothstep(0.35, 0.52, t))
	if t < 0.67:
		return chest * side_back.interpolate_with(side_mid, smoothstep(0.52, 0.67, t))
	if t < 0.80:
		return chest * side_mid.interpolate_with(side_front, smoothstep(0.67, 0.80, t))
	return chest * side_front.interpolate_with(local_held, smoothstep(0.80, 1.0, t))

func _pose(center: Vector3, forward: Vector3, up_hint: Vector3, axial_roll: float = 0.0) -> Transform3D:
	var direction := Grip.orientation(forward, up_hint) * Basis(Vector3.BACK, axial_roll)
	return Transform3D(direction.scaled(Vector3.ONE * HELD_SCALE), center)

