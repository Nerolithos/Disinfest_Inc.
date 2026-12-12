extends SceneTree
## Run from an isolated copy using the actual renderer and a fixed simulation step.
## --path . --resolution 960x600 --disable-vsync --fixed-fps 60 -s res://tests/visual_tour.gd -- --tour-dir=/tmp/disinfest-vis
## The figures are elapsed post-draw intervals of staged stationary viewpoints,
## not GPU queries or end-to-end game FPS. Never load or save a player's run.
const TOUR_SEED := 20261210
const FLOORS := {
	"OFFICE":[1,"cubicle_bullpen"], "POOL":[2,"pool_basin"], "SURREAL":[3,"anomaly_chamber"],
	"DATACENTER":[4,"server_hall"], "SAFE_FLOOR":[5,"supply_warehouse"], "GREENHOUSE":[6,"conservatory_bed"],
	"COMMERCIAL":[7,"cafeteria"], "ARCHIVE":[8,"archive_stacks"], "MAINTENANCE":[9,"boiler_bay"],
	"BOSS_FLOOR":[10,"boss_arena"], "SUBMERGED":[11,"cubicle_bullpen"]
}
var app
var out := ""
var samples := 0
var report := {}
var selected: PackedStringArray = []
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tour-dir=/tmp/"):
			out = arg.trim_prefix("--tour-dir=").simplify_path()
		if arg.begins_with("--tour-samples="):
			samples = clampi(int(arg.trim_prefix("--tour-samples=")),0,240)
		if arg.begins_with("--tour-themes="):
			selected = arg.trim_prefix("--tour-themes=").split(",")
	if not out.begins_with("/tmp/") or DisplayServer.get_name()=="headless":
		printerr("A native renderer and --tour-dir=/tmp/... are required.")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	AudioServer.set_bus_mute(0,true)
	seed(TOUR_SEED)
	var scene := ProjectSettings.get_setting("application/run/main_scene") as String
	change_scene_to_file(scene)
	await scene_changed
	app = current_scene
	app._on_start_new_game(TOUR_SEED,0)
	# Do not let real keyboard, mouse or controller events open an inventory
	# or walk the actor away from a reference mark during native captures.
	root.set_disable_input(true)
	for action in InputMap.get_actions():
		InputMap.action_erase_events(action)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	app._ui._hud_root.hide()
	if selected.is_empty() or selected.has("ENTRY"):
		await view("street",Vector3(0,.08,21),1,.0,.16)
		await view("lobby",Vector3(1.4,.08,-0.50),1,.26,-.08)
	for theme in FLOORS:
		if not selected.is_empty() and not selected.has(theme): continue
		var spec: Array = FLOORS[theme]
		app._load_floor(spec[0],theme)
		var bp: FloorBlueprint = app._current_blueprint
		for actor in get_nodes_in_group("enemies"):
			actor.set_physics_process(false)
		if bp.theme_id != theme:
			failures += 1
			continue
		var chosen: Dictionary = bp.rooms[0]
		for room in bp.rooms:
			if room.room_type == spec[1]:
				chosen = room
				break
		var center := bp.cell_to_world(chosen.center,.035)
		var loc := center + Vector3(-.58,0,clampf(chosen.rect.size.y * .46,1.22,2.65))
		var yaw := -.24
		var pitch := -.20
		if theme == "POOL":
			# Qualify the water pixels too: room type alone does not imply a wet tile.
			var wet := false
			for y in bp.grid_h:
				for x in bp.grid_w:
					if bp.get_cell(x,y) == FloorBlueprint.CellType.WATER and bp.get_cell(x,y+1) == FloorBlueprint.CellType.WATER:
						loc = bp.cell_to_world(Vector2i(x,y+1),.04)
						wet = true
						break
				if wet: break
			pitch = -.36
			yaw = .04
		if theme == "BOSS_FLOOR":
			loc = app._player.global_position
			yaw = 0.
			pitch = -.04
		if theme == "SURREAL":
			await view("surreal_dark",loc,0,yaw,pitch)
			root.get_node("GameState").flashlight_on = true
			await view("surreal_lit",loc,0,yaw,pitch)
			root.get_node("GameState").flashlight_on = false
			continue
		await view(str(theme).to_lower(),loc,1,yaw,pitch)
		if theme == "OFFICE":
			await view("office_first",loc,0,yaw,pitch)
			await view("office_top",loc,2,.74,pitch)
	if report.has("surreal_lit") and report.surreal_lit.mean <= report.surreal_dark.mean + .004:
		failures += 1
		printerr("Torch did not reveal the room")
	var file := FileAccess.open(out.path_join("tour.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	app.queue_free()
	await process_frame
	for a in root.get_node("AudioManager").get_children():
		if a.has_method("stop"): a.stop()
	await create_timer(.18,true).timeout
	print("VISUAL TOUR ",report.size()," shots, ",failures," failures")
	quit(0 if failures==0 and report.size()>0 else 1)

func view(label:String, at:Vector3, mode:int, yaw:float, pitch:float) -> void:
	var p: Node3D = app._player
	var rig: CameraRig = app._camera_rig
	p.global_position = at
	p.set("velocity",Vector3.ZERO)
	p.get("_visual_root").rotation.y = yaw
	rig.yaw = yaw
	rig.iso_yaw = yaw
	rig.pitch = pitch
	rig.set_mode(mode,true)
	for i in 12: await RenderingServer.frame_post_draw
	if paused or not p.can_process():
		failures += 1
		printerr("Inactive simulation: ",label)
	if label.begins_with("surreal_") and p.get("_flashlight_spot").visible != (label == "surreal_lit"):
		failures += 1
		printerr("Runtime light not in requested state: ",label)
	var cam := root.get_camera_3d()
	var image := root.get_texture().get_image()
	var path := out.path_join(label+".png")
	if image.is_empty() or image.save_png(path) != OK or cam != rig._camera or rig.current_mode != mode:
		failures += 1
		return
	var stats := {"mode":mode,"size":str(image.get_size()),"camera":str(cam.global_transform),"position":str(p.global_position)}
	image.resize(80,50,Image.INTERPOLATE_BILINEAR)
	var total := 0.
	var squared := 0.
	for y in 50:
		for x in 80:
			var l := image.get_pixel(x,y).get_luminance()
			total += l
			squared += l*l
	stats.mean = total/4000.
	stats.stddev = sqrt(maxf(0.,squared/4000.-stats.mean*stats.mean))
	if not label.begins_with("surreal") and (stats.stddev < .012 or stats.mean > .95):
		failures += 1
		printerr("No visible detail at ",label)
	if samples>0:
		for i in 6: await RenderingServer.frame_post_draw
		var times:Array[float] = []
		var prev := Time.get_ticks_usec()
		for i in samples:
			await RenderingServer.frame_post_draw
			var t := Time.get_ticks_usec()
			times.append((t-prev)*.001)
			prev = t
		times.sort()
		stats.median_ms = snappedf(times[samples/2],.01)
		stats.p90_ms = snappedf(times[int(samples*.9)],.01)
	stats.draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	stats.primitives = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	report[label] = stats
	print("TOUR ",label," ",JSON.stringify(stats))
