extends RefCounted
## Snapshot the control before E: a pickup/door may disappear in its callback.
## All coordinates below are in the standard avatar's +Z-forward rig, not camera space.

enum Mode { NONE, TAP, PUSH, TAKE, READ }
const PAD := Vector3(.021766, .000416, -.000563) # L_Index3 distal skin in bind space
const ELBOW := Vector3(.67, -.88, -.24)

var mode := Mode.NONE
var world := Vector3.ZERO
var local := Vector3.ZERO
var eyes := Vector2.ZERO
var head := Vector3.ZERO
var torso := Vector3.ZERO
var hand := 0.0
var lower_body := 0.0
var gather := 0.0
var _start := Transform3D.IDENTITY
var _entry_pole := ELBOW
var _target_id := 0
var _arm_length := 0.0
# The hardware is optional. Never retain a pickup or door that may be
# consumed by its own signal, nor affect a collider or puzzle state.
var _cap: MeshInstance3D
var _cap_home := Vector3.ZERO
var _cap_stroke := Vector3.ZERO
var _cap_local := Vector3.ZERO


func clear() -> void:
	_release_cap()
	_cap = null
	mode = Mode.NONE
	_target_id = 0
	eyes = Vector2.ZERO
	head = Vector3.ZERO
	torso = Vector3.ZERO
	hand = 0.0
	lower_body = 0.0
	gather = 0.0


func same_target(node: Interactable) -> bool:
	return _target_id == node.get_instance_id()


func begin(node: Interactable, rig: Skeleton3D) -> void:
	clear()
	if not is_instance_valid(rig) or not node.is_inside_tree():
		return
	world = node.global_position
	match node.kind:
		"dream_phase", "dream_dispatch":
			mode = Mode.TAP
			# Center button on the first row of the imported relay switches.
			world = node.data.get("touch_world", world)
			_cap = node.get_parent().find_child("Button 3", true, false) as MeshInstance3D
			if _cap:
				# Actual cap stands 3.88 mm proud of the bezel. Only the visible
				# mesh moves; retain its imported (potentially scaled) local axes.
				_cap_home = _cap.position
				_cap_stroke = -node.global_basis.z.normalized() * .003
				_cap_local = _cap.get_parent_node_3d().global_basis.inverse() * _cap_stroke
		"office_terminal", "save_terminal", "power_breaker", "boss_breaker":
			mode = Mode.READ
			if node.has_meta("fixture_model"):
				var model := node.get_meta("fixture_model") as Node3D
				if is_instance_valid(model):
					var lever := model.get_node_or_null("IsolatorLever") as Node3D
					if lever:
						mode = Mode.PUSH
						world = lever.to_global(Vector3(0, 0, .0415))
					elif model.has_node("NumericalPad"):
						mode = Mode.TAP
						world = model.to_global(Vector3(-.003, .881, .178))
		"locked_door":
			mode = Mode.PUSH
			var barrier := node.data.get("barrier") as Node3D
			if is_instance_valid(barrier):
				var from := barrier.to_local(rig.global_position)
				world = barrier.to_global(Vector3(clampf(from.x, -.70, .70), -.15, .09 * signf(from.z)))
		"stair_fire_door":
			mode = Mode.PUSH
			var from := node.to_local(rig.global_position)
			# The moving leaf retreats immediately. Use its fixed reader if
			# standing at the jamb, never chase the leaf across the body.
			var reader := node.get_parent().get_node_or_null("CardReaderBase") as Node3D
			if reader and from.z < 0.0 and from.x < -.32:
				mode = Mode.TAP
				world = reader.to_global(Vector3(0, 0, -.04))
			else:
				world = node.to_global(Vector3(clampf(from.x, -.44, .44), -.07, .158 * signf(from.z)))
		"pickup":
			mode = Mode.TAKE
		"floor_plaque":
			mode = Mode.READ
		_:
			return # Keep the authored reception hand-off and other special actions.
	var wrist := rig.find_bone("J_Bip_L_Hand")
	var upper := rig.find_bone("J_Bip_L_UpperArm")
	var lower := rig.find_bone("J_Bip_L_LowerArm")
	if mini(wrist, mini(upper, lower)) < 0 or not world.is_finite():
		clear()
		return
	_target_id = node.get_instance_id()
	_start = rig.get_bone_global_pose(wrist)
	_arm_length = rig.get_bone_rest(lower).origin.length() + rig.get_bone_rest(wrist).origin.length() - .002
	var arm := rig.get_bone_global_pose(upper).origin
	var elbow := rig.get_bone_global_pose(lower).origin - arm
	var radial := (_start.origin - arm).normalized()
	_entry_pole = (elbow - radial * radial.dot(elbow)).normalized()
	if _entry_pole.length_squared() < .5:
		_entry_pole = ELBOW


