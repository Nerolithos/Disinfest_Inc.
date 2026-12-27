extends SceneTree
## Real game, generated consoles, real E. Optional -- --proof=/tmp/... on Metal.
var game: Node
var player: CharacterBody3D
var rig: Skeleton3D
var motion: Node
var cam: Camera3D
var proof := ""
var checks := 0
var failures := 0
var state: Node
var console: Node3D
var pad: Array = []

func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("REACH FAIL: ", message)


func ticks(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	# Re-open the actual viewport input route only around this event. Native
	# test windows must not swallow a real key or sporadically enter pause.
	root.set_disable_input(false)
	root.push_input(ev, true)
	root.set_disable_input(true)


func bone(label: String) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone("J_Bip_" + label))


func measure_pad() -> void:
	# Independently pick the distal vertex of the imported mesh and keep
	# every skin influence. A renamed or reweighted model should fail loudly.
	var mesh := rig.get_node("Body") as MeshInstance3D
	var idx := rig.find_bone("J_Bip_L_Index3")
	var best := -INF
	for surface in mesh.mesh.get_surface_count():
		var arr := mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bindings: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			for j in 4:
				var id := bindings[i*4+j]
				if weights[i*4+j] < .7:
					continue
				var b := mesh.skin.get_bind_bone(id)
				if b < 0:
					b = rig.find_bone(mesh.skin.get_bind_name(id))
				if b != idx:
					continue
				var offset := mesh.skin.get_bind_pose(id) * vertices[i]
				if offset.x <= best:
					continue
				best = offset.x
				pad.clear()
				for k in 4:
					var w := weights[i*4+k]
					if w < .0001:
						continue
					var joint := bindings[i*4+k]
					var linked := mesh.skin.get_bind_bone(joint)
					if linked < 0:
						linked = rig.find_bone(mesh.skin.get_bind_name(joint))
					pad.append([linked, mesh.skin.get_bind_pose(joint) * vertices[i], w])
	check(not pad.is_empty(), "skin binding for the actual nail found")


func finger() -> Vector3:
	var point := Vector3.ZERO
	for joint in pad:
		point += (rig.get_bone_global_pose(joint[0]) * joint[1]) * joint[2]
	return rig.to_global(point)


func capture(title: String) -> void:
	if proof.is_empty():
		return
	# Occluded macOS windows can skip frame_post_draw while physics continues.
	# Render exactly this pose; never wait through a contact or modal opening.
	RenderingServer.force_draw(false, 0.0)
	check(root.get_texture().get_image().save_png(proof.path_join(title + ".png")) == OK, "capture " + title)


func pose_at(p: Vector3, yaw: float) -> void:
	player.global_position = Vector3(p.x, .02, p.z)
	player.velocity = Vector3.ZERO
	player.get("_visual_root").rotation.y = yaw
	player.set("_last_yaw", yaw)
	game.get_node("CameraRig").yaw = yaw
	await ticks(29)


