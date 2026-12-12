extends SceneTree
## Tool handedness checks on actual imported GLB named parts and VRoid knuckles.
## Exercises both camera views, varied aim, a full swipe and singular wrist frames.
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL TOOL GRIP: ", label)

func _part(prop: Node3D, part: String) -> MeshInstance3D:
	return prop.find_child(part, true, false) as MeshInstance3D

func _point(sk: Skeleton3D, bone: String) -> Vector3:
	return sk.to_global(sk.get_bone_global_pose(sk.find_bone(bone)).origin)

func _solve(motion: Node, cam: Camera3D, aim: Vector3, ticks: int = 24) -> void:
	motion.call("set_world_aim", aim, cam.global_position)
	for i in ticks:
		motion.call("_apply", 1.0 / 60.0, false)
	await process_frame

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var stage := current_scene
	var player := stage.get_node("Player") as CharacterBody3D
	player.set_physics_process(false)
	var camera := stage.get_node("CameraRig")
	var motion := player.get_node("AvatarMotion")
	var rig := player.get("_skeleton") as Skeleton3D
	var gs := root.get_node("GameState")
	var crowbar := player.get("_crowbar_node") as Node3D
	var torch := player.get("_flashlight_node") as Node3D
	var beam := player.get("_flashlight_spot") as SpotLight3D
	var hook := _part(crowbar, "CrowbarClawTip")
	var lens := _part(torch, "Cylinder")
	_check(hook != null and lens != null, "real named hook and lens geometry")
	var least_thumb_bar := 1.0
	var least_thumb_torch := 1.0
	var least_distal_bar := 1.0
	var least_distal_torch := 1.0
	var least_beam := 1.0
	var largest_frame_step := 0.0
	var largest_crowbar_idle := 0.0
	var crown_clear := true
	var carry_fp_visible := false
	for mode in [1, 0]:
		gs.equipped_slot = 0
		gs.flashlight_on = true
		player.call("update_equipped_visuals")
		camera.call("set_mode", mode, true)
		var cam: Camera3D = camera.call("get_camera")
		motion.call("set_animation", "Idle", 1.0)
		for angle in [-0.88, -0.61, -0.20, 0.0, 0.34, 0.72, 0.89]:
			var aim := Vector3(0.12 * sin(angle), angle, -1.0).normalized()
			await _solve(motion, cam, aim)
			var claw_tip := hook.to_global(hook.get_aabb().get_center())
			var bar_tail := crowbar.to_global(Grip.CROWBAR_TAIL)
			var lens_tip := lens.to_global(lens.get_aabb().get_center())
			var torch_tail := torch.to_global(Grip.TORCH_TAIL)
			var bar_thumb := (_point(rig,"J_Bip_R_Index1") - _point(rig,"J_Bip_R_Little1")).normalized()
			var light_thumb := (_point(rig,"J_Bip_L_Index1") - _point(rig,"J_Bip_L_Little1")).normalized()
			var right_forward := (_point(rig,"J_Bip_R_Hand") - _point(rig,"J_Bip_R_LowerArm")).normalized()
			var left_forward := (_point(rig,"J_Bip_L_Hand") - _point(rig,"J_Bip_L_LowerArm")).normalized()
			var right_x := -(rig.global_basis * rig.get_bone_global_pose(rig.find_bone("J_Bip_R_Hand")).basis.x)
			var left_x := rig.global_basis * rig.get_bone_global_pose(rig.find_bone("J_Bip_L_Hand")).basis.x
			least_thumb_bar = minf(least_thumb_bar, (claw_tip-bar_tail).normalized().dot(bar_thumb))
			least_thumb_torch = minf(least_thumb_torch, (lens_tip-torch_tail).normalized().dot(light_thumb))
			least_distal_bar = minf(least_distal_bar, right_x.normalized().dot(right_forward))
			least_distal_torch = minf(least_distal_torch, left_x.normalized().dot(left_forward))
			least_beam = minf(least_beam, (-beam.global_basis.z).normalized().dot(aim))
			crown_clear = crown_clear and claw_tip.y > bar_tail.y + 0.10
			largest_crowbar_idle = maxf(largest_crowbar_idle, claw_tip.y - bar_tail.y)
			if mode == 0 and absf(angle) < 0.01:
				carry_fp_visible = cam.is_position_in_frustum(crowbar.to_global(Grip.CROWBAR_GRIP)) and cam.is_position_in_frustum(torch.to_global(Grip.TORCH_GRIP))
		var swing_axes := PackedVector3Array()
		motion.call("set_animation", "Attack_Melee", 1.0)
		for i in 30:
			await _solve(motion, cam, Vector3.FORWARD, 1)
			swing_axes.push_back(crowbar.global_basis.y.normalized())
			var a := (hook.to_global(hook.get_aabb().get_center()) - crowbar.to_global(Grip.CROWBAR_TAIL)).normalized()
			var thumb := (_point(rig,"J_Bip_R_Index1") - _point(rig,"J_Bip_R_Little1")).normalized()
			least_thumb_bar = minf(least_thumb_bar, a.dot(thumb))
			if i > 0:
				largest_frame_step = maxf(largest_frame_step, swing_axes[i-1].angle_to(swing_axes[i]))
		_check(swing_axes[1].angle_to(swing_axes[14]) > 0.48, "shared animation moves actual tool through swipe in mode %d" % mode)
	var stable := true
	var peak_roll := 0.0
	for is_left: bool in [true,false]:
		var sign_value := 1.0 if is_left else -1.0
		var prior := Vector3.UP
		var previous := Basis.IDENTITY
		for i in 121:
			var theta := lerpf(-0.46, 0.46, i / 120.0)
			var axis := Vector3(0.0, 0.0, 1.0)
			var arm := Vector3(0,-sin(theta),cos(theta))
			var frame := Grip.anatomical_frame(axis, arm, prior, is_left)
			stable = stable and frame.determinant() > 0.997 and frame.z.dot(axis) > 0.999
			if i > 0:
				peak_roll = maxf(peak_roll, previous.get_rotation_quaternion().angle_to(frame.get_rotation_quaternion()))
			prior = frame.x * sign_value
			previous = frame
	_check(crown_clear and largest_crowbar_idle > 0.18 and carry_fp_visible, "crooked head reads above grip; props in first-person frustum")
	_check(least_thumb_bar > 0.86 and least_thumb_torch > 0.94, "actual claw and lens lead toward actual thumb knuckles")
	_check(least_distal_bar > 0.72 and least_distal_torch > 0.72, "fingers extend away from elbows in both carries")
	_check(least_beam > 0.98, "beam not flipped across extreme aiming pitches")
	_check(largest_frame_step < 0.80, "actual claw stays continuous across strike")
	_check(stable and peak_roll < 0.46, "no one-frame flip when forearm crosses tool axis")
	print("TOOL HANDEDNESS: %d/%d | thumb hook/lens %.3f/%.3f | wrist distal %.3f/%.3f | min aim %.3f | roll %.1f degrees" % [checks-failures,checks,least_thumb_bar,least_thumb_torch,least_distal_bar,least_distal_torch,least_beam,rad_to_deg(peak_roll)])
	var manager := root.get_node("AudioManager")
	for voice in manager.get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	stage.queue_free()
	await process_frame
	for i in 8:
		OS.delay_msec(12)
		await process_frame
	quit(1 if failures else 0)
