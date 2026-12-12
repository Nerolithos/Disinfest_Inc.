extends SceneTree
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func ck(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", reason)

func ticks(n: int) -> void:
	for _i in n:
		await physics_frame
		await process_frame

func axis(lamp: SpotLight3D) -> Vector3:
	return -lamp.global_basis.z.normalized()

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 4029, 0)
	var player: CharacterBody3D = main.get_node("Player")
	var camera := main.get_node("CameraRig") as CameraRig
	var state := root.get_node("GameState")
	var visual: Node3D = player.get("_visual_root")
	var flashlight: Node3D = player.get("_flashlight_node")
	var lamp: SpotLight3D = player.get("_flashlight_spot")
	var katana: Node3D = player.get("_katana_node")
	var wrist: Node3D = player.get("_right_hand_attach")
	camera.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	await ticks(22)
	state.set("flashlight_on", true)
	await ticks(31)
	var beam := axis(lamp)
	var player_yaw := visual.rotation.y
	var cam_yaw := camera.yaw
	var hinge := flashlight.transform
	for movement in [Vector2(190, -77), Vector2(175, 116), Vector2(-48, -65)]:
		camera.handle_mouse_motion(movement)
		await ticks(18)
		ck(absf(angle_difference(visual.rotation.y, player_yaw)) < 0.01 and beam.dot(axis(lamp)) > 0.9997
			and flashlight.transform.is_equal_approx(hinge), "third-person orbit cannot turn the idle beam or twist the prop")
	ck(absf(angle_difference(cam_yaw, camera.yaw)) > 0.30, "the fixture actually moved the camera around the player")
	ck(axis(lamp).dot(flashlight.global_basis.z.normalized()) > 0.9999, "spotlight originates from the real lens direction")
	Input.action_press("move_forward")
	await ticks(24)
	Input.action_release("move_forward")
	await ticks(28)
	ck(beam.dot(axis(lamp)) < 0.93 and axis(lamp).dot((visual.global_basis * Vector3(0,-0.085,-1)).normalized()) > 0.992, "movement turns the character and the beam with it")
	state.call("_swap_gear", "shotgun", "Test silhouette", "ranged", "", 2)
	player.call("select_hotbar_slot", 5)
	await ticks(62)
	var dock: Node3D = player.get("_sprint_light_socket")
	ck(flashlight.get_parent() == dock, "two-handed prop mounts the light to the body")
	var chest_beam := axis(lamp)
	var chest_transform := flashlight.transform
	camera.handle_mouse_motion(Vector2(227, 54))
	await ticks(19)
	ck(chest_beam.dot(axis(lamp)) > 0.9998 and flashlight.transform.is_equal_approx(chest_transform), "orbit cannot twist the chest-mounted beam either")
	state.call("_swap_gear", "katana", "Test katana", "melee", "", 0)
	player.call("select_hotbar_slot", 0)
	await ticks(67)
	ck(katana.visible and katana.get_parent() == wrist, "katana mounted to the actual right-hand bone socket")
	var held := katana.transform
	ck(held.origin.distance_to(Vector3(-0.061,-0.017,-0.001)) < 0.001 and held.basis.z.normalized().dot(Vector3.BACK) > 0.9999
		and held.basis.x.normalized().dot(Vector3.UP) > 0.9999, "katana has exact 90-degree axial roll with unchanged hilt and forward blade axis")
	camera.set_mode(CameraRig.Mode.FIRST_PERSON, true)
	await ticks(32)
	var fp1 := axis(lamp)
	camera.handle_mouse_motion(Vector2(0, -190))
	await ticks(28)
	ck(fp1.dot(axis(lamp)) < 0.97 and axis(lamp).dot(camera.get_aim_forward()) > 0.987, "first person still aims the beam with its view pitch")
	print("LANTERN_ORBIT: %d/%d" % [checks-failures, checks])
	for voice in root.get_node("AudioManager").get_children():
		if voice.has_method("stop"):
			voice.stop()
	main.queue_free()
	await process_frame
	await create_timer(0.18, true).timeout
	quit(1 if failures else 0)
