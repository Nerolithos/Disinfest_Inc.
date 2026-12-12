extends SceneTree
## Drives the unmodified main entry and real E input on a shipped lounge prop.
const Sip := preload("res://src/player/AvatarSipProp.gd")
const DIGITS := ["Index","Middle","Ring","Little","Thumb"]
const OUTPUT := "/tmp/disinfest_sip_v2"
var checks := 0
var failures := 0
var active_frames := 0
var stable_frames := 0
var hand_vertices: Array[Dictionary] = []
var _sk: Skeleton3D
var _player: CharacterBody3D
var _main: Node3D
var _cup: Node3D
var _shot: Camera3D
var _screens := OS.get_cmdline_user_args().has("--screens")


func _initialize() -> void:
	call_deferred("_run")


func check(yes: bool, what: String) -> void:
	checks += 1
	if not yes:
		failures += 1
		printerr("FAIL: ", what)


func tick(count: int = 1) -> void:
	for _ix in count:
		await physics_frame
		await process_frame


func key(down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.physical_keycode = KEY_E
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	_main = current_scene as Node3D
	_main.call("_on_start_new_game", 90615, 0)
	_player = _main.get_node("Player")
	_sk = _player.get("_skeleton") as Skeleton3D
	_cup = _player.get("_furniture_bottle")
	_collect_skinned(_player.get("_char_instance"))
	await tick(12)
	check(hand_vertices.size() >= 100, "actual weighted hand mesh vertices bound to all digits")
	check(_cup.name == "GlazedWaterCup", "uses the modeled small open tumbler")
	var seat := get_nodes_in_group("avatar_seats").front() as StaticBody3D
	var face := seat.global_basis.z
	var spec: Dictionary = seat.get_meta("avatar_seat")
	var size: Vector3 = spec.size
	var front_sign := Vector3(spec.get("profile",Vector3(1,0,0))).x if spec.get("profile") is Vector3 else 1.0
	face *= front_sign
	# Use the actual front approach for the default shipped lounge chair.
	var where := seat.global_position + face * (size.z * 0.5 + 0.51)
	where.y = seat.global_position.y - size.y * 0.5 + 0.09
	_player.global_position = where
	var camera: Node = _player.get("camera_rig")
	camera.set("yaw", atan2(face.x, face.z))
	camera.set("iso_yaw", atan2(face.x, face.z))
	await tick(19)
	key(true)
	await tick(2)
	key(false)
	var state: RefCounted = _player.get("_furniture")
	check(state.get("mode") == "seat", "E activates real shipped chair from standing entry")
	var motion: Node = _player.get("_standard_motion")
	var head := _sk.find_bone("J_Bip_C_Head")
	var h := _sk.find_bone("J_Bip_R_Hand")
	var f := _sk.find_bone("J_Bip_R_LowerArm")
	var previous := {}
	var all_contact: Dictionary = {}
	var penetration: Dictionary = {}
	var points: Dictionary = {}
	var worst_wall := 0.0
	var min_lip := INF
	var min_wrist := 1.0
	var max_step := 0.0
	var reached_open := false
	var reached_closed := false
	var opposition := 1.0
	var largest_wrap := 0.0
	for _i in 240:
		await tick()
		var pose: Dictionary = motion.get("_furniture_pose")
		if pose.get("action") != "Seat_Sip":
			continue
		var p := float(pose.phase)
		var row := _sk.get_bone_global_pose(head)
		var mouth := _sk.to_global(row.origin + row.basis.y.normalized() * .021 + row.basis.z.normalized() * .083)
		var prior_used := {}
		for digit in DIGITS:
			var idx := _sk.find_bone("J_Bip_R_"+digit+"2")
			var q := _sk.get_bone_pose_rotation(idx)
			if previous.has(digit):
				max_step = maxf(max_step, previous[digit].angle_to(q))
			prior_used[digit] = q
		previous = prior_used
		if p < .11 and not _cup.visible and Sip.grip_weight(p) < .35:
			reached_open = true
		if not _cup.visible:
			continue
		active_frames += 1
		reached_closed = reached_closed or Sip.grip_weight(p) >= .995
		min_lip = minf(min_lip, _cup.to_global(Sip.sip_lip()).distance_to(mouth))
		var hw := _sk.get_bone_global_pose(h)
		var forearm := (hw.origin-_sk.get_bone_global_pose(f).origin).normalized()
		min_wrist = minf(min_wrist,-hw.basis.x.normalized().dot(forearm))
		if p >= .34 and p <= .71:
			stable_frames += 1
			var observed := _sample_grip()
			worst_wall = maxf(worst_wall, float(observed.worst))
			opposition = minf(opposition, float(observed.opposition))
			largest_wrap = maxf(largest_wrap, float(observed.wrap))
			for digit in DIGITS:
				all_contact[digit] = minf(float(all_contact.get(digit,INF)), float(observed.gaps.get(digit,INF)))
				if float(observed.penetration.get(digit,0.0)) > float(penetration.get(digit,-1.0)):
					penetration[digit] = observed.penetration.get(digit,0.0)
					points[digit] = observed.points.get(digit,Vector3.ZERO)
		if _screens and active_frames == 42:
			_snap("cup_side", face, true)
		if _screens and active_frames == 56:
			_snap("cup_front", face, false)
		if _screens and active_frames == 84:
			_snap("cup_lower", face, false)
		if _screens and active_frames == 92:
			_snap("cup_thumb", face, false)
	check(reached_open and reached_closed and active_frames >= 45, "cup enters the animation only after fingers close and remains secured")
	check(stable_frames >= 23, "grip measured across the held and tilted part of the actual scene")
	check(min_lip < .035, "outer rim reaches mouth, not center of open cup")
	check(min_wrist > .24, "regard the wrist's actual forearm axis, not just object placement")
	check(max_step < .48, "finger opening, curling and release animate without one-frame jumps")
	check(opposition < -.45, "thumb contacts the opposite sector of the cup from the fingers")
	check(largest_wrap > 0.55, "the four finger tips wrap into another radial sector instead of lying on a flat palm")
	for digit in DIGITS:
		check(all_contact.get(digit,INF) < .016, digit + " skin contacts the grip circumference")
	check(worst_wall < .0030, "weighted finger mesh does not enter the outer cup wall")
	check(not _cup.visible and state.call("active") and motion.get("_state") == "Seat_Idle",
		"the cup is put away while the character remains seated")
	key(true)
	await tick(3)
	key(false)
	await tick(52)
	check(not state.call("active"), "keyboard E restores the standing stance")
	print("CUP_GRIP %d/%d; verts=%d frames=%d stable=%d outer_mm=%.2f rim_mm=%.2f wrist_dot=%.3f thumb_dot=%.3f wrap=%.3f phase_step=%.3f contacts=%s" %
		[checks-failures, checks, hand_vertices.size(), active_frames, stable_frames, worst_wall*1000.0, min_lip*1000.0,
			min_wrist, opposition, largest_wrap, max_step, all_contact])
	print("cup penetration ", penetration, " coordinates ", points)
	current_scene.queue_free()
	await tick(14)
	if DisplayServer.get_name() == "headless":
		OS.delay_msec(75)
	quit(0 if failures==0 else 1)


func _collect_skinned(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null and node.skin != null:
		var body := node as MeshInstance3D
		var skin := body.skin as Skin
		var binds: Dictionary = {}
		for i in skin.get_bind_count():
			var bone := skin.get_bind_bone(i)
			if bone < 0:
				bone = _sk.find_bone(skin.get_bind_name(i))
			if bone >= 0:
				binds[i] = [bone,skin.get_bind_pose(i),_sk.get_bone_name(bone)]
		for surf in body.mesh.get_surface_count():
			var arrays := body.mesh.surface_get_arrays(surf)
			if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
				continue
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := bones.size() / positions.size()
			for i in positions.size():
				var slots: Array = []
				var dominant := 0.0
				var digit := ""
				for s in stride:
					if weights[i*stride+s] < .0005:
						continue
					var slot: Array = binds.get(bones[i*stride+s],[])
					if slot.is_empty():
						continue
					slots.append([slot[0],Transform3D(slot[1])*positions[i],weights[i*stride+s]])
					if weights[i*stride+s] > dominant and str(slot[2]).begins_with("J_Bip_R_"):
						for d in DIGITS:
							if str(slot[2]).contains(d):
								digit = d
								dominant = weights[i*stride+s]
				if not digit.is_empty() and dominant >= .48 and not slots.is_empty():
					hand_vertices.append({"digit":digit,"slots":slots})
	for child in node.get_children():
		_collect_skinned(child)


func _sample_grip() -> Dictionary:
	var to_cup := _cup.global_transform.affine_inverse() * _sk.global_transform
	var distance: Dictionary = {}
	var touch: Dictionary = {}
	var penetration: Dictionary = {}
	var points: Dictionary = {}
	var worst := 0.0
	for item in hand_vertices:
		var out := Vector3.ZERO
		for slot in item.slots:
			out += (_sk.get_bone_global_pose(int(slot[0])) * Vector3(slot[1])) * float(slot[2])
		var p := to_cup * out
		if p.y < -.046 or p.y > .049:
			continue
		var radial := Vector2(p.x,p.z)
		var gap := radial.length()-Sip.radius_at(p.y)
		worst = maxf(worst,maxf(0.0,-gap))
		if -gap > float(penetration.get(item.digit,0.0)):
			penetration[item.digit] = -gap
			points[item.digit] = p
		if gap >= -.005 and absf(gap) < float(distance.get(item.digit,INF)):
			distance[item.digit] = absf(gap)
			touch[item.digit] = radial.normalized()
	var opp := 1.0
	if touch.has("Thumb") and touch.has("Middle"):
		opp = Vector2(touch.Thumb).dot(Vector2(touch.Middle))
	var max_wrap := 0.0
	for digit in DIGITS.slice(0,4):
		var first := _sk.find_bone("J_Bip_R_" + digit + "1")
		var last := _sk.find_bone("J_Bip_R_" + digit + "3")
		var a := to_cup * _sk.get_bone_global_pose(first).origin
		var b := to_cup * _sk.get_bone_global_pose(last).origin
		max_wrap = maxf(max_wrap,absf(Vector2(a.x,a.z).angle_to(Vector2(b.x,b.z))))
	return {"gaps":distance,"worst":worst,"opposition":opp,"wrap":max_wrap,"penetration":penetration,"points":points}


func _snap(name: String, face: Vector3, side: bool) -> void:
	if not is_instance_valid(_shot):
		_shot = Camera3D.new()
		_shot.fov = 37.0
		_main.add_child(_shot)
	_shot.current = true
	var right := face.cross(Vector3.UP).normalized()
	var target := _cup.global_position + Vector3.UP * .023
	if name.ends_with("thumb"):
		_shot.global_position = target - right*.30 + face*.57 + Vector3.UP*.23
		_shot.look_at(target,Vector3.UP)
	else:
		_shot.global_position = target + right * (.64 if side else .29) + face * (.21 if side else .65) + Vector3.UP*(.13 if side else .18)
		_shot.look_at(target - right * .028, Vector3.UP)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUTPUT + "/" + name + ".png")
