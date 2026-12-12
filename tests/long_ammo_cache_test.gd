extends SceneTree
## Real generator across natural themes and real Main/FloorBuilder pickup.
## Optional --baseline-out and --verify-against paths record/compare the unchanged
## content so balance changes can be reviewed without keeping a second generator.
const AMMO := ["ammo_rifle", "ammo_shotgun"]
const FLOOR_NUMBERS := [1,2,3,4,5,6,7,8,9,10,11,12,16,20,23]
const SEEDS := 144
const FIRST_SEED := 392101
const GAMEPLAY_THEMES := ["OFFICE","ARCHIVE","DATACENTER","COMMERCIAL","POOL","SUBMERGED",
	"GREENHOUSE","MAINTENANCE","SURREAL","SAFE_FLOOR","BOSS_FLOOR"]
const CARDINAL := [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
var assertions := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	assertions += 1
	if not ok:
		failures += 1
		if failures <= 14:
			printerr("LONG AMMO CACHE: ",message)

func _signature(bp: FloorBlueprint, base_items: Array) -> String:
	return var_to_bytes([bp.theme_id,bp.seed_hash,bp.cells,bp.cell_room_id,bp.rooms,
		bp.graph_edges,bp.doors,bp.furniture,bp.interactables,base_items,bp.enemies,
		bp.cctv_nodes,bp.spawn_cell,bp.exit_cell,bp.active_anomalies]).hex_encode().sha256_text()

func _run() -> void:
	var baseline_path := ""
	var compare_path := ""
	var runtime_only := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--baseline-out=/tmp/"): baseline_path = arg.trim_prefix("--baseline-out=")
		if arg.begins_with("--verify-against=/tmp/"): compare_path = arg.trim_prefix("--verify-against=")
		if arg == "--runtime-only": runtime_only = true
	var state := root.get_node("GameState")
	var gen := load("res://src/pcg/FloorGenerator.gd")
	var snapshots := {}
	var baseline := {}
	if not compare_path.is_empty():
		baseline = JSON.parse_string(FileAccess.get_file_as_string(compare_path))
	var totals: Array[int] = [0,0]
	var floor_hits: Array[int] = [0,0]
	var added: Array[int] = [0,0]
	var new_by_theme := {}
	var special: Dictionary = {}
	var live_specs: Array[Dictionary] = [{},{}]
	for sd in range(FIRST_SEED, FIRST_SEED + SEEDS):
		for number in FLOOR_NUMBERS:
			var bp: FloorBlueprint = gen.generate_floor(sd,number,state.GENERATOR_VERSION)
			var base_items: Array = []
			var extra: Array = []
			var hits := [false,false]
			for item in bp.items:
				var which := AMMO.find(item.item_id)
				if which >= 0:
					totals[which] += int(item.count)
					hits[which] = true
				if item.get("reserve_cache",false):
					extra.append(item)
					_check(which >= 0,"only the desired two ammo types can be added")
					if which >= 0:
						added[which] += 1
						var spec := {"seed":sd,"floor":number,"cache":item}
						if live_specs[which].is_empty() and bp.theme_id in ["OFFICE","ARCHIVE","DATACENTER","COMMERCIAL","GREENHOUSE","MAINTENANCE"]:
							live_specs[which] = spec
						if bp.theme_id in ["SAFE_FLOOR","BOSS_FLOOR","SUBMERGED"] and not special.has(bp.theme_id):
							special[bp.theme_id] = spec
				elif item.item_id != "grenade":
					base_items.append(item)
			for i in 2:
				floor_hits[i] += int(hits[i])
			if not runtime_only:
				var key := "%s/%s" % [sd,number]
				var digest := _signature(bp,base_items)
				if not baseline_path.is_empty():
					snapshots[key] = digest
				if not compare_path.is_empty():
					_check(baseline.get(key,"") == digest,"legacy tiles/rooms/locks/loot/furniture/encounters unchanged: "+key)
				_check(extra.size() <= 1,"at most one small supplemental cache")
				for item in extra:
					var count: Array = new_by_theme.get(bp.theme_id,[0,0])
					var kind := AMMO.find(item.item_id)
					if kind>=0:
						count[kind]+=1
					new_by_theme[bp.theme_id] = count
					_verify_cache(bp,item)
				if not extra.is_empty() and posmod(sd+number,7)==0:
					_check(bp.items == gen.generate_floor(sd,number,state.GENERATOR_VERSION).items,"same seed and floor reproduces exact items")
		if runtime_only and not live_specs[0].is_empty() and not live_specs[1].is_empty() and special.size()==3:
			break
	if not baseline_path.is_empty():
		var file := FileAccess.open(baseline_path,FileAccess.WRITE)
		file.store_string(JSON.stringify(snapshots))
		print("LONG AMMO BASELINE floors=%d locations=%s rounds=%s snapshot=%s"
			% [snapshots.size(),floor_hits,totals,baseline_path])
	else:
		if not runtime_only:
			_check(added[0] >= 300 and added[1] >= 300,"both types appear on significantly more gameplay floors")
			_check(added[0]+added[1] < 1100 and abs(added[0]-added[1]) < 120,"caches remain occasional with roughly even type split")
			for theme in GAMEPLAY_THEMES:
				var counts: Array = new_by_theme.get(theme,[0,0])
				_check(counts[0]>0 and counts[1]>0,"both types can drop in "+theme)
			print("LONG AMMO DISTRIBUTION floors=%d locations=%s rounds=%s caches=%s themes=%s"
				% [SEEDS*FLOOR_NUMBERS.size(),floor_hits,totals,added,new_by_theme])
		_check(special.size()==3,"normal games produced a cache for warehouse, boss and submerged")
		live_specs.append_array(special.values())
		await _verify_runtime(live_specs)
	print("LONG AMMO CACHES %d/%d" % [assertions-failures,assertions])
	quit(0 if failures==0 else 1)

func _verify_cache(bp: FloorBlueprint, item: Dictionary) -> void:
	var at: Vector3 = item.pos
	var cell := bp.world_to_cell(at)
	var room: Dictionary = bp.rooms[item.room_id]
	var tile := bp.get_cell(cell.x,cell.y)
	var surface := tile==FloorBlueprint.CellType.FLOOR or (bp.theme_id=="SUBMERGED" and tile==FloorBlueprint.CellType.WATER)
	var is_boss_safe: bool = room.room_type=="boss_arena" and cell.y>=bp.spawn_cell.y
	_check(surface and bp.get_room_at(cell.x,cell.y)==item.room_id and bp.floor_number>=1
		and (is_boss_safe if bp.theme_id=="BOSS_FLOOR" else not room.is_spawn and not room.is_exit),
		"cache is floor-supported, not an exit obstacle, and a boss cache is behind the player")
	var locked := {}
	for door in bp.doors:
		if not str(door.locked_key_id).is_empty():
			locked[door.cell] = true
	var visited := {bp.spawn_cell:true}
	var q: Array[Vector2i] = [bp.spawn_cell]
	var i:=0
	while i<q.size():
		var p:=q[i]
		i+=1
		for d in CARDINAL:
			var next: Vector2i = p+d
			if not visited.has(next) and not locked.has(next) and bp.is_walkable(next.x,next.y):
				visited[next]=true
				q.append(next)
	_check(visited.has(cell),"cache is reachable without bypassing a card lock")

func _verify_runtime(live_specs: Array[Dictionary]) -> void:
	for entry in live_specs:
		if entry.is_empty():
			_check(false,"found actual natural floor examples for both calibers")
			return
	var game: Node = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var audio := root.get_node("AudioManager")
	for dir_name in ["ambient","sfx","footsteps"]:
		var dir_path := "res://assets/audio/" + str(dir_name)
		for file in DirAccess.get_files_at(dir_path):
			if file.ends_with(".wav"): audio._sfx_cache[dir_path+"/"+file]=null
	var state := root.get_node("GameState")
	var player := game.get_node("Player") as CharacterBody3D
	for spec in live_specs:
		game._on_start_new_game(spec.seed,spec.floor)
		if DisplayServer.get_name()!="headless": Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		await physics_frame
		await physics_frame
		var builder: Node3D=game._current_scene
		var cache: Interactable
		for node in builder.get_children():
			if node is Interactable and node.kind=="pickup" and node.data.get("reserve_cache",false):
				cache=node
				break
		_check(cache != null and cache.data.item_id==spec.cache.item_id,"normal Main floor instantiates the planned reserve pickup")
		if not cache: continue
		builder.reveal_room(cache.data.room_id)
		var holder: Node3D=cache.data.visual_holder
		var floor_ray:=PhysicsRayQueryParameters3D.create(holder.global_position+Vector3.UP*.22,holder.global_position-Vector3.UP*.15,1)
		var floor_hit:=builder.get_world_3d().direct_space_state.intersect_ray(floor_ray)
		_check(holder.get_meta("mount")=="floor" and not floor_hit.is_empty()
			and absf(floor_hit.position.y-holder.global_position.y)<.014,"cache's real model and pickup are on the solid floor")
		var from:Vector3=spec.cache.cache_approach
		var nav_map: RID = builder.nav_region.get_navigation_map()
		var nav_end := Vector3.INF
		for i in range(24):
			await physics_frame
			await process_frame
			if NavigationServer3D.map_get_iteration_id(nav_map)==0:
				continue
			var nav:=NavigationServer3D.map_get_path(nav_map,builder.spawn_position,from,true)
			if nav.size()>=2:
				nav_end=nav[-1]
			if Vector2(nav_end.x-from.x,nav_end.z-from.z).length()<.38:
				break
		_check(Vector2(nav_end.x-from.x,nav_end.z-from.z).length()<.38,
			"baked navigation reaches the cache approach (%s %s to %s from %s)" % [builder.blueprint.theme_id,builder.blueprint.floor_number,nav_end,from])
		player.global_position = from+Vector3.UP*.02
		player.velocity = Vector3.ZERO
		for i in 4:
			await physics_frame
			await process_frame
		var closest: Node = player.get("_nearest_interactable")
		var title: String = closest.get_prompt() if is_instance_valid(closest) else "none"
		_check(closest==cache,"approach selects cache as closest E target instead of %s" % title)
		var before: int=state.get_item_count(cache.data.item_id)
		var id: String=cache.data.item_id
		var expected: int=cache.data.count
		var input:=InputEventKey.new()
		input.keycode=KEY_E
		input.physical_keycode=KEY_E
		input.pressed=true
		Input.parse_input_event(input)
		Input.flush_buffered_events()
		await physics_frame
		await process_frame
		await physics_frame
		var release:=input.duplicate() as InputEventKey
		release.pressed=false
		Input.parse_input_event(release)
		Input.flush_buffered_events()
		_check(state.get_item_count(id)==before+expected,"physical E pickup increments the correct ammo reserve")
	game.queue_free()
	await process_frame
