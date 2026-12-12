extends SceneTree
## Real Main/FloorBuilder, not copied logic. No save file or remote access.
const SUPPORT := preload("res://src/rendering/PlacementSurfaces.gd")
var game
var state
var player: Node3D
var checks := 0
var failures := 0
var loot_checked := 0
var sinks_checked := 0
var walls_checked := 0
var stations_checked := 0
var float_samples := 0
var proof := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 15:
			printerr("PLACEMENT: ",msg)

func _world_bounds(n: Node3D) -> AABB:
	return n.global_transform * SUPPORT.visual_bounds(n)

func _run() -> void:
	proof=OS.get_environment("DISINFEST_PLACEMENT_CAPTURE")
	if not proof.is_empty():
		DirAccess.make_dir_recursive_absolute(proof)
	game=load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._on_start_new_game(2317701, 5)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	state=root.get_node("GameState")
	player=game.get_node("Player")
	for spec in [[5,"SAFE_FLOOR"],[1,"OFFICE"],[2,"OFFICE"],[3,"OFFICE"],
			[4,"ARCHIVE"],[6,"DATACENTER"],[7,"POOL"],[9,"SUBMERGED"],[10,"BOSS_FLOOR"]]:
		game._load_floor(spec[0],spec[1])
		await physics_frame
		await process_frame
		var floor_node = game._current_scene
		for room in floor_node.blueprint.rooms:
			floor_node.reveal_room(room.id)
		await _audit_floor(floor_node)
	_check(loot_checked > 20 and sinks_checked >= 2 and walls_checked >= 1 and stations_checked >= 4,
		"enough representatives exercised pickups, wet fixtures, true wall mounting and terminals")
	_check(float_samples > 0, "submerged level retained its intended floating surfaces")
	print("PLACEMENT SURFACES: %d/%d; %d grounded pickups, %d vanities, %d wall mounts, %d supported terminals, %d deliberate floaters"
		% [checks-failures,checks,loot_checked,sinks_checked,walls_checked,stations_checked,float_samples])
	game.queue_free()
	var audio := root.get_node_or_null("AudioManager")
	if is_instance_valid(audio):
		for child in audio.get_children():
			if child.has_method("stop"):
				child.stop()
	await process_frame
	if is_instance_valid(audio):
		audio.queue_free()
	await create_timer(.25,true).timeout
	quit(0 if failures==0 else 1)

func _audit_floor(floor_node) -> void:
	var loot_to_try: Interactable
	var look_for_loot: Interactable
	var look_for_sink: Node3D
	var bp: FloorBlueprint=floor_node.blueprint
	for child in floor_node.get_children():
		if child is Interactable and child.kind=="pickup":
			var holder := child.data.get("visual_holder") as Node3D
			var visual := holder.get_child(0) as Node3D
			var b := _world_bounds(visual)
			_check(b.has_surface() and absf(b.position.y-holder.global_position.y-.001)<.012,
				"visible base rests at the same plane (%s at %s vs %s)" % [child.data.item_id,b.position.y,holder.position.y])
			if holder.get_meta("mount")=="floor":
				_check(absf(holder.position.y-SUPPORT.floor_top(bp,holder.position))<.01,"ordinary pickup rests directly on the correct floor level")
			loot_checked+=1
			if child.data.item_id=="bandage" and bp.theme_id=="SAFE_FLOOR":
				loot_to_try=child
			if bp.theme_id=="SAFE_FLOOR" and child.data.item_id=="ration":
				look_for_loot=child
		if child.has_meta("support_height") and child is Node3D:
			var ground := float(child.get_meta("support_height"))
			_check(absf(_world_bounds(child).position.y-ground)<.021,
				"device really contacts its support plane %s: %.3f instead of %.3f" % [child.name,_world_bounds(child).position.y,ground])
			if String(child.name).begins_with("Detail_"):
				stations_checked+=1
		if String(child.name).begins_with("OpenAsset_restroom_sink"):
			sinks_checked+=1
			var soap := child.get_node_or_null("CounterSoapDispenser") as Node3D
			_check(soap != null,"every installed sink has soap")
			if soap:
				_check(absf(soap.position.y-float(soap.get_meta("counter_height")))<.004,"soap bottom sits on measured sink counter")
				_check(absf(SUPPORT.visual_bounds(soap).position.y)<.004,"no fictional gap between bottle base and ceramic")
			if child.get_meta("fixture_support")=="wall":
				var at: Vector3 = child.get_meta("wall_support")
				var out: Vector3 = child.global_basis.z.normalized()
				var y := 1.56
				var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,y,at.z)+out*.072,Vector3(at.x,y,at.z)-out*.18,1)
				# Ground and furniture hulls have no physical contact outside the
				# actual wall; the wall node is the expected ray target.
				var hit: Dictionary = floor_node.get_world_3d().direct_space_state.intersect_ray(ray)
				_check(not hit.is_empty() and hit.collider.name=="FloorWallCol","mirror backing faces a real wall, not a doorway")
				var mirror := child.find_child("HW_Mirror",true,false) as MeshInstance3D
				var rail := child.get_node_or_null("MirrorWallRail") as MeshInstance3D
				_check(mirror!=null and rail!=null and (_world_bounds(mirror).get_center()-at).dot(out)>.082,
					"mirror stays entirely in front of tiled wainscot, physically supported by the rail")
				walls_checked+=1
				if look_for_sink==null:
					look_for_sink=child
			else:
				_check(child.has_node("CounterBackboard"),"freestanding basin has a countertop-supported mirror backboard")
	if is_instance_valid(floor_node.submerged_field):
		var water = floor_node.submerged_field
		for entry in water.floats:
			float_samples+=1
			_check(water.wet_column(entry.prop.position) and not entry.prop.has_meta("support_height"),"intentional water drift was not subjected to dry placement")
	if not proof.is_empty():
		if look_for_sink!=null:
			var at := look_for_sink.global_position
			var normal := look_for_sink.global_basis.z.normalized()
			await _save("washbasin",at+normal*2.65+look_for_sink.global_basis.x*.49+Vector3.UP*1.65,at+Vector3.UP*1.16)
		if look_for_loot:
			var at := look_for_loot.global_position
			await _save("grounded-loot",at+Vector3(.95,1.57,1.24),at-Vector3.UP*.12)
	if loot_to_try != null:
		var count_before: int = state.get_item_count("bandage")
		player.global_position=loot_to_try.global_position + Vector3(0,.04,.38)
		await physics_frame
		await process_frame
		await physics_frame
		var e := InputEventAction.new()
		e.action="interact"
		e.pressed=true
		game._unhandled_input(e)
		await process_frame
		_check(state.get_item_count("bandage")>count_before,"grounded pickup still awards from actual main E route")

func _save(key: String, from: Vector3, to: Vector3) -> void:
	var path := proof.path_join(key+".png")
	if FileAccess.file_exists(path):
		return
	var lens:=Camera3D.new()
	game.add_child(lens)
	lens.position=from
	lens.look_at(to)
	lens.fov=56.0
	lens.make_current()
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(path)==OK,"captured " + key)
	lens.clear_current()
	lens.queue_free()
	game.get_node("CameraRig").get_camera().make_current()
	await process_frame
