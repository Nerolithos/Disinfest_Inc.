extends SceneTree
## Verifies the loaded cue resources and channel position using Main, not asset filenames alone.
var checks := 0
var failures := 0
var events: Array = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + note)

func run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var manager := root.get_node("AudioManager")
	manager.connect("door_cue_started", func(mat, opening, take): events.append([mat, opening, take]))
	var at := Vector3(0,1,0)
	for finish: String in ["wood","metal"]:
		for opening: bool in [true,false]:
			var before := events.size()
			var phase := "open" if opening else "close"
			for take in 3:
				var stem := "res://assets/audio/doors/%s_%s_%d.ogg" % [finish,phase,take]
				var st := load(stem) as AudioStream
				check(st != null and st.get_length() >= .12, "recorded take resolves: " + stem)
			for i in 3:
				manager.call("play_door", at, opening, finish, -11.0)
			check(events.size() == before + 3, "exactly one cue for each door motion")
			if events.size() != before + 3:
				continue
			check(events[-1][0] == finish and events[-1][1] == opening and events[-1][2] != events[-2][2],
				"open/close and material route without immediate repetition")
			var voice := manager.get_child(-1) as AudioStreamPlayer3D
			check(voice != null and voice.global_position.is_equal_approx(at+Vector3.UP*.94),
				"sound originates from the handle height")
	for node in manager.get_children():
		if node is AudioStreamPlayer3D or node is AudioStreamPlayer:
			node.stop()
			node.stream = null
			if node is AudioStreamPlayer3D:
				node.queue_free()
	manager.get("_sfx_cache").clear()
	current_scene.queue_free()
	await process_frame
	for i in 10:
		OS.delay_msec(10)
		await process_frame
	print("DOOR_FOLEY %d/%d" % [checks-failures,checks])
	quit(1 if failures else 0)
