extends SceneTree
## Exercise actual clicks and three game cameras through the Main scene.
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
const Accent = preload("res://src/player/ShotgunAccent.gd")
const Art = preload("res://src/items/ArmouryProps.gd")
var checks := 0
var errors := 0
var shot_count := 0
var aimed := Vector3.ZERO
var burst_tip := Vector3.ZERO
var burst_axis := Vector3.ZERO
var shot_mesh_dir := Vector3.ZERO
var flare_part_count := 0
var gun_tip := Vector3.ZERO
var stage: Node3D
var body: CharacterBody3D
var camera: CameraRig
var prop: Node3D
var still: Camera3D
var photos := false

func _initialize() -> void:
	call_deferred("_run")

func test(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL: ", label)

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame
		await process_frame

func mouse(on: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = on
	event.position = root.get_visible_rect().size * Vector2(0.34, 0.47)
	event.global_position = event.position
	# Test Main gameplay dispatch independently of system hover during capture.
	root.push_unhandled_input(event, true)

func record_shot(origin: Vector3, _end: Vector3) -> void:
	shot_count += 1
	gun_tip = origin
	shot_mesh_dir = prop.global_basis.z.normalized()
	var flare := stage.find_child("ShotgunCosmetic*", true, false) as Node3D
	if flare != null:
		burst_tip = flare.global_position
		burst_axis = -flare.global_basis.z
		flare_part_count = flare.find_children("*","MeshInstance3D",true,false).size()
	aimed = camera.get_aim_forward() if camera.current_mode != CameraRig.Mode.ISOMETRIC else -(body.get("_visual_root") as Node3D).global_basis.z

func _shot(name: String) -> void:
	if not photos:
		return
	var pos := body.global_position + Vector3.UP * 1.13
	var world_right := Vector3.RIGHT.rotated(Vector3.UP, camera.yaw)
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, camera.yaw)
	still.global_position = pos + world_right * 2.7 + fwd * 0.86 + Vector3.UP * 0.11
	still.look_at(pos + fwd * 0.14 - Vector3.UP * 0.18)
	still.make_current()
	await RenderingServer.frame_post_draw
	test(root.get_texture().get_image().save_png("/tmp/disinfest-shotgun-" + name + ".png") == OK, "screenshot " + name)
	camera.get_camera().make_current()

func _run() -> void:
	photos = OS.get_cmdline_user_args().has("--stills") and DisplayServer.get_name() != "headless"
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	stage = current_scene
	stage.call("_on_start_new_game", 660814, 0)
	body = stage.get_node("Player")
	camera = stage.get_node("CameraRig")
	var state := root.get_node("GameState")
	state.call("add_item", "shotgun", "Test silhouette", 1, "ranged")
	body.call("select_hotbar_slot", 5)
	var motion := body.get_node("AvatarMotion")
	var rig: Skeleton3D = body.get("_skeleton")
	var rear := rig.find_bone("J_Bip_R_Foot")
	var lead := rig.find_bone("J_Bip_L_Foot")
	var pelvis := rig.find_bone("J_Bip_C_Hips")
	var chest := rig.find_bone("J_Bip_C_UpperChest")
	var lh := rig.find_bone("J_Bip_L_Hand")
	var rh := rig.find_bone("J_Bip_R_Hand")
	if photos:
		still = Camera3D.new()
		still.fov = 42.0
		stage.add_child(still)
	await ticks(70)
	prop = body.call("get_long_prop_visual")
	test(body.call("get_equipped_item_id") == "shotgun" and prop != null and prop.visible, "same held shotgun after drawing")
	body.connect("weapon_fired", record_shot)

	for mode in [CameraRig.Mode.THIRD_PERSON, CameraRig.Mode.FIRST_PERSON, CameraRig.Mode.ISOMETRIC]:
		camera.yaw = 0.24
		camera.pitch = -0.11 if mode == CameraRig.Mode.THIRD_PERSON else 0.09
		camera.set_mode(mode, true)
		state.set("shotgun_in_mag", 2)
		await ticks(12)
		test(body.call("long_prop_visual_ready"), "two-hand ready in camera %d" % mode)
		var world_origin := body.global_position
		var resting_foot := rig.get_bone_global_pose(rear).origin
		var resting_lead := rig.get_bone_global_pose(lead).origin
		var rest_pelvis := rig.get_bone_global_pose(pelvis).origin
		var rest_chest := rig.get_bone_global_pose(chest).basis.get_rotation_quaternion()
		var ahead := shot_count
		var scale_before := Engine.time_scale
		mouse(true)
		test(shot_count == ahead + 1 and state.get("shotgun_in_mag") == 1, "one game shot from actual click")
		test(motion.get("_state") == "Attack_Shotgun", "separate rebound pose")
		test(aimed.dot(shot_mesh_dir) > .997 and aimed.dot(burst_axis) > .999, "prop and sparks face actual %d game aim" % mode)
		test((burst_tip - gun_tip).length() < .022 and prop.to_global(Art.pose_points("shotgun").front).distance_to(gun_tip) < .007, "effects originate at the mounted visual front")
		test(flare_part_count >= 10, "brief stylized fragments emitted")
		if mode == CameraRig.Mode.THIRD_PERSON:
			await _shot("papercut")
		mouse(false)

		var lift := 0.0
		var step := 0.0
		var lead_drift := 0.0
		var torso := 0.0
		var lean := 0.0
		var grip_max := 0.0
		var right_max := 0.0
		for i in 43:
			await ticks(1)
			if motion.get("_state") == "Attack_Shotgun":
				var ankle := rig.get_bone_global_pose(rear).origin
				var hips := rig.get_bone_global_pose(pelvis).origin
				lift = maxf(lift, ankle.y - resting_foot.y)
				step = maxf(step, resting_foot.z - ankle.z)
				lead_drift = maxf(lead_drift, rig.get_bone_global_pose(lead).origin.distance_to(resting_lead))
				torso = maxf(torso, rest_chest.angle_to(rig.get_bone_global_pose(chest).basis.get_rotation_quaternion()))
				lean = maxf(lean, rest_pelvis.z - hips.z)
				var l_palm := rig.to_global(rig.get_bone_global_pose(lh) * Grip.LEFT_PALM_CENTER)
				var l_goal := prop.to_global(motion.get("_long_support"))
				grip_max = maxf(grip_max, l_palm.distance_to(l_goal))
				var r_goal := rig.to_global((rig.get_bone_global_pose(rh) * Grip.mount("shotgun")).origin)
				right_max = maxf(right_max, r_goal.distance_to(prop.global_position))
			if i == 8 and mode == CameraRig.Mode.THIRD_PERSON:
				await _shot("recovery-step")
		test(lift > .071 and step > .167 and lead_drift < .085, "rear shoe lifts and steps back while the lead shoe stays planted")
		test(torso > .25 and lean > .09, "the visible body recoils, not only the camera")
		test(grip_max <= .053 and right_max <= .022, "left and right palms stay with presentation prop")
		test(shot_count == ahead + 1 and stage.find_child("ShotgunCosmetic*", true, false) == null, "no held input repeat or permanent flash")
		test(body.global_position.distance_to(world_origin) < .04 and is_equal_approx(scale_before, Engine.time_scale), "visual recoil leaves real collision and world clock alone")
		test(motion.get("_state") == "Idle" and rig.get_bone_global_pose(rear).origin.distance_to(resting_foot) < .038, "settles back to the normal stance")
		print("mode %d step %.3f m, lift %.3f, leading drift %.3f, spine %.3f rad, pelvis %.3f m, hand contacts %.1f/%.1f mm" %
			[mode, step, lift, lead_drift, torso, lean, grip_max*1000.0, right_max*1000.0])
		await ticks(9)

	print("SHOTGUN PRESENTATION %d/%d" % [checks-errors,checks])
	for voice in root.get_node("AudioManager").get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	stage.queue_free()
	await process_frame
	for i in 10:
		await process_frame
		OS.delay_msec(10)
	quit(int(errors > 0))
