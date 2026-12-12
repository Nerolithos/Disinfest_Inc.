extends SceneTree
## Run the real main scene and input route; no save slot data or network.
const ACTOR = preload("res://src/world/ReceptionClerk.gd")
var checks := 0
var fail := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		fail += 1
		printerr("FRONT DESK: ", label)

func _interact_key() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.keycode = KEY_E
	event.pressed = true
	Input.parse_input_event(event)
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	Input.parse_input_event(released)

func _save_frame(path: String) -> void:
	await RenderingServer.frame_post_draw
	var err := root.get_texture().get_image().save_png(path)
	check(err == OK, "saved native viewport " + path)

func run() -> void:
	var proof := OS.get_environment("DISINFEST_RECEPTION_CAPTURE")
	if not proof.is_empty():
		ProjectSettings.set_setting("audio/general/text_to_speech",false)
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._on_start_new_game(20261211,0)
	await physics_frame
	await process_frame
	var lobby = main.get_node("WorldContainer").get_child(0)
	var actor = lobby.get_node("ReceptionClerk")
	var interaction := lobby.get_node("ReceptionistInteract") as Interactable
	var player := main.get_node("Player") as Node3D
	var state := root.get_node("GameState")
	player.global_position=Vector3(-.07,.03,-3.43)
	for i in range(9):
		await physics_frame
		await process_frame
	var camera: Camera3D = null
	if not proof.is_empty():
		DirAccess.make_dir_recursive_absolute(proof)
		camera=Camera3D.new()
		root.add_child(camera)
		camera.position=Vector3(.44,1.59,-3.390)
		camera.look_at(Vector3(-.05,1.35,-5.19));camera.fov=45
		camera.make_current()
	check(actor.avatar != null and actor.rig != null and actor.avatar.scene_file_path == ACTOR.AVATAR_PATH, "the exact converted avatar is active")
	check(actor.jaw_shapes.size() == 5 and actor.face.get_blend_shape_count() == 57, "the live Godot face retains all five vowels and 57 morphs")
	check(not state.has_employee_badge and state.get_item_count("employee_badge")==0, "game starts without an employee badge")
	check(is_instance_valid(lobby.get_node_or_null("TurnstileBlocker")) and lobby.stairwell != null, "pre-acceptance doors still locked")
	_interact_key()
	await process_frame
	await physics_frame
	check(actor.is_handing_badge() and not state.has_employee_badge, "E plays a visible offer before granting the badge")
	var seen := {}
	var min_z := INF
	var max_z := -INF
	var max_height := 0.0
	var visible_count := 0
	var early := false
	var photographed_face := false
	var photographed_offer := false
	var checked_pause := false
	for i in range(155):
		await physics_frame
		await process_frame
		if i == 18:
			_interact_key() # Repeat during the ongoing offer.
		if i == 28:
			paused=true
			var before: float = actor._gesture
			for p in range(4):
				await process_frame
			checked_pause = is_equal_approx(actor._gesture,before)
			paused=false
		if actor._gesture > 0.0 and actor._gesture < ACTOR.OFFER_TIME -.05:
			early = early or state.has_employee_badge
		var biggest := 0.0
		for key: String in actor.jaw_shapes:
			var amt: float = actor.face.get_blend_shape_value(int(actor.jaw_shapes[key]))
			if amt >= .31:
				seen[key]=true
			biggest=maxf(biggest,amt)
		if actor.badge.is_visible_in_tree():
			visible_count += 1
			min_z=minf(min_z,actor.badge.global_position.z)
			max_z=maxf(max_z,actor.badge.global_position.z)
			max_height=maxf(max_height,actor.badge.global_position.y)
		if not proof.is_empty() and not photographed_face and biggest>.43 and actor._gesture<.42:
			photographed_face=true
			await _save_frame(proof.path_join("frontdesk-speaking.png"))
		if not proof.is_empty() and not photographed_offer and actor.badge.visible and actor._gesture>1.23 and actor._gesture<1.54:
			photographed_offer=true
			await _save_frame(proof.path_join("frontdesk-handoff.png"))
		if not actor.is_handing_badge() and visible_count > 0:
			break
	check(checked_pause, "pausing pauses the timed transfer")
	check(not early and state.has_employee_badge and state.get_item_count("employee_badge") == 1,"one inventory grant only after the offer")
	check(visible_count>12 and max_z-min_z>.17 and max_height>1.16,"the card visibly travels out and reaches above the countertop")
	check(seen.size()>=3,"speaking animates at least three distinct live vowel weights")
	check(not actor.badge.visible and not is_instance_valid(lobby.get_node_or_null("TurnstileBlocker")), "card retires and existing gate is open")
	_interact_key()
	for i in range(3):
		await process_frame
	check(not actor.is_handing_badge() and state.get_item_count("employee_badge")==1 and interaction.prompt_text=="[E] 与前台接待员交谈","repeat E plays directions, not another badge")
	var save: Dictionary=state.to_save_dict()
	check(save.has_employee_badge, "existing save format retains the received badge")
	if not proof.is_empty():
		check(photographed_face and photographed_offer,"both visual proof moments reached")
	print("FRONT DESK: %d/%d; %d vowel shapes observed; card reach Z %.2f m, height %.2f m" % [checks-fail,checks,seen.size(),max_z-min_z,max_height])
	if is_instance_valid(camera):
		camera.queue_free()
	main.queue_free()
	var audio := root.get_node_or_null("AudioManager")
	if audio:
		for child in audio.get_children():
			if child.has_method("stop"):
				child.stop()
	await process_frame
	if is_instance_valid(audio):
		audio.queue_free()
	await create_timer(.22,true).timeout
	quit(0 if fail == 0 else 1)