func exercise(side: float, back: float, label: String, facing := true, expect_touch := true) -> void:
	var at := console.global_position + console.global_basis.z * back + console.global_basis.x * side
	# Independently measure the front surface, not motion's chosen target.
	var keycap := console.get_parent().find_child("Button 3", true, false) as MeshInstance3D
	if keycap == null:
		check(false, "central physical keycap present")
		return
	var aabb := (console.global_transform.affine_inverse() * keycap.global_transform) * keycap.get_aabb()
	var target := console.to_global(aabb.get_center() + Vector3.BACK * aabb.size.z * .5)
	var rest_key := keycap.global_position
	var stroke := 0.0
	var yaw := console.global_rotation.y + (0.0 if facing else PI)
	await pose_at(at, yaw)
	if label == "rear_view":
		game.get_node("CameraRig").yaw = yaw - .89
		await ticks(14)
	check(player.get("_nearest_interactable") == console, "actual available terminal chosen / " + label)
	var start := player.global_position
	var origin := finger()
	if cam and cam.current:
		var center := (start + target) * .5 + Vector3.UP * .52
		cam.global_position = center - console.global_basis.x * 1.25 + console.global_basis.z * .20 + Vector3.UP * .16
		cam.look_at(center + Vector3.UP * .085)
		await ticks(2) # Commit the new camera transform before the first readback.
	if cam:
		capture(label + "-01-rest")
	var min_error := 10.0
	var swing := 0.0
	var max_step := 0.0
	var max_elbow := 0.0
	var max_accel := 0.0
	var delta := Vector3.ZERO
	var elbow := bone("L_LowerArm").origin
	var previous := origin
	var max_pitch := -10.0
	var max_height := 0.0
	var low_height := INF
	var signed_turn := 0.0
	var rest := bone("C_Head")
	key(KEY_E, true)
	key(KEY_E, false)
	check(motion.get("_state") == "Interact", "normal E routed to Interact / " + label)
	for i in 15:
		await ticks(1)
		var point := finger()
		max_step = maxf(max_step, previous.distance_to(point))
		max_accel = maxf(max_accel, (point - previous - delta).length())
		delta = point - previous
		max_elbow = maxf(max_elbow, elbow.distance_to(bone("L_LowerArm").origin))
		elbow = bone("L_LowerArm").origin
		swing = maxf(swing, point.distance_to(origin))
		var displacement := keycap.global_position - rest_key
		stroke = maxf(stroke, -displacement.dot(console.global_basis.z))
		min_error = minf(min_error, (target + displacement).distance_to(point))
		max_pitch = maxf(max_pitch, (rest.basis.inverse() * bone("C_Head").basis).get_euler().x)
		var turn := (rest.basis.inverse() * bone("C_Head").basis).get_euler().y
		if absf(turn) > absf(signed_turn): signed_turn = turn
		var feet := minf(bone("L_Foot").origin.y,bone("R_Foot").origin.y)
		max_height = maxf(max_height,feet)
		low_height = minf(low_height,feet)
		if label == "center" and i in [2, 4, 11, 13]:
			capture("phase-%02d" % i)
		if i == 8:
			capture(label + "-02-touch")
			if label == "repeat":
				key(KEY_E, true)
				key(KEY_E, false)
		if OS.get_cmdline_user_args().has("--trace"):
			print("  ",i,": tip=",rig.to_local(point)," err=",target.distance_to(point)," step=",previous.distance_to(point))
		previous = point
	print("CHECK ",label, " error_mm=%.3f key_mm=%.2f swing=%.3f adjacent=%.3f elbow=%.3f accel=%.3f head=[%.3f,%.3f] ankles_mm=%.1f" % [min_error*1000.0,stroke*1000.0,swing,max_step,max_elbow,max_accel,max_pitch,signed_turn,(max_height-low_height)*1000.0])
	if expect_touch:
		check(stroke >= .0025 and stroke <= .0032, "key depresses within its bezel / " + label)
		check(min_error < .012, "index reaches actual control within 12mm / " + label)
		check(max_pitch > .08, "head tilts down toward control / " + label)
		check(max_step < .135, "no teleport between contact frames / " + label)
		check(max_accel < .071 and max_elbow < .087, "continuous wrist and elbow arc / " + label)
		if absf(side) > .07:
			check(signed_turn * signf(side) > .025, "head turns towards offset control / " + label)
	if not expect_touch:
		check(stroke < .00001, "no phantom key travel / " + label)
		check(swing < .11, "rear/distant targets and occupied hand only get attention / " + label)
	check(keycap.global_position.distance_to(rest_key) < .00001, "key returned before UI / " + label)
	check(not paused, "press is visible before modal / " + label)
	check(max_height - low_height < .018, "shoe support remains stable / " + label)
	await ticks(3)
	check(paused and get_first_node_in_group("night_shift_console") != null, "real console opens after gesture / " + label)
	if paused:
		var close_key := KEY_E if label == "repeat" else KEY_ESCAPE
		key(close_key, true)
		key(close_key, false)
	await ticks(26)
	check(not paused and motion.get("_state") == "Idle" and float(player.get("action_lock_timer")) <= 0.0, "input recovered / " + label)
	check(player.global_position.distance_to(start)<.018, "no root snap or forced step / " + label)
	check(origin.distance_to(finger()) < .095, "relaxed hand returns / " + label)
	capture(label + "-03-return")


func check_doors() -> void:
	# A denied gate stays in place. The exit leaf slides away immediately,
	# so stand on the reader side and check the stationary jamb instead.
	var count := 0
	for item in get_nodes_in_group("interactables"):
		if item.kind not in ["locked_door", "stair_fire_door"]:
			continue
		count += 1
		var label: String = item.kind
		var fixture: Node3D
		var target: Vector3
		if label == "locked_door":
			fixture = item.data.barrier
			await pose_at(fixture.to_global(Vector3(0, -1.35, .50)), fixture.global_rotation.y)
			target = fixture.to_global(Vector3(fixture.to_local(player.global_position).x, -.15, .09))
		else:
			fixture = item.get_parent().get_node("CardReaderBase")
			await pose_at(fixture.to_global(Vector3(.13, -1.32, -.50)), fixture.global_rotation.y + PI)
			target = fixture.to_global(Vector3(0,0,-.04))
		var start := player.global_position
		check(player.get("_nearest_interactable") == item, "selected door / " + label)
		var min_error := INF
		key(KEY_E, true)
		key(KEY_E, false)
		for i in 16:
			await ticks(1)
			if i == 8:
				capture(label + "-touch")
			min_error = minf(min_error, finger().distance_to(target))
		print("DOOR ", label," contact_mm=%.2f" % (min_error*1000.0))
		check(min_error < .018, "targeted door contact / " + label)
		await ticks(23)
		check(player.global_position.distance_to(start) < .018 and not paused, "door input remains independent / " + label)


	check(count >= 2, "both real door types available")


