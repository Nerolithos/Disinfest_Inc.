extends "res://tests/check_avatar_locomotion.gd"
## Track the actual rig, not just the animation clock, in the controller fixture.
var events := 0
var last_radius := 0.0

func _noise(_pos: Vector3, radius: float, _amount: float, reason: String) -> void:
	if reason.ends_with("footsteps"):
		events += 1
		last_radius = radius

func _run() -> void:
	_build_player_fixture()
	avatar = player.get_node("AvatarMotion")
	camera.call("set_mode", 1, true)
	player.connect("noise_emitted", _noise)
	await _steps(12)
	var floor_body := main.get_child(0)
	floor_body.set_meta("audio_surface", "carpet")
	_key(KEY_W, true)
	for mode in ["walk","run"]:
		if mode == "run":
			_key(KEY_SHIFT, true, true)
			_key(KEY_W, true, true)
		await _steps(40)
		var rig := player.get("_skeleton") as Skeleton3D
		var previous := {}
		var max_local_step := 0.0
		var last_pose := {}
		var slips := PackedFloat32Array()
		var offsets := PackedFloat32Array()
		var before := events
		for n in 150:
			var prior := events
			await _steps(1)
			var phase := float(avatar.get("_gait")) / PI
			if events > prior:
				offsets.append(absf(phase - roundf(phase)))
			for side in ["L", "R"]:
				var id := rig.find_bone("J_Bip_" + side + "_Foot")
				var local := rig.get_bone_global_pose(id).origin
				if last_pose.has(side):
					max_local_step = maxf(max_local_step,local.distance_to(last_pose[side]))
				last_pose[side] = local
				var ankle := rig.to_global(local)
				var cycle := fposmod(phase + (1.0 if side == "R" else 0.0), 2.0)
				if cycle < .25 and cycle > .04 and previous.has(side):
					slips.append(Vector2(ankle.x, ankle.z).distance_to(previous[side]))
				previous[side] = Vector2(ankle.x, ankle.z)
		slips.sort()
		offsets.sort()
		_check(max_local_step < (.14 if mode == "run" else .09), "no ankle snap on release")
		print("max local change ",max_local_step," radius ",last_radius)
		_check(slips.size() > 8 and slips[slips.size()/2] < .006, mode + " stance stays planted")
		_check(is_equal_approx(last_radius, 14.0 if mode == "run" else 6.5 * .69), "carpet softens walking only")
		print(mode," steps=",events-before," sound phase error=",offsets," early stance median displacement=",slips[slips.size()/2])
		_check(offsets.size() >= 5 and offsets[-1] < .08, mode+" footfalls at alternating contacts")
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	await _steps(32)
	var stopped := events
	await _steps(45)
	_check(events == stopped, "no footsteps at rest")
	floor_body.set_meta("audio_surface", "metal")
	camera.call("set_mode", 0, true)
	_key(KEY_W, true)
	await _steps(48)
	_check(events > stopped and is_equal_approx(last_radius, 6.5 * 1.19), "metal carries further")
	_check(absf(camera.get("bob_phase") - 2.0 * float(avatar.get("travel_phase"))) < .01, "camera matches gait")
	_key(KEY_W,false)
	await _steps(50)
	_check(camera.get("_bob_weight") < .01,"camera settles")
	print("STRIDE ", checks-failed, "/",checks)
	main.queue_free()
	await process_frame
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit(1 if failed else 0)
