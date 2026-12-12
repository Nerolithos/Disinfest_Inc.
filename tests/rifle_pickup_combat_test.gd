extends SceneTree
## Walkthrough-level checks on the loaded Main scene, real slot/loot/input and active rig.
const Grip = preload("res://src/player/StandardAvatarGrip.gd")
var pass_count := 0
var fail_count := 0
var native_shots := ""
var gun_events: Array[Vector3] = []

func _initialize() -> void:
	_run.call_deferred()

func ok(condition: bool, msg: String) -> void:
	if condition:
		pass_count += 1
		print("[PASS] ", msg)
	else:
		fail_count += 1
		printerr("[FAIL] ", msg)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func mouse(held: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = held
	Input.parse_input_event(event)
	await ticks(2)

func key(code: int) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await ticks(2)
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await ticks(2)

func shot(path: String) -> void:
	if native_shots.is_empty():
		return
	await RenderingServer.frame_post_draw
	ok(root.get_texture().get_image().save_png(native_shots.path_join(path + ".png")) == OK, "native screenshot " + path)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screens=") and DisplayServer.get_name() != "headless":
			native_shots = arg.trim_prefix("--screens=")
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 771199, 5)
	var player = main.get_node("Player")
	var state := root.get_node("GameState")
	var rig := main.get_node("CameraRig") as CameraRig
	var motion := player.get_node("AvatarMotion")
	player.weapon_fired.connect(func(from: Vector3, to: Vector3): gun_events.append(from); gun_events.append(to))
	var before: int = state.ammo_in_mag
	var old: Dictionary = state.to_save_dict().duplicate(true)
	var pickups: Dictionary = {}
	for i in get_nodes_in_group("interactables"):
		var d: Dictionary = i.data
		var id := str(d.get("item_id",""))
		if id in ["scoped_rifle", "ammo_rifle"]:
			pickups[id] = i
	ok(pickups.size() == 2 and state.hotbar_ids.size() == 5, "actual supply floor creates separate rifle and ammunition pickups")
	if pickups.size() != 2:
		quit(1)
		return
	for id in ["scoped_rifle", "ammo_rifle"]:
		var pickup: Node3D = pickups[id]
		player.global_position = pickup.global_position - Vector3.UP * pickup.global_position.y
		player.velocity = Vector3.ZERO
		await ticks(5)
		await key(KEY_E)
		ok(not is_instance_valid(pickup) or not pickup.can_interact(), "E collects " + id)
	ok(state.hotbar_ids.size() == 6 and state.rifle_in_mag == 4 and state.rifle_reserve == 6 and state.ammo_in_mag == before, "inventory, ammo and legacy ammo are separated")
	await key(KEY_6)
	ok(player.get_equipped_item_id() == "scoped_rifle" and player.get("_rifle_node").visible, "new slot equips visible prop")
	await ticks(70)
	var skeleton: Skeleton3D = motion.get("_skeleton")
	var left := skeleton.get_bone_global_pose(skeleton.find_bone("J_Bip_L_Hand"))
	var right := skeleton.get_bone_global_pose(skeleton.find_bone("J_Bip_R_Hand"))
	var palm := left * Grip.LEFT_PALM_CENTER
	var contact := (right * Grip.mount("scoped_rifle") * Grip.rifle_support_palm()).origin
	print("RIFLE PALM GAP mm ", 1000.0 * palm.distance_to(contact))
	ok(palm.distance_to(contact) < .056, "left palm meets prop contact, right hand socket owns prop")
	if not native_shots.is_empty():
		var portrait := Camera3D.new()
		main.add_child(portrait)
		var focus: Vector3 = player.global_position + Vector3(0,1.09,0)
		portrait.global_position = focus + Vector3(1.24,0.30,-1.47)
		portrait.fov = 44
		portrait.look_at(focus)
		portrait.make_current()
		await shot("a_held_rifle")
		portrait.queue_free()
		rig.get_camera().make_current()
	for mode in [CameraRig.Mode.THIRD_PERSON, CameraRig.Mode.ISOMETRIC, CameraRig.Mode.FIRST_PERSON]:
		rig.set_mode(mode, true)
		var before_shot: int = state.rifle_in_mag
		await mouse(true)
		await ticks(9)
		ok(rig.is_rifle_scoped() and state.rifle_in_mag == before_shot, "holding opens scope without firing in mode " + str(mode))
		if mode == CameraRig.Mode.THIRD_PERSON:
			await shot("b_scope")
		await mouse(false)
		ok(not rig.is_rifle_scoped() and rig.current_mode == mode and state.rifle_in_mag == before_shot - 1, "release fires exactly once and restores base view")
		ok(float(motion.get("_weapon_kick")) == 1.0 and float(motion.get("_weapon_kick_time")) > 0.20, "strong visible avatar recoil")
		await ticks(70)
	ok(gun_events.size() == 6 and state.ammo_in_mag == before, "three scope shots emitted and pistol rounds untouched")
	await mouse(true)
	paused = true
	await process_frame
	ok(not rig.is_rifle_scoped(), "pause cancels scope immediately")
	paused = false
	await mouse(false)
	ok(gun_events.size() == 6 and state.rifle_in_mag == 1, "release after modal cancel never fires")
	rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	await mouse(true)
	ok(rig.is_rifle_scoped(), "scope can reopen after modal cancellation")
	Input.action_press("move_forward")
	await key(KEY_SPACE)
	Input.action_release("move_forward")
	ok(player.is_dodging and not rig.is_rifle_scoped() and rig.current_mode == CameraRig.Mode.THIRD_PERSON,
		"Space starts the grounded action and drops the scope back to its original view")
	await mouse(false)
	ok(gun_events.size() == 6 and state.rifle_in_mag == 1 and player.get_equipped_item_id() == "scoped_rifle",
		"releasing the mouse during a slide neither fires nor changes equipment")
	await ticks(80)
	await mouse(true)
	await mouse(false)
	await ticks(70)
	await mouse(true)
	await mouse(false)
	ok(state.rifle_in_mag == 4 and state.rifle_reserve == 2 and gun_events.size() == 8, "dry release reloads only this magazine")
	await ticks(70)
	await key(KEY_2)
	await mouse(true)
	await mouse(false)
	ok(state.ammo_in_mag == before - 1 and state.rifle_in_mag == 4 and float(motion.get("_weapon_kick")) == .47, "sidearm still fires and gives lighter avatar kick")
	var expanded: Dictionary = state.to_save_dict().duplicate(true)
	ok(state.from_save_dict(old) and state.hotbar_ids.size() == 5 and state.rifle_in_mag == 0, "older five-slot save still loads")
	ok(state.from_save_dict(expanded) and state.hotbar_ids.size() == 6 and state.rifle_in_mag == 4 and state.rifle_reserve == 2, "scoped loadout persists independently")
	print("RIFLE INTEGRATION ", pass_count, "/", pass_count + fail_count)
	var audio := root.get_node("AudioManager")
	for voice in audio.get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	main.queue_free()
	await process_frame
	for tick in 14:
		OS.delay_msec(12)
		await process_frame
	quit(0 if fail_count == 0 else 1)
