extends SceneTree
## Runtime taps record actual AudioStreamPlayer scheduling after native input.
const Audio = preload("res://src/audio/PlayerAcoustics.gd")
var passed := 0
var failed := 0
var samples: Array[Dictionary] = []
var t := 0
var player: CharacterBody3D
var foley: Node3D

func _initialize() -> void:
	call_deferred("_run")

func ck(result: bool, title: String) -> void:
	if result:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", title)

func ticks(n: int) -> void:
	for _step in n:
		await physics_frame
		await process_frame
		t += 1

func key(button: int, down: bool, shift: bool = false) -> void:
	var input := InputEventKey.new()
	input.physical_keycode = button
	input.keycode = button
	input.shift_pressed = shift
	input.pressed = down
	Input.parse_input_event(input)
	Input.flush_buffered_events()

func click(down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = root.get_visible_rect().get_center()
	mouse.pressed = down
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()

func events(bank: String) -> Array[Dictionary]:
	return samples.filter(func(x: Dictionary) -> bool: return x.bank == bank)

func _listen(bank: String, take: int, level: float, phase: float) -> void:
	var lane_level := float(foley.get_node("AirAndEffort").volume_db) if bank.begins_with("breath_") else level
	samples.append({"bank":bank, "take":take, "level":level, "lane_level":lane_level, "phase":phase, "frame":t})

func _surface_probe(where: Vector3, expected: String) -> void:
	player.global_position = where
	player.velocity = Vector3.ZERO
	await ticks(12)
	ck(player.is_on_floor() and foley.call("surface_at", player.global_position, "wood") == expected,
		"physical ground ray chooses " + expected + " instead of wrong fallback")

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 2701, 0)
	player = main.get_node("Player")
	foley = player.get_node("PlayerAcoustics")
	foley.connect("cue_started", _listen)
	var selected_rng: RandomNumberGenerator = foley.get("_rng")
	selected_rng.seed = 270143
	await ticks(14)
	ck(foley.get("_stream_cache").size() == 63, "all 63 streams primed before first move")
	var stream := load("res://assets/audio/player/hurt_0.ogg") as AudioStream
	ck(stream != null and stream.get_length() > 0.14, "real decoded recording loaded; no synth resource")
	ck(foley.get_node("AirAndEffort").bus == ( &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"), "voice obeys existing global effects bus")

	await _surface_probe(Vector3(0,0.30,24.2),"asphalt")
	await _surface_probe(Vector3(0,0.24,16.8),"concrete")
	await _surface_probe(Vector3(0,0.23,2.8),"tile")
	var nearby := StaticBody3D.new()
	nearby.set_meta("audio_surface","metal")
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.5,.3,.5)
	col.shape = box
	nearby.add_child(col)
	main.add_child(nearby)
	nearby.global_position = player.global_position + Vector3(0.66,0.73,-0.04)
	await ticks(4)
	ck(foley.call("surface_at", player.global_position, "grass") == "tile", "nearby obstacle or projected surface does not override ground")
	nearby.queue_free()

	await _surface_probe(Vector3(0,0.23,17.2),"concrete")
	var camera := main.get_node("CameraRig") as CameraRig
	camera.yaw = 0.0
	camera.set_mode(CameraRig.Mode.ISOMETRIC, true)
	await ticks(3)
	ck((foley.get_node("Shoe0") as AudioStreamPlayer3D).max_distance >= 28.0 and float(foley.call("distance_trim", player.global_position)) >= 7.0,
		"far tactical camera keeps local footfalls audible without moving the listener")
	camera.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	key(KEY_SHIFT, true, true)
	key(KEY_W, true, true)
	await ticks(122)
	key(KEY_W,false,true)
	key(KEY_SHIFT,false)
	var running := events("breath_run")
	var steps := events("step_concrete")
	ck(running.size() >= 2 and running[0].level < -19.0, "actual held sprint plays low-volume breath variations")
	ck(steps.size() >= 4, "actual sprint schedules physical concrete contacts")
	if running.size() >= 2:
		ck(running[0].take != running[1].take, "running breath never immediately repeats a take")
	await ticks(160)
	var recovered := events("breath_recovery")
	ck(recovered.size() == 3, "one three-breath hands-on-hip recovery")
	var phases: Array[float] = []
	for cue in recovered:
		phases.append(float(cue.phase))
	if recovered.size() == 3:
		for i in 3:
			ck(absf(recovered[i].phase-float(Audio.RECOVERY_BEATS[i])) < .017, "breath %d follows body pose phase" % (i+1))
		ck(not running.is_empty() and recovered.all(func(cue: Dictionary) -> bool: return is_equal_approx(cue.lane_level, running[-1].lane_level)),
			"actual recovery playback gain equals the last sprint pulse")
		ck(recovered[0].take != recovered[1].take and recovered[1].take != recovered[2].take and not running.is_empty() and absf(recovered[0].level-running[-1].level) < .1, "recovery varies takes and keeps the last sprint breath level")

	ck(events("greeting").is_empty(), "no unsolicited voice from sprint or idle")
	key(KEY_SPACE,true)
	await ticks(3)
	key(KEY_SPACE,false)
	ck(events("greeting").size() == 1 and foley.get_node("WaveVoice").stream != null,
		"stationary Space plays exactly one recorded hello")
	await ticks(14)
	ck(not bool(foley.call("greet")), "manual voice has a short anti-repeat guard")
	await ticks(137)
	click(true)
	await ticks(2)
	click(false)
	ck(events("swing_heavy").size() == 1, "actual first melee click produces authentic recorded whoosh")
	await ticks(35)
	var state := root.get_node("GameState")
	var hp_before := float(state.get("hp"))
	player.call("take_damage", 7.0)
	await ticks(3)
	ck(float(state.get("hp")) < hp_before and events("hurt").size() == 1, "actual injury produces performer vocal")
	player.call("take_damage", 29.0)
	await ticks(3)
	ck(events("hurt_heavy").size() == 1, "heavy loss picks separate takes")

	for pair in [[1,"OFFICE"],[2,"GREENHOUSE"],[3,"POOL"]]:
		main.call("_load_floor", pair[0], pair[1])
		await ticks(8)
		var floor := main.get("_current_scene") as Node3D
		var bp: FloorBlueprint = floor.get("blueprint")
		var seen := {}
		for y in bp.grid_h:
			for x in bp.grid_w:
				if not bp.is_walkable(x,y):
					continue
				var at := bp.cell_to_world(Vector2i(x,y), 0.025)
				var name_from_tile: String = floor.call("get_surface_at",at)
				seen[name_from_tile] = at
		if pair[1] == "OFFICE":
			ck(seen.has("carpet") and seen.has("tile") and seen.has("wood") and seen.has("concrete"), "office types follow physical finishes (carpet, service tile, board floor, corridor)")
			ck(floor.find_child("MM_WalkSurface_wood",true,false) != null, "wood material covers actual part of executive room floor")
		elif pair[1] == "GREENHOUSE":
			ck(seen.has("grass") and seen.has("dirt") and seen.has("concrete"), "localized real ground and dirt alongside concrete")
			for kind in ["grass","dirt"]:
				var mesh := floor.find_child("MM_WalkSurface_"+kind,true,false) as MultiMeshInstance3D
				ck(mesh != null and mesh.multimesh.instance_count < 42, kind + " stays a small physical patch, never the projected meadow")
		elif pair[1] == "POOL":
			ck(seen.has("water") and seen.has("tile") and seen.has("concrete"), "water region does not turn all rooms into splash audio")
		for kind: String in seen:
			var before := events("step_" + Audio.canonical(kind)).size()
			foley.call("step", kind, seen[kind], -10.0)
			ck(events("step_" + Audio.canonical(kind)).size() == before+1, "rendered surface loads a real take for " + kind)

	print("PLAYER_AUDIO %d/%d; run=%d recovery=%s step-concrete=%d" % [passed,passed+failed,running.size(),phases,steps.size()])
	foley.call("reset")
	for voice in root.get_node("AudioManager").get_children():
		if voice is AudioStreamPlayer or voice is AudioStreamPlayer3D:
			voice.stop()
			voice.stream = null
	main.queue_free()
	await process_frame
	for _i in 10:
		OS.delay_msec(10)
		await process_frame
	quit(1 if failed else 0)
