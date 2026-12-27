extends SceneTree
## Scene-level exercise, intentionally never writes a save slot.

const MAIN = "res://scenes/Main.tscn"
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok:bool, label:String)->void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error(label)

func _run()->void:
	var bgm := root.get_node_or_null("AudioManager/OfficeScore/UnifiedBGM") as AudioStreamPlayer
	if bgm != null:
		bgm.stop()
		bgm.stream = null
	var gen = load("res://src/pcg/FloorGenerator.gd")
	var plan = load("res://src/world/NightArcadePlan.gd")
	var state = root.get_node("GameState")
	var safe := 0
	var commercial := 0
	for n in range(32):
		var bp = gen.generate_floor(n+7000,5,state.GENERATOR_VERSION,"SAFE_FLOOR")
		var site:Dictionary = plan.plan(bp)
		if not site.is_empty():
			safe += 1
		bp = gen.generate_floor(n+7000,6,state.GENERATOR_VERSION,"COMMERCIAL")
		site = plan.plan(bp)
		if not site.is_empty():
			commercial += 1
			check(bp.rooms[site.room_id].room_type=="cafeteria","Cabinet in public dining room")
	check(safe==32,"5F introduces cabinet across 32 tested seeds: %s" % safe)
	check(commercial>0 and commercial<32,"Restaurant spawns sometimes, actual=%s" % commercial)
	change_scene_to_file(MAIN)
	await scene_changed
	var main = current_scene
	main._on_start_new_game(7000,5)
	var key := "5/SAFE_FLOOR"
	var fb = main._current_scene
	var machine = fb.nav_region.get_node_or_null("ShiftArcade")
	check(machine != null,"5F actual scene contains cabinet")
	if machine==null:
		quit(1)
		return
	if "--capture-arcade-floor" in OS.get_cmdline_user_args():
		await _capture_floor(main,machine)
		return
	var coin:Node = null
	for child in fb.get_children():
		if child.get("kind")=="pickup" and child.data.get("arcade_id")=="coin":
			coin = child
			break
	check(coin!=null,"coin exists as actual world pickup")
	if coin == null:
		quit(1)
		return
	coin.interact(main._player)
	check(state.get_item_count("night_token")==1,"pickup credits exactly one token")
	check(state.arcade_records[key].get("coin_collected",false),"pickup records collection")
	main._player.global_position=machine.to_global(Vector3(0,0,1.25))
	main._player._update_nearest_interactable()
	check(main._player._nearest_interactable==machine,"front-facing cabinet selectable through player interaction")
	main._player._try_interact()
	check(state.get_item_count("night_token")==0,"E spends one token")
	main._player.global_position=machine.to_global(Vector3(0,0,-0.25))
	main._player._update_nearest_interactable()
	check(main._player._nearest_interactable!=machine,"rear side cannot steal interaction")
	var site:Dictionary=plan.plan(main._current_blueprint)
	main._resolve_arcade_prize("ammo",machine.global_position,fb,site,key)
	var animated_drops := 0
	for child in fb.get_children():
		if child.get("kind")=="pickup" and child.data.get("arcade_id","").begins_with("ammo_"):
			animated_drops += 1
	check(animated_drops==3,"three live reward objects before reload")
	var restored:Dictionary=JSON.parse_string(JSON.stringify(state.to_save_dict()))
	check(state.from_save_dict(restored),"save roundtrip")
	main._load_floor(5)
	fb=main._current_scene
	var drops:Array[String]=[]
	for child in fb.get_children():
		if child.get("kind")=="pickup" and child.data.has("arcade_id"):
			drops.append(str(child.data.arcade_id))
	drops.sort()
	check(drops==["ammo_9mm","ammo_rifle","ammo_shotgun"],"three physical rewards restore without duplicate coin: %s" % [drops])
	var bullets_before:int=state.ammo_reserve
	for child in fb.get_children():
		if child.get("kind")=="pickup" and child.data.get("arcade_id")=="ammo_9mm":
			child.interact(main._player)
			break
	check(state.ammo_reserve==bullets_before+6,"prize pickup actually credits ammunition")
	check(not state.arcade_records[key].ammo.has("ammo_9mm"),"picked prize cannot respawn on reload")
	machine=fb.nav_region.get_node("ShiftArcade")
	site=plan.plan(main._current_blueprint)
	main._resolve_arcade_prize("laser",machine.global_position,fb,site,key)
	check(state.get_item_count("night_laser")==1,"unique arc emitter granted")
	main._player.select_hotbar_slot(state.hotbar_ids.find("night_laser"))
	check(main._player.get_equipped_item_id()=="night_laser","arc emitter selected")
	var rounds:int=state.ammo_in_mag
	main._player.attack_cooldown=0.0
	main._player._try_primary_action()
	check(main._player.attack_cooldown>0.0 and rounds==state.ammo_in_mag,"actual primary action emits without using pistol ammo")
	main._resolve_arcade_prize("swarm",machine.global_position,fb,site,key)
	check(state.arcade_swarm_due==6,"swarm scheduled for next eligible floor")
	var baseline:int=gen.generate_floor(7000,6,state.GENERATOR_VERSION,"OFFICE").enemies.size()
	main._load_floor(6,"OFFICE")
	check(baseline>0 and main._current_blueprint.enemies.size()==baseline*3,"loaded encounter is precisely triple")
	check(state.arcade_swarm_due==-1 and state.arcade_swarm_floor==6,"swarm consumed once and recorded")
	var again:int=main._current_blueprint.enemies.size()
	main._load_floor(6,"OFFICE")
	check(main._current_blueprint.enemies.size()==again,"same swarm on reload, no accumulation")
	main._load_floor(7,"OFFICE")
	check(main._current_blueprint.enemies.size()==gen.generate_floor(7000,7,state.GENERATOR_VERSION,"OFFICE").enemies.size(),"following floor returns to baseline")
	var legacy_seed:=7015
	var old_layout=gen.generate_floor(legacy_seed,6,state.GENERATOR_VERSION,"",true)
	check(state.from_save_dict({"global_seed":legacy_seed,"current_floor":6,"floor_keys":["fixture-key"]}),"old save accepted")
	main._load_floor(6,"",true)
	check(state.legacy_rotation_floor==6 and main._current_blueprint.theme_id==old_layout.theme_id and state.floor_keys.has("fixture-key"),"legacy save resumes its original rotation and retains keys")
	main._load_floor(7)
	check(state.legacy_rotation_floor==-1,"old save adopts new rotation on ascent")
	print("Night arcade integration: %d passed, %d failed" % [passed,failed])
	quit(1 if failed else 0)


func _capture_floor(main: Node,machine: Node3D) -> void:
	root.size = Vector2i(1152,864)
	var player := main._player as Node3D
	player.global_position = machine.to_global(Vector3(-1.3,0,2.0))
	player.hide()
	var camera := Camera3D.new()
	camera.fov = 43
	current_scene.add_child(camera)
	camera.global_position = machine.to_global(Vector3(1.24,1.51,2.55))
	camera.look_at(machine.to_global(Vector3(0,.88,.13)))
	camera.current = true
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png("/tmp/disinfest-night-cabinet-5f.png")
	print("5F native arcade capture: ",error)
	quit(error)
