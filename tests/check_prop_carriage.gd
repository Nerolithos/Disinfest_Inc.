extends SceneTree
## Samples the actual VRoid skin and source mesh extents during Main's motion.
## This is a visual regression; it never asserts on live combat/aim behavior.
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
const REAR := ["SoftEndPad", "RearStock", "StockBridge", "RibbedCheekPad", "Upper", "Chassis"]
var _pose_bones := PackedInt32Array()
var _skin_inverse: Array[Transform3D] = []
var _vertices := PackedVector3Array()
var _joints := PackedInt32Array()
var _weights := PackedFloat32Array()
var _faces := PackedInt32Array()
var _torso_vertices := PackedInt32Array()
var _rear_boxes: Array[AABB] = []
var _tested := 0
var _intersections := 0
var _worst_l := 0.0
var _worst_r := 0.0
var _tested_left := 1.0
var _tested_right := 1.0
var _first_hit := ""
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, label: String) -> void:
	if not value:
		_failures += 1
		printerr("FAIL PROP CARRIAGE: ", label)

func _bind(body: MeshInstance3D, sk: Skeleton3D, prop: Node3D) -> void:
	var skin := body.skin
	var marked := PackedByteArray()
	for k in skin.get_bind_count():
		var bind_name := String(skin.get_bind_name(k))
		var bone := sk.find_bone(bind_name)
		_pose_bones.append(bone)
		_skin_inverse.append(skin.get_bind_pose(k))
		marked.append(int(bind_name in ["J_Bip_C_UpperChest","J_Bip_C_Chest","J_Bip_C_Spine","J_Bip_C_Hips","J_Bip_C_Neck"]))
	var surface := body.mesh.surface_get_arrays(0)
	_vertices = surface[Mesh.ARRAY_VERTEX]
	_joints = surface[Mesh.ARRAY_BONES]
	_weights = surface[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var torso := PackedByteArray()
	torso.resize(_vertices.size())
	for i in _vertices.size():
		var strength := 0.0
		for k in 4:
			strength += _weights[4*i+k] * marked[_joints[4*i+k]]
		if strength > 0.60:
			torso[i] = 1
			_torso_vertices.append(i)
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		if torso[a] > 0 and torso[b] > 0 and torso[c] > 0:
			_faces.append(a)
			_faces.append(b)
			_faces.append(c)
	for name_part in REAR:
		var part := prop.find_child(name_part, true, false) as MeshInstance3D
		if part:
			_rear_boxes.append((prop.global_transform.affine_inverse() * part.global_transform * part.get_aabb()).grow(0.005))

func _transform_skin(sk: Skeleton3D, prop_from_skin: Transform3D) -> PackedVector3Array:
	var transforms: Array[Transform3D] = []
	for k in _pose_bones.size():
		transforms.append(prop_from_skin * sk.get_bone_global_pose(_pose_bones[k]) * _skin_inverse[k])
	var positions := PackedVector3Array()
	positions.resize(_vertices.size())
	for i in _torso_vertices:
		var point := Vector3.ZERO
		for k in 4:
			var weight := _weights[i*4+k]
			if weight >= 0.0001:
				point += (transforms[_joints[i*4+k]] * _vertices[i]) * weight
		positions[i] = point
	return positions

func _segment_in_box(a: Vector3, b: Vector3, box: AABB) -> bool:
	var ray := b - a
	var low := 0.0
	var high := 1.0
	for axis in 3:
		if absf(ray[axis]) < 0.000001:
			if a[axis] < box.position[axis] or a[axis] > box.end[axis]:
				return false
			continue
		var t0 := (box.position[axis] - a[axis]) / ray[axis]
		var t1 := (box.end[axis] - a[axis]) / ray[axis]
		low = maxf(low, minf(t0, t1))
		high = minf(high, maxf(t0, t1))
		if low > high:
			return false
	return true

func _overlap(sk: Skeleton3D, inv: Transform3D) -> int:
	var points := _transform_skin(sk, inv)
	var total := 0
	for k in _rear_boxes.size():
		var box := _rear_boxes[k]
		var hits := 0
		var edges := PackedVector3Array()
		for axis in 3:
			for other0 in 2:
				for other1 in 2:
					var start := box.position
					start[(axis+1)%3] += box.size[(axis+1)%3] * other0
					start[(axis+2)%3] += box.size[(axis+2)%3] * other1
					var end := start
					end[axis] += box.size[axis]
					edges.append(start)
					edges.append(end)
		for i in range(0, _faces.size(), 3):
			var a := points[_faces[i]]
			var b := points[_faces[i+1]]
			var c := points[_faces[i+2]]
			var triangle_box := AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.00001)
			if not box.intersects(triangle_box):
				continue
			if _segment_in_box(a,b,box) or _segment_in_box(b,c,box) or _segment_in_box(c,a,box):
				hits += 1
			else:
				for e in range(0, edges.size(), 2):
					if Geometry3D.segment_intersects_triangle(edges[e], edges[e+1], a,b,c) != null:
						hits += 1
						break
		if hits > 0:
			total += hits
			if _first_hit.is_empty():
				_first_hit = REAR[k] if k < REAR.size() else str(k)
	return total

