extends SceneTree
## Physical left-button input through the Main entry; targets isolate collision and HP.
class Target extends Node3D:
	var hits := 0
	var damage := 0.0
	func take_damage(amount: float, _push: Vector3, _special: bool) -> void:
		damage += amount
		hits += 1

var passed := 0
var failed := 0
var still: Camera3D
var follow: Camera3D
var save_stills := false

func _initialize() -> void:
	call_deferred("_run")

func ck(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)

func tick(n: int) -> void:
	for _i in n:
		await physics_frame
		await process_frame

func mouse(down: bool) -> void:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.position = root.get_visible_rect().size * Vector2(0.34, 0.47)
	mb.global_position = mb.position
	mb.pressed = down
	# This fixture verifies Main's gameplay dispatch, not OS pointer hover
	# or HUD controls. Native capture cameras can change hover mid-test.
	root.push_unhandled_input(mb, true)

func _target(parent: Node3D, where: Vector3) -> Target:
	var a := Target.new()
	a.add_to_group("enemies")
	parent.add_child(a)
	a.global_position = where
	return a

func _run() -> void:
	save_stills = OS.get_cmdline_user_args().has("--stills") and DisplayServer.get_name() != "headless"
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene as Node3D
	main.call("_on_start_new_game", 4029, 0)
	var player := main.get_node("Player") as CharacterBody3D
	var camera := main.get_node("CameraRig")
	camera.call("set_mode", 1, true)
	var motion := player.get_node("AvatarMotion")
	var rig: Skeleton3D = player.get("_skeleton")
	var visual: Node3D = player.get("_visual_root")
	var avatar: Node3D = player.get("_char_instance")
	var state := root.get_node("GameState")
	var wrist := rig.find_bone("J_Bip_L_Hand")
	var shoulder := rig.find_bone("J_Bip_L_UpperArm")
	var right_wrist := rig.find_bone("J_Bip_R_Hand")
	var right_shoulder := rig.find_bone("J_Bip_R_UpperArm")
	var ankle := rig.find_bone("J_Bip_R_Foot")
	var kicking_hip := rig.find_bone("J_Bip_R_UpperLeg")
	var kicking_knee := rig.find_bone("J_Bip_R_LowerLeg")
	var torch: Node3D = player.get("_flashlight_node")
	var dock: Node3D = player.get("_sprint_light_socket")
	var crowbar: Node3D = player.get("_crowbar_node")
	await tick(12)
	var rest_wrist := (rig.get_bone_global_pose(wrist).origin - rig.get_bone_global_pose(shoulder).origin).z
	var rest_ankle := rig.get_bone_global_pose(ankle).origin.y
	var start_yaw := avatar.rotation.y
	var camera_yaw := float(camera.get("yaw"))
	var front := -visual.global_basis.z
	var side := visual.global_basis.x
	var start := player.global_position
	var near := _target(main, start + front * 1.45 + side * 0.13)
	var second := _target(main, start + front * 2.10 + side * 0.13)
	var covered := _target(main, start + front * 1.0 - side * 0.56)
	var wall := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.48,1.60,.15)
	col.shape = box
	wall.add_child(col)
	main.add_child(wall)
	wall.global_basis = visual.global_basis
	wall.global_position = start + front * .58 - side * .33 + Vector3.UP * .80

	if save_stills:
		follow = camera.call("get_camera") as Camera3D
		still = Camera3D.new()
		still.fov = 45.0
		main.add_child(still)

	var moves := ["Attack_Melee", "Attack_Punch", "Attack_SideKick", "Attack_Melee"]
	for i in moves.size():
		await tick(5)
		state.set("stamina", 100.0)
		state.set("flashlight_on", i == 1)
		var time := Engine.time_scale
		var was := near.hits
		var old_damage := near.damage
		mouse(true)
		await tick(1)
		mouse(false)
		ck(motion.get("_state") == moves[i], "input variation %s" % moves[i])
		var want_cd := .65 if i == 1 else (.66 if i == 2 else .58)
		var want_lock := .445 if i == 1 else (.47 if i == 2 else .36)
		ck(absf(float(player.get("attack_cooldown")) - want_cd) < .038 and absf(float(player.get("action_lock_timer")) - want_lock) < .038, "combo has a slightly longer beat; other moves unchanged")
		ck(is_equal_approx(float(state.get("stamina")), 88.0), "same stamina cost")
		var best_punch := 0.0
		var best_kick := 0.0
		var max_reach := 0.0
		var pitch_at_max := 90.0
		var knee_at_max := 180.0
		var second_fist := -INF
		var twist := 0.0
		var docked := false
		var clipped := false
		for j in 26:
			await tick(1)
			if j == 3:
				mouse(true)
				mouse(false)
			if j == 3:
				ck(near.hits == was, "no hit during windup")
			if j == 10 and i == 1:
				ck(near.hits == was + 1 and is_equal_approx(near.damage - old_damage, 14.0), "left contact occurs before right")
			best_punch = maxf(best_punch, (rig.get_bone_global_pose(wrist).origin - rig.get_bone_global_pose(shoulder).origin).z - rest_wrist)
			var foot_pos := rig.get_bone_global_pose(ankle).origin
			best_kick = maxf(best_kick, foot_pos.y - rest_ankle)
			if i == 2 and j == 8:
				var chamber_hip := rig.get_bone_global_pose(kicking_hip).origin
				var chamber_knee := rig.get_bone_global_pose(kicking_knee).origin
				ck(near.hits == was and foot_pos.y - rest_ankle > 0.26
					and rad_to_deg((chamber_knee - chamber_hip).angle_to(foot_pos - chamber_knee)) > 45.0,
					"raised folded leg is visible before the strike and its damage")
			if i == 2 and j >= 12 and j <= 22:
				var hip := rig.get_bone_global_pose(kicking_hip).origin
				var knee := rig.get_bone_global_pose(kicking_knee).origin
				var delta := foot_pos - hip
				var horiz := Vector2(delta.x, delta.z).length()
				if horiz > max_reach:
					max_reach = horiz
					pitch_at_max = rad_to_deg(atan2(delta.y, horiz))
					knee_at_max = rad_to_deg((knee - hip).angle_to(foot_pos - knee))
			if j >= 10:
				var fist_from_shoulder := rig.get_bone_global_pose(right_wrist).origin - rig.get_bone_global_pose(right_shoulder).origin
				second_fist = maxf(second_fist, fist_from_shoulder.y)
			twist = maxf(twist, absf(angle_difference(start_yaw, avatar.rotation.y)))
			docked = docked or torch.get_parent() == dock
			clipped = clipped or crowbar.get_parent() == player.get("_crowbar_belt")
			if save_stills and (((j == 8 and i == 0) or (j in [8, 15] and i == 2)) or (i == 1 and j in [6, 13])) and i < 3:
				var focus := player.global_position + Vector3.UP * 0.92
				still.global_position = focus + side * 2.17 + front * 1.53 + Vector3.UP * .26
				still.look_at(focus)
				still.make_current()
				await RenderingServer.frame_post_draw
				ck(root.get_texture().get_image().save_png("/tmp/disinfest-crowbar-%d-%d.png" % [i, j]) == OK, "native capture")
				follow.make_current()
		ck(near.hits == was + (2 if i == 1 else 1) and is_equal_approx(near.damage - old_damage, 34.0), "combo split into two hits without power creep")
		ck(covered.hits == 0 and second.hits == 0, "geometry and single best candidate protect other targets")
		ck(crowbar.visible and player.call("get_equipped_item_id") == "crowbar", "tool remains equipped in right hand")
		ck(is_equal_approx(Engine.time_scale, time) and absf(angle_difference(camera_yaw, float(camera.get("yaw")))) < .001, "no gameplay clock or lens turn")
		if i == 1:
			ck(best_punch > 0.22 and docked, "left fist really extends; lit torch is on the chest, not in that hand")
			ck(second_fist > 0.03 and clipped, "right fist rises above its shoulder with the crowbar off both hands")
		if i == 2:
			ck(best_kick > 0.25 and twist < 1.95, "raised leg without a full spin")
			ck(max_reach > 0.52 and absf(pitch_at_max) < 14.0 and knee_at_max < 32.0, "right leg extends nearly horizontal and actually straightens at contact")
		print("POSE ", moves[i], " fist=",best_punch," second fist=",second_fist," ankle=",best_kick," swivel=",twist," extension=",max_reach, " pitch=",pitch_at_max," knee=",knee_at_max)
		await tick(29)
		if i == 1:
			ck(crowbar.get_parent() == player.get("_right_hand_attach"), "crowbar returns smoothly from belt to hand")
			ck(torch.get_parent() != dock and bool(state.get("flashlight_on")), "torch returns to left hand without changing its switch")
	print("CROWBAR_VARIETY: %d passed; %d failed" % [passed, failed])
	var audio := root.get_node("AudioManager")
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
	quit(1 if failed else 0)
