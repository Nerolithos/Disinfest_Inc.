extends "res://tests/submerged_floor_test.gd"
## Real wet entry + source/retarget form checks. Water physics remains the app's.

func run() -> void:
	if not setup_profile():
		quit(2)
		return
	gs = root.get_node("GameState")
	var audio := root.get_node("AudioManager")
	for folder in ["ambient","sfx","footsteps"]:
		var dir := "res://assets/audio/" + str(folder)
		for file_name in DirAccess.get_files_at(dir):
			if file_name.ends_with(".wav"):
				audio._sfx_cache[dir + "/" + file_name] = null
	app = load(ENTRY).instantiate()
	root.add_child(app)
	current_scene = app
	await frame(3)
	app._on_start_new_game(77603, 0)
	app._load_floor(3, "SUBMERGED")
	await frame(4)
	player = app._player
	var stage: Node3D = app._current_scene
	var gate: Node3D = stage.get("arrival_stair")
	face(-gate.global_basis.z)
	await frame(3)
	await press("interact")
	await frame(39)
	var inner := gate.to_global(Vector3(0, 0, -2.1))
	check(await climb_to(inner, 125), "actual player enters water through usable bulkhead")
	await frame(15)
	var motion: Node = player.get_node("AvatarMotion")
	var rig: Skeleton3D = player.get("_skeleton")
	var default_id: String = player.get_equipped_item_id()
	check(motion.get("_state") == "Swim" and motion.get("_item") == "" and default_id == "crowbar", "real water frees both hands without dropping tool")
	var trough := 999.0
	var peak := 0.0
	var largest_raw := 0.0
	var largest_compacted := 0.0
	var move_l := 0.0
	var move_r := 0.0
	var tracks_checked := 0
	var paired_max := 0.0
	var previous_l := Vector3.INF
	var previous_r := Vector3.INF
	var left := rig.find_bone("J_Bip_L_Hand")
	var right := rig.find_bone("J_Bip_R_Hand")
	var lf := rig.find_bone("J_Bip_L_Foot")
	var rf := rig.find_bone("J_Bip_R_Foot")
	for i in 64:
		var at := float(i) / 64.0
		for j in [2,3,6,7]:
			var source: Vector3 = motion.call("_swim_vector", "Stroke", at, j * 3)
			largest_raw = maxf(largest_raw, absf(source.x))
			var compact: Vector3 = motion.get_script().call("_compact_swim_kick", source, j % 4 == 3)
			largest_compacted = maxf(largest_compacted, absf(compact.x))
	input("move_forward", true)
	for i in 57:
		await physics_frame
		await process_frame
		if float(motion.get("_swim_mix")) < 0.80:
			continue
		var l := rig.get_bone_global_pose(left).origin
		var r := rig.get_bone_global_pose(right).origin
		if previous_l.is_finite():
			move_l += previous_l.distance_to(l)
			move_r += previous_r.distance_to(r)
		previous_l = l
		previous_r = r
		var feet := absf(rig.get_bone_global_pose(lf).origin.x - rig.get_bone_global_pose(rf).origin.x)
		trough = minf(trough, feet)
		peak = maxf(peak, feet)
		var axes: PackedVector3Array = motion.get("_swim_tracks")
		paired_max = maxf(paired_max, axes[0].distance_to(Vector3(-axes[4].x, axes[4].y, axes[4].z)))
		tracks_checked += 1
	input("move_forward", false)
	check(largest_compacted < largest_raw * 0.52, "maximum lateral source amplitude reduces by roughly half or more")
	check(tracks_checked >= 9 and peak < 0.65 and peak > trough + 0.030, "actual rig has compact opening and visible closing")
	check(move_l > 0.18 and move_r > 0.18 and paired_max < 0.22, "both hands visibly pull with the same phase")
	print("SWIM_FORM: %d/%d | source lateral %.3f -> %.3f | actual ankle spread %.3f–%.3fm | left/right arm travel %.3f/%.3fm over %d frames; mirror error %.3f" % [checks-errors, checks, largest_raw, largest_compacted, trough, peak, move_l, move_r, tracks_checked, paired_max])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.SAVE_PATH))
	app.queue_free()
	await process_frame
	for i in 10:
		OS.delay_msec(10)
		await process_frame
	quit(1 if errors else 0)
