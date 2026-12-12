extends SceneTree
## Exercise the real Main scene and the player's active camera, not a lighting test set.
## Optional --light-captures=/tmp/... for native frames, --baseline for unchanged project.
var game
var output := ""
var baseline := false
var checks := 0
var errors := 0
var native := false
func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(message)

func view(label: String) -> void:
	for frame in 15:
		await process_frame
	if not native or output.is_empty():
		return
	var durations: Array[float] = []
	var last := Time.get_ticks_usec()
	for frame in 25:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		durations.append((now - last) * 0.001)
		last = now
	durations.sort()
	var image := root.get_texture().get_image()
	print("LIGHT ",label," ms50=",snappedf(durations[12],0.1)," ms90=",snappedf(durations[22],0.1)," calls=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	expect(image.save_png(output.path_join(label+".png")) == OK, "capture "+label)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--light-captures=/tmp/"):
			output = arg.trim_prefix("--light-captures=")
			DirAccess.make_dir_recursive_absolute(output)
		if arg == "--baseline":
			baseline = true
	native = DisplayServer.get_name() != "headless"
	game = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game)
	current_scene = game
	game._on_start_new_game(77603, 0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var state := root.get_node("GameState")
	var rig: CameraRig = game._camera_rig
	rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	state.flashlight_on = false
	await view("street")
	game._player.global_position = Vector3(-0.7,0.04,2.0)
	rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	await view("desk")
	for theme in ["OFFICE", "POOL", "SURREAL", "COMMERCIAL"]:
		game._load_floor(4, theme)
		game._ui.hide_dialogue()
		for creature in get_nodes_in_group("enemies"):
			creature.set_physics_process(false)
		var floor = game._current_scene
		var env: Environment = floor.find_children("*","WorldEnvironment",false,false)[0].environment
		var bp: FloorBlueprint = floor.blueprint
		if theme == "POOL":
			for y in bp.grid_h:
				for x in bp.grid_w:
					if bp.get_cell(x,y) == FloorBlueprint.CellType.WATER and bp.get_cell(x,y+1) == FloorBlueprint.CellType.WATER:
						game._player.global_position = bp.cell_to_world(Vector2i(x,y+1),.06)
						break
				if game._player.global_position != floor.spawn_position:
					break
		state.flashlight_on = false
		rig.yaw = .16
		rig.pitch = -.19
		rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
		await view(theme.to_lower())
		if theme == "SURREAL":
			expect(env.ambient_light_energy < .025 and not env.ssr_enabled and floor.floor_lights.is_empty(), "Blackout remains unlit")
			state.flashlight_on = true
			await view("torch")
			expect(game._player._flashlight_spot.visible, "Flashlight works on blackout floor")
			continue
		if baseline:
			continue
		var shadow_count := 0
		for light in floor.floor_lights:
			shadow_count += int(light.shadow_enabled)
		expect(shadow_count > 0 and shadow_count <= 2, "Two atlas slots at most: "+theme)
		var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
		expect(env.ssr_enabled == (forward and theme in ["POOL","COMMERCIAL"]), "Only hard-surface floors receive SSR: "+theme)
		var destination: Light3D = floor.floor_lights.back()
		var near_pos := destination.global_position
		floor.update_fog_of_war(near_pos, false)
		expect(destination.shadow_enabled, "Shadow budget follows the player: "+theme)
		floor.update_fog_of_war(near_pos,true)
		expect(not env.ssr_enabled, "No SSR in cutaway: "+theme)
		floor.update_fog_of_war(near_pos,false)
		expect(env.ssr_enabled == (forward and theme in ["POOL","COMMERCIAL"]), "Recover from cutaway: "+theme)
	game.queue_free()
	await process_frame
	for node in root.get_node("AudioManager").get_children():
		if node.has_method("stop"):
			node.stop()
	await create_timer(.22, true).timeout
	print("LIGHTING_RIG %d/%d" % [checks-errors, checks])
	quit(1 if errors else 0)
