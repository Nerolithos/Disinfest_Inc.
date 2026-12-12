extends SceneTree
## Seeded Main, actual movement events. Optional native proof directory: -- --proof=/tmp/...
var sole_points: Array = []
var sole_errors: Array[float] = []
var player: CharacterBody3D
var rig: Skeleton3D
var avatar: Node
var shot: Camera3D
var proof := ""
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)


func _bone(key: String) -> Transform3D:
	return rig.get_bone_global_pose(rig.find_bone("J_Bip_" + key))


func _cache_soles() -> void:
	var body := rig.get_node("Body") as MeshInstance3D
	for surface in body.mesh.get_surface_count():
		var mesh := body.mesh.surface_get_arrays(surface)
		var pos: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
		var ids: PackedInt32Array = mesh[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = mesh[Mesh.ARRAY_WEIGHTS]
		for i in pos.size():
			if pos[i].y > 0.065:
				continue
			var influences := []
			for j in 4:
				var w := weights[4 * i + j]
				if w < .0005:
					continue
				var k := ids[4 * i + j]
				var bone := body.skin.get_bind_bone(k)
				if bone < 0:
					bone = rig.find_bone(body.skin.get_bind_name(k))
				influences.append([bone,body.skin.get_bind_pose(k) * pos[i],w])
			sole_points.append(influences)


func _probe_support() -> void:
	var bottom := INF
	for point in sole_points:
		var y := 0.0
		for joint in point:
			y += (rig.get_bone_global_pose(joint[0]) * joint[1]).y * joint[2]
		bottom = minf(bottom, y)
	sole_errors.append(bottom + rig.global_position.y - player.global_position.y)


func _shot(label: String) -> void:
	if proof.is_empty():
		return
	var focus := player.global_position + Vector3.UP * 0.83
	shot.global_position = focus + Vector3(1.38, 0.24, -2.98)
	shot.look_at(focus)
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(proof.path_join(label + ".png")) == OK, "captured " + label)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof=/tmp/") and DisplayServer.get_name() != "headless":
			proof = arg.trim_prefix("--proof=")
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	current_scene.call("_on_start_new_game", 2701, 0)
	player = current_scene.get_node("Player")
	avatar = player.get_node("AvatarMotion")
	rig = player.get("_skeleton")
	var camera := current_scene.get_node("CameraRig")
	camera.call("set_mode", 1, true)
	if not proof.is_empty():
		for child in current_scene.get_children():
			if child is CanvasLayer:
				child.hide()
		shot = Camera3D.new()
		current_scene.add_child(shot)
		shot.fov = 34.0
		shot.make_current()
	await _frames(18)
	_cache_soles()
	var origin := player.global_position
	_key(KEY_W, true)
	for i in 32:
		await _frames(1)
		_probe_support()
	await _shot("01-walk")
	_key(KEY_D, true)
	_key(KEY_W, false)
	var lead := 0.0
	var bank := 0.0
	var gaze := 0.0
	for n in 24:
		await _frames(1)
		_probe_support()
		var neck := _bone("C_Head").basis.get_euler()
		var spine := _bone("C_Spine").basis.get_euler()
		lead = minf(lead, neck.y)
		bank = maxf(bank, spine.z)
		gaze = minf(gaze, avatar.get("_face").gaze_angles().x)
		if n == 8:
			await _shot("02-bank")
		if n == 14:
			await _shot("03-bank")
	_key(KEY_D, false)
	var max_gap := 0.0
	var stride := 0.0
	for i in 46:
		await _frames(1)
		_probe_support()
		var left := _bone("L_Foot").origin
		var right := _bone("R_Foot").origin
		var speed := player.get_real_velocity().length()
		if speed < 1.0:
			max_gap = maxf(max_gap, absf(left.z - right.z))
		stride = absf(left.z - right.z)
		if i == 9:
			await _shot("04-brake")
		if i == 37:
			await _shot("05-rest")
	sole_errors.sort()
	print("FLAT SOLE min/median/max = ", sole_errors[0], " ", sole_errors[sole_errors.size()/2], " ", sole_errors[-1])
	_check(sole_errors[-1] < .024 and sole_errors[0] > -.024, "at least one actual deformed shoe supports every sampled walking frame")
	print("MOTION PROBE right turn: head yaw=%.3f bank=%.3f gaze=%.3f slow stride=%.3f end=%.4f displacement=%.3f" % [lead,bank,gaze,max_gap,stride,player.global_position.distance_to(origin)])
	_check(lead < -0.075 and gaze < -0.011, "head and eyes lead a right turn")
	_check(bank > 0.043 and bank < 0.24, "upper body banks towards the right")
	_check(max_gap < 0.39 and stride < 0.008, "stance shortens on deceleration and settles")
	_check(player.global_position.distance_to(origin)>2.0, "controller still drives travel")
	_check(avatar.get("_state") == "Idle", "release settles without locking input")
	_check(absf(avatar.get("_face").gaze_angles().x) < 0.01, "attention naturally recentres")
	_key(KEY_A, true)
	_key(KEY_W, true)
	await _frames(10)
	var opposite := _bone("C_Head").basis.get_euler()
	_check(opposite.y > 0.065, "opposite turn is mirrored")
	_key(KEY_A, false)
	_key(KEY_W, false)
	camera.call("set_mode", 0, true)
	await _frames(12)
	_check(absf(avatar.get("_face").gaze_angles().x) < .012, "first-person mode releases the gaze")
	current_scene.queue_free()
	await process_frame
	print("AVATAR INERTIA %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
