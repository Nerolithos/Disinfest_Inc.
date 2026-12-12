extends SceneTree
## Main entry + real keyboard bindings. The test victims isolate game collision/HP from floor AI.
class Target extends Node3D:
	var hits := 0
	func take_damage(_amount: float, _impulse: Vector3, _special: bool) -> void:
		hits += 1

class SlideObserver extends Node:
	var player: CharacterBody3D
	var victim: Target
	var camera: Node
	var moving_through_hit := false
	var froze_on_hit := false
	var peak_speed := 0.0
	var peak_height := -INF
	var min_hips := INF
	var max_lead := 0.0
	var max_hip_step := 0.0
	var max_foot_step := 0.0
	var max_wrist_step := 0.0
	var camera_shook := false
	var rig: Skeleton3D
	var hips := -1
	var right := -1
	var left := -1
	var wrist := -1
	var previous := PackedVector3Array()
	func _physics_process(_delta: float) -> void:
		var live: bool = player.get("is_dodging")
		var nodes := PackedVector3Array([rig.get_bone_global_pose(hips).origin,rig.get_bone_global_pose(right).origin,rig.get_bone_global_pose(left).origin,rig.get_bone_global_pose(wrist).origin])
		if live:
			var phase: float = player.call("_slide_phase")
			var speed := player.get_real_velocity()
			var flat := Vector2(speed.x,speed.z).length()
			peak_speed = maxf(peak_speed, flat)
			peak_height = maxf(peak_height, player.global_position.y)
			min_hips = minf(min_hips, nodes[0].y)
			if not previous.is_empty():
				max_hip_step = maxf(max_hip_step, nodes[0].distance_to(previous[0]))
				max_foot_step = maxf(max_foot_step, maxf(nodes[1].distance_to(previous[1]),nodes[2].distance_to(previous[2])))
				max_wrist_step = maxf(max_wrist_step, nodes[3].distance_to(previous[3]))
			if phase > 0.34 and phase < 0.72:
				max_lead = maxf(max_lead, (nodes[1] - nodes[0]).z)
			if victim.hits > 0 and phase < 0.66:
				moving_through_hit = moving_through_hit or flat > 3.0
				froze_on_hit = froze_on_hit or flat < 0.5
			camera_shook = camera_shook or float(camera.get("shake_trauma")) > 0.001
		previous = nodes

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)