func sample(rig: Skeleton3D, p: float, available: bool) -> void:
	local = rig.to_local(world)
	var forward := smoothstep(.04, .20, local.z)
	var range_xz := maxf(.08, Vector2(local.x, local.z).length())
	var yaw := clampf(atan2(local.x, local.z), -.86, .86)
	var pitch := clampf(atan2(1.37 - local.y, range_xz), -.40, .95)
	# Eyes lead, then the chest and arm. Relax the fingers before looking up.
	var focus := forward * smoothstep(0.0, .16, p) * (1.0 - smoothstep(.67, .99, p))
	var lean := forward * smoothstep(.01, .39, p) * (1.0 - smoothstep(.52, .91, p))
	eyes = Vector2(yaw * .17, pitch * .16) * focus
	head = Vector3(pitch * .43, yaw * .53, -yaw * .055) * focus
	torso = Vector3(pitch * (.28 if mode == Mode.TAKE else .23), yaw * .23, 0) * lean
	hand = 0.0
	lower_body = 0.0
	gather = 0.0
	_release_cap()
	if not available or mode == Mode.READ:
		return
	# Distant controls get a glance only. No scaling, approach warp or
	# root step to bridge an unreachable gap.
	var confidence := 1.0 - smoothstep(.52, .82, range_xz)
	var forward_cone := smoothstep(.20, .72, local.z / range_xz)
	# Keep the contact plateau long enough to register even at 24 fps.
	hand = forward * forward_cone * confidence * smoothstep(.005, .42, p) * (1.0 - smoothstep(.57, .98, p))
	if mode == Mode.TAKE:
		# Brief weight shift, not a full floor squat in a 300 ms input.
		lower_body = lean * forward_cone * confidence * (1.0 - smoothstep(.3, .87, local.y))
		gather = forward * forward_cone * confidence * smoothstep(.36, .64, p) * (1.0 - smoothstep(.74, .98, p))


func _release_cap() -> void:
	if is_instance_valid(_cap) and _cap.position != _cap_home:
		_cap.position = _cap_home


func pole() -> Vector3:
	return _entry_pole.lerp(ELBOW, smoothstep(0.0, .78, hand))


func goal(rig: Skeleton3D, bones: Dictionary) -> Transform3D:
	var shoulder := rig.get_bone_global_pose(bones["L_UpperArm"]).origin
	var wrist := rig.get_bone_global_pose(bones["L_Hand"])
	var tip := rig.get_bone_global_pose(bones["L_Index3"]) * PAD
	var pad := wrist.affine_inverse() * tip
	# +X down the fingers, -Y towards the palm. Account for the actual bent
	# joints, i.e. constrain the distal pad, never the wrist, to the button.
	var along := (local - shoulder + Vector3(-.035, .115, .09)).normalized()
	var thumb := along.cross(Vector3.UP).normalized()
	var basis := Basis(along, thumb.cross(along), thumb).orthonormalized()
	# Limit the goal before blending: clamping only at the end of the IK
	# solve makes low pickups accelerate abruptly, then stay fully extended.
	var reach := local - basis * pad - shoulder
	if is_instance_valid(_cap):
		var stroke := smoothstep(.98, 1.0, hand) * (1.0 - smoothstep(_arm_length, _arm_length + .007, reach.length()))
		_cap.position = _cap_home + _cap_local * stroke
		reach += rig.global_basis.inverse() * _cap_stroke * stroke
	var point := shoulder + reach.limit_length(_arm_length)
	var arc := Vector3(.036, .009, .026) * (4.0 * hand * (1.0 - hand))
	var rot := _start.basis.orthonormalized().slerp(basis, hand)
	return Transform3D(rot, _start.origin.lerp(point, hand) + arc)