func check_pickup() -> void:
	var card: Interactable
	for node in get_nodes_in_group("interactables"):
		if node.kind == "pickup" and str(node.data.item_id).ends_with("_keycard"):
			card = node
			break
	if not card:
		check(false, "keycard present")
		return
	await pose_at(card.global_position + Vector3(.1, 0, .44), 0.0)
	check(player.get("_nearest_interactable") == card, "keycard selected")
	if cam:
		for layer in game.get_children():
			if layer is CanvasLayer:
				layer.hide()
		cam.make_current()
		var mid := player.global_position + Vector3(0,.76,-.24)
		cam.global_position = mid + Vector3(-2.25, .12, .26)
		cam.look_at(mid)
		await ticks(2)
		capture("card-before")
	var base := player.global_position
	var palm := finger()
	var hips := bone("C_Hips").origin
	var low := 0.0
	var shift := 0.0
	var slip := 0.0
	var feet := bone("L_Foot").origin
	key(KEY_E, true)
	key(KEY_E, false)
	for i in 23:
		await ticks(1)
		low = maxf(low, palm.y - finger().y)
		shift = maxf(shift, hips.y - bone("C_Hips").origin.y)
		slip = maxf(slip, feet.distance_to(bone("L_Foot").origin))
		if i == 8:
			capture("card-low")
	print("CARD hand descent=%.3f hip load=%.3f ankle=%.3f" % [low,shift,slip])
	check(card._used and state.has_key(card.data.item_id) and not is_instance_valid(card.data.visual_holder), "real pickup applied once and removed")
	check(low > .045 and shift > .035 and shift < .11, "restrained dip and gather toward the floor")
	check(slip < .025 and player.global_position.distance_to(base) < .018, "no forced step at pickup")
	check(not paused and float(player.get("action_lock_timer")) == 0.0, "pickup control returns on normal schedule")


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof=/tmp/") and DisplayServer.get_name() != "headless":
			proof = arg.trim_prefix("--proof=")
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	game = current_scene
	game.call("_on_start_new_game",77602,3)
	# Pin the archive fixture even when the active rotation adds new themes.
	if game.get("_current_blueprint").theme_id != "ARCHIVE":
		game.call("_load_floor", 3, "ARCHIVE")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	root.set_disable_input(true)
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "dodge", "crouch"]:
		InputMap.action_erase_events(action)
	AudioServer.set_bus_mute(0, true)
	player = game.get_node("Player")
	state = root.get_node("GameState")
	motion = player.get_node("AvatarMotion")
	rig = player.get("_skeleton")
	measure_pad()
	var camera := game.get_node("CameraRig")
	camera.call("set_mode",1,true)
	if not proof.is_empty():
		DirAccess.make_dir_recursive_absolute(proof)
		for child in game.get_children():
			if child is CanvasLayer:
				child.hide()
		cam = Camera3D.new()
		game.add_child(cam)
		cam.fov = 44.0
		cam.make_current()
	await ticks(18)
	var stage: Node = game.get("_current_scene")
	var dispatch := stage.get_node_or_null("DreamEcology_ARCHIVE/LogisticsDispatch")
	if not dispatch or dispatch.stations.is_empty():
		printerr("REACH FAIL: expected seed 77602 dispatch controls")
		quit(1)
		return
	console = dispatch.stations[0]
	await exercise(.10, .465, "center")
	await exercise(-.095, .425, "cross")
	await exercise(.17, .43, "side")
	await exercise(.10, .46, "behind", false, false)
	await exercise(0, 1.34, "far", true, false)
	state.set("flashlight_on",true)
	await exercise(0, .46, "occupied", true, false)
	state.set("flashlight_on",false)
	await exercise(.085, .45, "repeat")
	if cam:
		camera.get_camera().make_current()
		for child in game.get_children():
			if child is CanvasLayer and child.name == "GameUI":
				child.show()
	camera.pitch = -.455
	camera.call("set_mode",0,true)
	await exercise(.10, .445, "first")
	camera.call("set_mode",2,true)
	await exercise(.10, .455, "overhead")
	camera.pitch = -.22
	camera.call("set_mode",1,true)
	await exercise(.10, .465, "rear_view")
	await check_doors()
	await check_pickup()
	await ticks(10)
	game.queue_free()
	await process_frame
	var mixer := root.get_node("AudioManager")
	for voice in mixer.find_children("*","AudioStreamPlayer",true,false) + mixer.find_children("*","AudioStreamPlayer3D",true,false):
		voice.stop()
		voice.stream = null
	mixer.queue_free()
	await process_frame
	# The dummy audio driver also runs in some Metal captures.
	for tick in 16:
		OS.delay_msec(12)
		await process_frame
	print("INTERACTION REACH %d/%d" % [checks-failures,checks])
	quit(1 if failures else 0)