func _key(key: Key, pressed: bool, shift: bool = false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.shift_pressed = shift
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tick(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 2701, 0)
	var player := main.get_node("Player") as CharacterBody3D
	var camera := main.get_node("CameraRig")
	camera.call("set_mode", 1, true)
	var motion := player.get_node("AvatarMotion")
	var rig := player.get("_skeleton") as Skeleton3D
	var avatar := player.get("_char_instance") as Node3D
	var state := root.get_node("GameState")
	var yaw0 := avatar.rotation.y
	await _tick(12)
	var h := rig.find_bone("J_Bip_L_Hand")
	var hip := rig.find_bone("J_Bip_C_Hips")
	var rest_hand := rig.get_bone_global_pose(h) * Vector3(0.060, -0.018, 0.0) - rig.get_bone_global_pose(hip).origin
	var elbow := rig.find_bone("J_Bip_L_LowerArm")
	var rest_elbow := rig.get_bone_global_pose(elbow).origin - rig.get_bone_global_pose(hip).origin
	_key(KEY_SHIFT, true, true)
	_key(KEY_W, true, true)
	await _tick(46)
	_check(motion.get("_state") == "Run", "physical Shift+W sprint state")
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	await _tick(32)
	_check(motion.get("_state") == "Catch_Breath", "released Shift + stopped leads to breath")
	var palm := rig.get_bone_global_pose(h) * Vector3(0.060, -0.018, 0.0) - rig.get_bone_global_pose(hip).origin
	_check(palm.distance_to(Vector3(0.148, 0.062, 0.036)) < 0.056, "left palm within 6cm of hip contact")
	_check(palm.distance_to(rest_hand) > 0.025 or (rig.get_bone_global_pose(elbow).origin - rig.get_bone_global_pose(hip).origin).distance_to(rest_elbow) > 0.04, "recovery is not resting hand")
	var hair := rig.find_bone("J_Sec_Hair2_01")
	_check(rig.get_bone_pose_rotation(hair).angle_to(rig.get_bone_rest(hair).basis.get_rotation_quaternion()) > 0.001, "secondary hair visibly driven")
	await _screen("breathing")
	_key(KEY_W, true)
	await _tick(10)
	_check(motion.get("_state") == "Walk", "movement immediately cancels recovery")
	_key(KEY_W, false)
	await _tick(24)
	_check(motion.get("_state") == "Idle", "ordinary walk stop does not recover")
	var before := player.global_position
	var visual := player.get("_visual_root") as Node3D
	var forward := -visual.global_basis.z
	var right := visual.global_basis.x
	var exposed := Target.new()
	exposed.add_to_group("enemies")
	main.add_child(exposed)
	exposed.global_position = before + forward * 3.35 + right * 0.25
	var second := Target.new()
	second.add_to_group("enemies")
	main.add_child(second)
	second.global_position = before + forward * 4.22 - right * 0.23
	await _tick(4)
	var stamina: float = state.stamina
	var camera_heading: float = camera.yaw
	var time_scale: float = Engine.time_scale
	var observer := SlideObserver.new()
	observer.player = player
	observer.rig = rig
	observer.hips = hip
	observer.right = rig.find_bone("J_Bip_R_Foot")
	observer.left = rig.find_bone("J_Bip_L_Foot")
	observer.wrist = rig.find_bone("J_Bip_L_Hand")
	observer.victim = exposed
	observer.camera = camera
	observer.process_physics_priority = 50
	main.add_child(observer)
	var rest_hips := rig.get_bone_global_pose(hip).origin.y
	var unwanted_fx := false
	var side_camera: Camera3D
	var game_camera := camera.get_camera() as Camera3D
	if OS.get_cmdline_user_args().has("--screens") and DisplayServer.get_name() != "headless":
		side_camera = Camera3D.new()
		side_camera.fov = 43.0
		main.add_child(side_camera)
	_key(KEY_W, true)
	_key(KEY_SPACE, true)
	await _tick(1)
	_key(KEY_W, false)
	await _tick(6)
	_key(KEY_SPACE, false)
	_check(motion.get("_state") == "Dash_Slide", "Space launches one continuous run and heel slide")
	_check(player.global_position.distance_to(before) > 0.45 and absf(player.global_position.y - before.y) < 0.10, "opening acceleration stays grounded")
	var photo_taken := false
	for _j in 54:
		unwanted_fx = unwanted_fx or is_instance_valid(main.find_child("DashFeedback*", true, false))
		var phase: float = player.call("_slide_phase")
		if side_camera != null and not photo_taken and phase >= 0.43 and phase <= 0.62 and player.get("is_dodging"):
			photo_taken = true
			var waist := player.global_position + Vector3.UP * 0.63
			side_camera.global_position = waist + right * 2.55 - forward * 0.24 + Vector3.UP * 0.30
			side_camera.look_at(waist + forward * 0.22 - Vector3.UP * 0.23)
			side_camera.make_current()
			await _screen("slide-clean-side")
			game_camera.make_current()
		await _tick(1)
	var travel := player.global_position.distance_to(before)
	_check(travel > 3.50 and travel < 4.40, "unobstructed slide reaches the designed travel")
	_check(observer.peak_speed > 8.7 and observer.peak_height < before.y + 0.10, "sprint-driven peak never launches")
	_check(rest_hips - observer.min_hips > 0.35 and observer.max_lead > 0.53, "actual skeleton lowers and reaches with one heel")
	_check(exposed.hits == 1 and second.hits == 0, "first available target is contacted once per action")
	_check(observer.moving_through_hit and not observer.froze_on_hit, "a hit does not freeze the character or its travel")
	_check(not unwanted_fx and not observer.camera_shook, "no slide-specific effects or camera shake")
	var continuity := Vector3(observer.max_hip_step, observer.max_foot_step, observer.max_wrist_step)
	_check(continuity.x < 0.086 and continuity.y < 0.17 and continuity.z < 0.14, "hip, ankles and wrist remain continuous through clip overlaps")
	_check(absf(angle_difference(camera_heading, camera.yaw)) < 0.001, "slide does not rotate the camera heading")
	_check(is_equal_approx(time_scale, Engine.time_scale), "hit pause never changes the world clock")
	_check(not player.get("is_dodging") and state.stamina < stamina - 12.0, "chain exits and drains stamina")
	_check(absf(angle_difference(yaw0, avatar.rotation.y)) < 0.04, "avatar returns to base heading")

	# Repeat into both a tall wall and a low object, with a valid attack target
	# just beyond either blocker. Body and shoe ray may not tunnel through.
	for height in [1.50, 0.44]:
		player.global_position = before
		player.velocity = Vector3.ZERO
		state.stamina = 100.0
		var hidden := Target.new()
		hidden.add_to_group("enemies")
		main.add_child(hidden)
		hidden.global_position = before + forward * 2.75
		var blocker := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.1, height, 0.14)
		shape.shape = box
		blocker.add_child(shape)
		main.add_child(blocker)
		blocker.global_basis = visual.global_basis
		blocker.global_position = before + forward * 2.2 + Vector3.UP * height * 0.5
		await _tick(8)
		_key(KEY_W, true)
		_key(KEY_SPACE, true)
		await _tick(1)
		_key(KEY_W, false)
		await _tick(8)
		_key(KEY_SPACE, false)
		await _tick(54)
		_check((player.global_position - before).dot(forward) < 2.02 and not player.get("is_dodging"), "solid %.2fm blocker stops slide safely" % height)
		_check(hidden.hits == 0, "%.2fm blocker protects covered target" % height)
		blocker.queue_free()
		hidden.queue_free()
		await _tick(4)
	# Merge a shallow wall angle into the actual slide motion instead of
	# ghosting through or losing the entire movement at a glancing impact.
	player.global_position = before
	player.velocity = Vector3.ZERO
	state.stamina = 100.0
	var slanted := StaticBody3D.new()
	var blade := CollisionShape3D.new()
	var rail := BoxShape3D.new()
	rail.size = Vector3(0.14, 1.4, 5.2)
	blade.shape = rail
	slanted.add_child(blade)
	main.add_child(slanted)
	slanted.global_basis = visual.global_basis.rotated(Vector3.UP, 0.30)
	slanted.global_position = before + forward * 1.6 + right * 0.49 + Vector3.UP * .70
	await _tick(8)
	_key(KEY_W, true)
	_key(KEY_SPACE, true)
	await _tick(1)
	_key(KEY_W, false)
	await _tick(8)
	_key(KEY_SPACE, false)
	await _tick(54)
	var skim := player.global_position - before
	_check(skim.dot(forward) > 3.15 and skim.dot(right) < -.18 and not player.get("is_dodging"), "glancing wall projects onto a safe tangent")
	slanted.queue_free()

	# Holding the run input blends straight out of the slide with no neutral
	# shuffle or one-frame stop. Verify the real mapped keys and real speed.
	player.global_position = before
	player.velocity = Vector3.ZERO
	state.stamina = 100.0
	await _tick(10)
	_key(KEY_SHIFT, true, true)
	_key(KEY_W, true, true)
	await _tick(28)
	_check(motion.get("_state") == "Run", "held-input setup uses actual sprint")
	_key(KEY_SPACE, true, true)
	await _tick(4)
	_key(KEY_SPACE, false, true)
	var into_run := false
	for step in 60:
		await _tick(1)
		if player.get("is_dodging") and player.call("_slide_phase") > 0.92:
			var v := player.get_real_velocity()
			into_run = into_run or Vector2(v.x,v.z).length() > 4.5
	_check(into_run and motion.get("_state") == "Run", "holding sprint returns to run without a neutral pause")
	_key(KEY_W, false, true)
	_key(KEY_SHIFT, false)

	print("SLIDE_ACTION: %d checks, %d failures; palma=%s, travel=%.2fm, peak=%.2fm/s, hip drop=%.2fm, heel reach=%.2fm, joints step=%.3f/%.3f/%.3f m, open/second=%d/%d" % [checks,failures,Vector3(palm),travel,observer.peak_speed,rest_hips-observer.min_hips,observer.max_lead,continuity.x,continuity.y,continuity.z,exposed.hits,second.hits])
	var result := 1 if failures else 0
	var audio := root.get_node_or_null("AudioManager")
	if audio:
		for voice in audio.get_children():
			if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
				voice.stop()
				voice.stream = null
	main.queue_free()
	await process_frame
	if DisplayServer.get_name() == "headless":
		for _frame in 12:
			OS.delay_msec(15)
			await process_frame
	call_deferred("quit", result)

func _screen(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--screens") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/tmp/disinfest-ground-" + name + ".png")
