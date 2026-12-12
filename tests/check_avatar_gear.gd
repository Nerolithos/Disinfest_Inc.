extends SceneTree

var main: Node
var player: Node3D
var motion: Node
var inspect_cam: Camera3D
var original_cam: Node3D
var out: String
var render := false
var faults := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(result: bool, text: String) -> void:
	checks += 1
	if not result:
		faults += 1
		printerr("FAIL: " + text)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	render = DisplayServer.get_name() != "headless" and not args.is_empty()
	out = args[0] if not args.is_empty() else ""
	if render:
		DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	main = current_scene
	player = main.get_node("Player")
	motion = player.get_node("AvatarMotion")
	original_cam = main.get_node("CameraRig")
	main.get_node("GameUI").hide()
	inspect_cam = Camera3D.new()
	inspect_cam.fov = 29.0
	main.add_child(inspect_cam)
	# Gentle preview-only light, fixtures are untouched.
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.82,0.88,1.0)
	fill.light_energy = 0.38
	fill.omni_range = 5.0
	player.add_child(fill)
	fill.position = Vector3(0.0, 2.0, -1.0)
	var gs = root.get_node("GameState")
	var rig := player.get("_skeleton") as Skeleton3D
	var arms: Array[MeshInstance3D] = motion.get("_view_arms")
	var body: Array[MeshInstance3D] = motion.get("_meshes")
	_expect(arms.size() == 1 and body.size() == 2, "one arm view and two full avatar meshes")
	if not arms.is_empty():
		_expect(arms[0].skin != null, "same skeletal binding in the first-person model")
	var crowbar := player.get("_crowbar_node") as Node3D
	var pistol := player.get("_pistol_node") as Node3D
	var flashlight := player.get("_flashlight_node") as Node3D
	var spot := player.get("_flashlight_spot") as SpotLight3D
	var muzzle := player.get("_muzzle_light") as OmniLight3D
	_expect(spot.get_parent() == flashlight, "beam follows actual lens")
	_expect(muzzle.get_parent() == pistol, "flash follows actual muzzle")
	for item in ["crowbar","pistol","flashlight"]:
		var side := "L" if item == "flashlight" else "R"
		var prop: Node3D = {"crowbar":crowbar,"pistol":pistol,"flashlight":flashlight}[item]
		var offset := Vector3(0.0,0.073,0.0) if item == "crowbar" else (Vector3(0.0,-0.016,0.009) if item == "pistol" else Vector3(0.0,0.0,0.021))
		var hand := prop.get_parent() as BoneAttachment3D
		var center := prop.transform * offset
		_expect(center.distance_to(Vector3(0.060 if side == "L" else -0.060, -0.018, 0.0)) < 0.006, item + " handle intersects the calibrated palm center")
		for mode in [1,0]:
			gs.equipped_slot = 1 if item == "pistol" else (0 if item == "crowbar" else 2)
			gs.flashlight_on = item == "flashlight"
			player.call("update_equipped_visuals")
			original_cam.pitch = -0.16
			original_cam.call("set_mode",mode,true)
			var view := original_cam.call("get_camera") as Camera3D
			var direction: Vector3 = original_cam.call("get_aim_forward")
			motion.call("set_world_aim", direction, view.global_position)
			motion.call("set_animation","Idle",1.0)
			for i in 36:
				motion.call("_apply",1.0/60.0,false)
			await process_frame
			var closed := rig.get_bone_pose_rotation(rig.find_bone("J_Bip_" + side + "_Middle2")) 
			var rest := rig.get_bone_rest(rig.find_bone("J_Bip_" + side + "_Middle2")).basis.get_rotation_quaternion()
			_expect(closed.angle_to(rest) > 0.65, item + " curls around grip")
			if not arms.is_empty():
				_expect(arms[0].visible == (mode == 0) and body[0].visible == (mode == 1), item + " correct view visibility")
			if item == "flashlight":
				var align := (-spot.global_basis.z.normalized()).dot(flashlight.global_basis.z.normalized())
				_expect(align > 0.999, "light points along lens axis")
			if item == "pistol" and mode == 0:
				var tip := muzzle.global_position
				var aim_goal := view.global_position + direction * 18.0
				var barrel := pistol.global_basis.z.normalized()
				var error_degrees := rad_to_deg(barrel.angle_to((aim_goal - tip).normalized()))
				_expect(error_degrees < 0.35, "first-person pistol points at the camera aim line: " + str(error_degrees))
				print("FP muzzle alignment error: %.3f degrees" % error_degrees)
			if not render:
				continue
			if mode == 0:
				(original_cam.call("get_camera") as Camera3D).make_current()
			else:
				inspect_cam.make_current()
				var v := hand.global_position
				inspect_cam.look_at_from_position(v + Vector3(0.57 if side == "R" else -0.57, 0.25, -0.54), v)
			await _snapshot(item + ("-hand.png" if mode == 1 else "-fp.png"))
		# Peak poses for responsive action choreography.
		var state: String = {"crowbar":"Attack_Melee", "pistol":"Attack_Ranged", "flashlight":"Walk"}[item]
		motion.call("set_animation",state,1.0)
		motion.set("_elapsed",0.20 if item == "crowbar" else (0.05 if item == "pistol" else 0.17))
		for i in 6:
			motion.call("_apply",1.0/600.0,false)
		motion.call("_apply",0.0,true)
		if render:
			await _snapshot(item + "-action-fp.png")
	# Sample the same gait twice: one foot plants near rest height while its opposite lifts.
	motion.call("set_animation", "Walk", 1.0)
	motion.set("_gait", TAU * 0.80)
	motion.call("_apply", 0.0, true)
	var left_ankle := rig.get_bone_global_pose(rig.find_bone("J_Bip_L_Foot")).origin
	var right_ankle := rig.get_bone_global_pose(rig.find_bone("J_Bip_R_Foot")).origin
	_expect(left_ankle.y - right_ankle.y > 0.04, "walking differentiates planted and swing ankles")
	motion.set("_gait", TAU * 0.30)
	motion.call("_apply", 0.0, true)
	left_ankle = rig.get_bone_global_pose(rig.find_bone("J_Bip_L_Foot")).origin
	right_ankle = rig.get_bone_global_pose(rig.find_bone("J_Bip_R_Foot")).origin
	_expect(right_ankle.y - left_ankle.y > 0.04, "next half-cycle exchanges the support leg")
	motion.call("set_crouching", true)
	motion.call("set_animation", "Attack_Melee", 1.35)
	motion.call("_apply", 0.0, true)
	_expect(rig.get_bone_pose_position(rig.find_bone("J_Bip_C_Hips")).y < 0.66, "attack respects crouch stance")
	print("GEAR QA: ", checks, " checks; ", faults, " failures; all three grips tested at palm and fingers, full-body + forearm views, tool/light origins.")
	paused = false
	main.queue_free()
	var audio_manager := root.get_node("AudioManager")
	for audio in audio_manager.get_children():
		if audio.has_method("stop"):
			audio.stop()
	await process_frame
	audio_manager.queue_free()
	await create_timer(0.3, true).timeout
	quit(faults)

func _snapshot(name: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_expect(image.save_png(out + "/" + name) == OK, "save " + name)