func _measure(sk: Skeleton3D, label: String) -> void:
	var right := sk.get_bone_global_pose(sk.find_bone("J_Bip_R_Hand"))
	var left := sk.get_bone_global_pose(sk.find_bone("J_Bip_L_Hand"))
	var prop := right * Grip.mount("scoped_rifle")
	var clearance := _overlap(sk, prop.affine_inverse())
	_tested += 1
	if clearance > 0 and _intersections < 8:
		printerr("intersect ", label, " ", _first_hit, " ", clearance)
	_intersections += int(clearance > 0)
	var dominant_contact := prop * Vector3(0, -0.024, 0)
	var support_contact := (prop * Grip.rifle_support_palm()).origin
	_worst_r = maxf(_worst_r, (right * Vector3(-0.057,-0.016,-0.004)).distance_to(dominant_contact))
	_worst_l = maxf(_worst_l, (left * Grip.LEFT_PALM_CENTER).distance_to(support_contact))
	var re := sk.get_bone_global_pose(sk.find_bone("J_Bip_R_LowerArm")).origin
	var le := sk.get_bone_global_pose(sk.find_bone("J_Bip_L_LowerArm")).origin
	_tested_right = minf(_tested_right, (-right.basis.x.normalized()).dot((right.origin-re).normalized()))
	_tested_left = minf(_tested_left, left.basis.x.normalized().dot((left.origin-le).normalized()))

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	var p := main.get_node("Player") as CharacterBody3D
	p.set_physics_process(false)
	var motion := p.get_node("AvatarMotion")
	motion.set_process(false)
	var sk := p.get("_skeleton") as Skeleton3D
	var prop := p.get("_rifle_node") as Node3D
	var body := p.find_child("Body", true, false) as MeshInstance3D
	var cam := main.get_node("CameraRig") as CameraRig
	_bind(body, sk, prop)
	_check(_faces.size() > 900 and _rear_boxes.size() == REAR.size(), "actual shirt skin and rear geometry captured")
	var chest := sk.get_bone_global_pose(sk.find_bone("J_Bip_C_UpperChest"))
	var planted_intersection := chest * Transform3D(Basis.IDENTITY, Vector3(0,-0.01,0.21))
	_check(_overlap(sk, planted_intersection.affine_inverse()) > 0, "known chest intersection cannot false-pass")
	for mode in [CameraRig.Mode.THIRD_PERSON, CameraRig.Mode.FIRST_PERSON, CameraRig.Mode.ISOMETRIC]:
		cam.set_mode(mode, true)
		motion.call("set_equipment", "scoped_rifle", false)
		for move in ["Idle","Walk","Run","Crouch_Idle","Attack_Ranged","Dash_Slide"]:
			for tilt in [-1.22, -0.66, 0.0, 0.62, 1.22] if mode == CameraRig.Mode.FIRST_PERSON else [0.0]:
				motion.call("set_animation", move, 1.0)
				motion.call("set_world_aim", Vector3(0.05,sin(tilt),-cos(tilt)).normalized(), cam.get_camera().global_position)
				if move == "Attack_Ranged":
					motion.call("trigger_weapon_kick", true)
				for i in 34:
					if move == "Dash_Slide":
						motion.call("set_dash_phase", i / 33.0)
					motion.call("_apply", 1.0/60.0, false)
					if i % 6 == 3:
						_measure(sk, "%s/%s/%s" % [mode, move, tilt])
	# The actual scope entry switches to FP presentation without persisting it.
	cam.set_mode(CameraRig.Mode.THIRD_PERSON,true)
	cam.set_rifle_scope(true)
	_check(cam.is_rifle_scoped() and cam.current_mode == CameraRig.Mode.THIRD_PERSON, "temporary scope does not replace base view")
	motion.call("set_animation", "Idle", 1.0)
	motion.call("set_world_aim", cam.get_aim_forward(), cam.get_camera().global_position)
	for i in 22:
		motion.call("_apply", 1.0/60.0, false)
		if i % 4 == 0:
			_measure(sk, "scoped")
	cam.set_rifle_scope(false)
	_check(_intersections == 0, "no intersections against the triangulated animated torso")
	_check(_worst_r < 0.004 and _worst_l < 0.008, "accurate dominant grip and support palm")
	_check(_tested_right > 0.60 and _tested_left > 0.60, "wrists not folded back toward either forearm")
	print("PROP CARRIAGE %d poses | %d torso intersections | hand gap %.2f/%.2f mm | wrist dot %.3f/%.3f | %d failures" %
		[_tested, _intersections, _worst_r * 1000.0, _worst_l * 1000.0, _tested_right, _tested_left, _failures])
	var manager := root.get_node("AudioManager")
	for voice in manager.get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	main.queue_free()
	await process_frame
	for i in 8:
		OS.delay_msec(12)
		await process_frame
	quit(1 if _failures else 0)
