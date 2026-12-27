extends RefCounted
## Each grip is fitted to VRoid palm-local landmarks and the source prop geometry.
## VRoid fingers extend along +/- X; the knuckle row spans Z, curled palm is -Y.

# These are mesh-local measurements, independent of a posed skeleton.
# The claw tip and lens are actual named child meshes in the source GLBs.
const CROWBAR_HOOK := Vector3(0.0, 0.465, 0.195)
const CROWBAR_TAIL := Vector3(0.0, -0.050, 0.0)
const CROWBAR_GRIP := Vector3(0.0, 0.073, 0.0)
const TORCH_LENS := Vector3(0.0, 0.0, 0.156)
const TORCH_TAIL := Vector3(0.0, 0.0, -0.060)
const TORCH_GRIP := Vector3(0.0, 0.0, 0.021)
## Center of ScopedRifleProp's visual rear pad, not a gameplay aim origin.
const RIFLE_REAR_PAD := Vector3(0.0, 0.033, -0.375)
const LONG_RIGHT_PALM_CENTER := Vector3(-0.057, -0.016, -0.004)
const LONG_HANDLE_CONTACT := Vector3(0.0, -0.024, 0.0)

static func is_long_prop(item: String) -> bool:
	return item in ["scoped_rifle", "shotgun"]

static func mount(item: String) -> Transform3D:
	match item:
		"crowbar":
			# Hook rides on the outward knuckle side, not into the wrist.
			# Shaft +Y points toward the thumb (+Z in this rig).
			return _mount(Basis(Vector3.LEFT, Vector3.BACK, Vector3.UP), 0.68,
				Vector3(-0.061, -0.017, -0.001), CROWBAR_GRIP)
		"katana":
			# Quarter-turn around the art's own +Z length. Keep the hilt
			# at the same three-dimensional grip point in the right palm.
			return _mount(Basis(Vector3.BACK, PI * 0.5), 0.79,
				Vector3(-0.061, -0.017, -0.001), Vector3.ZERO)
		"pistol":
			return _mount(Basis(Vector3.DOWN, Vector3.BACK, Vector3.LEFT), 0.91,
				Vector3(-0.057, -0.016, -0.004), Vector3(0.0, -0.016, 0.009))
		"scoped_rifle", "shotgun":
			return _mount(Basis(Vector3.DOWN, Vector3.BACK, Vector3.LEFT), 0.80,
				LONG_RIGHT_PALM_CENTER, LONG_HANDLE_CONTACT)
		"flashlight":
			return _mount(Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK), 0.82,
				Vector3(0.060, -0.019, 0.001), TORCH_GRIP)
	return Transform3D.IDENTITY

static func _mount(frame: Basis, size: float, palm_center: Vector3, grip_point: Vector3) -> Transform3D:
	var scaled := frame.scaled(Vector3.ONE * size)
	return Transform3D(scaled, palm_center - scaled * grip_point)

static func barrel_frame(item: String) -> Basis:
	var m := mount(item).basis.orthonormalized()
	if item == "crowbar":
		return orientation(m.y, m.z)
	return orientation(m.z, m.y)

static func anatomical_frame(thumb_end: Vector3, distal_axis: Vector3, last_distal: Vector3, left: bool) -> Basis:
	# VRoid index and thumb lie at +Z of BOTH hands; finger tips extend
	# +X on the left and -X on the right. The tool's head belongs toward
	# the first sign and the fingers follow elbow-to-wrist, never backwards.
	var z := thumb_end.normalized()
	if z.length_squared() < 0.5:
		z = Vector3.BACK
	var distal := distal_axis - z * z.dot(distal_axis)
	var prior := last_distal - z * z.dot(last_distal)
	if prior.length_squared() < 0.015:
		var anatomical := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.80 else Vector3.BACK
		prior = anatomical - z * z.dot(anatomical)
	prior = prior.normalized()
	var strength := smoothstep(0.075, 0.32, distal.length())
	var f := prior.lerp(distal.normalized(), strength)
	if f.length_squared() < 0.018:
		f = prior if strength < 0.5 else distal.normalized()
	var desired := (f - z * z.dot(f)).normalized()
	# Even if the projected forearm crosses through zero and comes out on
	# the opposite side, transport the prior roll through a bounded step.
	var twist := atan2(z.dot(prior.cross(desired)), clampf(prior.dot(desired), -1.0, 1.0))
	var x := prior.rotated(z, clampf(twist, -0.45, 0.45)) * (1.0 if left else -1.0)
	return Basis(x, z.cross(x).normalized(), z)


static func orientation(forward: Vector3, up_hint: Vector3) -> Basis:
	var z := forward.normalized()
	var x := up_hint.cross(z)
	if x.length_squared() < 0.001:
		x = Vector3.RIGHT.cross(z)
	if x.length_squared() < 0.001:
		x = Vector3.UP.cross(z)
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)


# Avatar-local point at the center of the off-hand palm.
const LEFT_PALM_CENTER := Vector3(0.060, -0.018, 0.0)


static func pistol_support_palm() -> Transform3D:
	# A pose target in the prop's local frame, not a gameplay aim adjustment.
	var x := Vector3(-0.43, 0.11, 0.90).normalized()
	var z := x.cross(Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, z.cross(x).normalized(), z), Vector3(0.041, -0.039, 0.027))

static func rifle_support_palm() -> Transform3D:
	var x := Vector3(-0.73, 0.40, 0.55).normalized()
	var z := x.cross(Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, z.cross(x).normalized(), z), Vector3(-0.004, 0.017, 0.172))
