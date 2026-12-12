extends SceneTree
## Real Main-scene key barrier, not the doors inside the stairwell.
## Usage: godot --headless --fixed-fps 60 -s res://tests/fire_exit_pair_test.gd
## Alternate Metal evidence: -- --fireproof=/tmp/<dir>

const PORTAL := preload("res://src/world/FireDoorArt.gd")
const CASES := [[770100,1,"OFFICE"],[77603,3,"SUBMERGED"],[532810,11,"SURREAL"],
	[123436,12,"COMMERCIAL"],[319808,6,"DATACENTER"],[770107,1,"OFFICE"],
	[232864,21,"GREENHOUSE"],[235775,22,"OFFICE"]]
var game
var player
var state
var checks := 0
var failures := 0
var proof := ""
var rays := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, desc: String) -> void:
	checks += 1
	if value:
		return
	failures += 1
	if failures < 30:
		printerr("FIRE ACCESS: ",desc)

func _frames(count: int) -> void:
	for _n in count:
		await physics_frame

func _press(key: Key, count: int) -> void:
	for active in [true,false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = active
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await _frames(count if active else 3)

func _face(inward: Vector3) -> void:
	game._camera_rig.yaw = atan2(-inward.x,-inward.z)
	game._camera_rig.iso_yaw = game._camera_rig.yaw
	game._camera_rig.pitch = -.05
	game._camera_rig.set_mode(1,true)

func _reachable(bp: FloorBlueprint, plan: Dictionary, sealed: bool) -> Dictionary:
	# Block EDGES at the actual threshold, not the entire approach cell.
	var seen := {bp.spawn_cell:true}
	var queue: Array[Vector2i] = [bp.spawn_cell]
	var i := 0
	while i < queue.size():
		var p := queue[i]
		i += 1
		for delta: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
			var q := p+delta
			if not bp.is_walkable(q.x,q.y) or seen.has(q):
				continue
			if sealed and ((delta==plan.inward and p in plan.cells) or (-delta==plan.inward and q in plan.cells)):
				continue
			seen[q] = true
			queue.append(q)
	return seen

func _layout_audit() -> void:
	var doors := 0
	var wide := 0
	var bypass := 0
	var max_span := 0.
	for i in 160:
		var bp := FloorGenerator.generate_floor(174644+i*2911,i%24+1)
		for dr in bp.doors:
			if str(dr.locked_key_id).is_empty():
				continue
			doors += 1
			var plan := PORTAL.aperture(bp,dr)
			if plan.cells.size()>1:
				wide += 1
			max_span = maxf(max_span,plan.width)
			var closed := _reachable(bp,plan,true)
			var opened := _reachable(bp,plan,false)
			for item in bp.items:
				if item.category=="key":
					_check(closed.has(bp.world_to_cell(item.pos)),"key before full barrier "+str(bp.global_seed))
			_check(opened.has(bp.exit_cell),"exit after unlock "+str(bp.global_seed))
			if closed.has(bp.exit_cell):
				bypass+=1 # alternate entrances elsewhere in the generated room
			for tile: Vector2i in plan.cells:
				var q: Vector2i = tile + plan.inward
				_check(bp.get_room_at(q.x,q.y)==dr.room_a,"only the selected room's frontage")
	_check(doors>=100 and wide>=90,"real wide-portal sample")
	print("FIRE LAYOUT 160 seeds; keyed=",doors,", multi-tile=",wide,", widest=",max_span,", separate entrances=",bypass)

func _seal_audit(gate: Node3D, floor_scene, key: String) -> void:
	var top: float = load("res://src/world/SubmergedFloor.gd").CORRIDOR_CEILING if floor_scene.blueprint.theme_id=="SUBMERGED" else floor_scene.blueprint.ceiling_height
	var half: float = gate.span*.5
	var world := gate.get_world_3d().direct_space_state
	var x_positions := [-.003,0.,.003]
	for side: float in [-1.,1.]:
		for x: float in [half-.01,PORTAL.OUTER+.004,PORTAL.OUTER-.008,PORTAL.WIDTH+.012,
				PORTAL.WIDTH+.004,PORTAL.WIDTH-.003,.38]:
			x_positions.append(x*side)
	for i in 23:
		x_positions.append(lerpf(-half+.04,half-.04,i/22.))
	var leaks := []
	for x: float in x_positions:
		for y: float in [.01,.56,1.16,gate._height-.012,gate._height+.012,top-.012]:
			for dir: float in [-1.,1.]:
				var p: Vector3 = gate.frame.to_global(Vector3(x,y,dir*.36))
				var q: Vector3 = gate.frame.to_global(Vector3(x,y,-dir*.36))
				var hit := world.intersect_ray(PhysicsRayQueryParameters3D.create(p,q,1))
				rays += 1
				if hit.is_empty() or (hit.collider!=gate.frame and hit.collider not in gate.leaves):
					leaks.append(Vector3(x,y,dir))
	_check(leaks.is_empty(),"both faces, jambs, meeting stile, threshold and head: "+key+" "+str(leaks.slice(0,4)))
	_check(gate.leaves.size()==2 and gate.leaves[0]!=gate.leaves[1],"separate leaves")
	for suffix in ["Inner","Outer"]:
		var sign_node = gate.frame.get_node("ExitLegend"+suffix)
		_check(sign_node.text=="EXIT" and not sign_node.double_sided and sign_node.position.y<top,"readable "+suffix+" EXIT")
	_check(floor_scene.stairwell.has_node("FireDoorCollision") and not floor_scene.stairwell.door_open,"unchanged separate stair door")

func _photo(gate: Node3D, name: String, back:=false) -> void:
	if proof.is_empty():
		return
	var cam := Camera3D.new()
	game.add_child(cam)
	var from := Vector3(.20,1.45,3.65 if back else -3.65)
	cam.global_position = gate.frame.to_global(from)
	cam.look_at(gate.frame.to_global(Vector3(0,1.38,0)))
	cam.fov = 61.
	cam.near = .032
	cam.make_current()
	game._ui.hide()
	player.hide()
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(proof.path_join(name+".png"))==OK,name)
	player.show()
	game._ui.show()
	game._camera_rig.get_camera().make_current()
	cam.queue_free()
	await process_frame

func _case(spec: Array) -> void:
	var label := str(spec[2])
	state.global_seed = spec[0]
	game._load_floor(spec[1],label,false,true)
	var level = game._current_scene
	for room in level.blueprint.rooms:
		level.reveal_room(room.id)
	for enemy in level._runtime_enemies:
		enemy.set_physics_process(false)
	var gate = level.get_node_or_null("StairAccessFireDoor")
	_check(is_instance_valid(gate),"keyed floor "+label)
	if not is_instance_valid(gate):
		return
	var item
	var inter
	for it in get_nodes_in_group("interactables"):
		if not level.is_ancestor_of(it):
			continue
		if it.kind=="pickup" and it.data.get("item_id","")==level._exit_key_id:
			item = it
		if it.kind=="locked_door" and it.data.barrier==gate:
			inter = it
	_check(is_instance_valid(item) and is_instance_valid(inter),"generated key and gate")
	if not is_instance_valid(item) or not is_instance_valid(inter):
		return
	await _frames(9)
	_seal_audit(gate,level,label)
	var prefix := label if label!="OFFICE" or spec[0]==770100 else "OFFICE-"+str(spec[0])
	await _photo(gate,prefix+"-corridor")
	await _photo(gate,prefix+"-interior",true)
	var axis: Vector3 = gate.global_basis.z
	_face(axis)
	player.global_position = gate.frame.to_global(Vector3(0,.08,-.94))
	player.velocity = Vector3.ZERO
	await _frames(11)
	_check(player._nearest_interactable==inter,"correct E target "+label)
	await _press(KEY_E,2)
	await _frames(28)
	_check(inter.enabled and is_zero_approx(gate.travel) and not state.has_key(level._exit_key_id),"no credential: still closed "+label)
	game._ui.hide_dialogue()
	for x: float in [0.,-gate.span*.25,gate.span*.25]:
		player.global_position = gate.frame.to_global(Vector3(x,.09,-.96))
		player.velocity = Vector3.ZERO
		await _frames(8)
		await _press(KEY_W,31)
		_check(gate.frame.to_local(player.global_position).z<-.19,"held W blocked at x="+str(x)+" "+label)
	player.global_position = item.global_position
	player.global_position.y = .08
	player.global_position += Vector3(0,0,.36)
	player.velocity = Vector3.ZERO
	await _frames(9)
	await _press(KEY_E,2)
	_check(state.has_key(level._exit_key_id),"E picks up matching credential "+label)
	var entry_side := 1. if label=="COMMERCIAL" else -1.
	_face(-entry_side*axis)
	player.global_position = gate.frame.to_global(Vector3(0,.08,entry_side*.86))
	player.velocity = Vector3.ZERO
	await _frames(8)
	await _press(KEY_E,2)
	await _frames(8)
	_check(gate.travel>.1 and gate.travel<.91 and gate.leaves[0].rotation.y*gate.leaves[1].rotation.y<0.,"counter-rotating leaves "+label)
	await _frames(23)
	_check(not inter.enabled and gate.travel>.99 and state.current_floor==spec[1],"unlock stays on same floor "+label)
	for leaf in gate.leaves:
		_check(leaf.is_visible_in_tree() and leaf.collision_layer==1 and absf(absf(leaf.rotation.y)-PI*.5)<.001,"retained physical leaf "+label)
	await _photo(gate,prefix+"-open")
	await _press(KEY_W,41)
	var progress: Vector3 = gate.frame.to_local(player.global_position)
	_check(progress.z*entry_side<-.54,"W moves through opening "+label+" "+str(progress))
	print("FIRE WALK ",label," across portal z=",progress.z,", width=",gate.span)
	# The annex is outside the floor's navigation bake. Use the original room
	# cell as route origin, plus an independent trace directly across the sill.
	var nav: RID = level.nav_region.get_navigation_map()
	var bp: FloorBlueprint = level.blueprint
	var route := NavigationServer3D.map_get_path(nav,bp.cell_to_world(bp.spawn_cell),bp.cell_to_world(bp.exit_cell),true)
	_check(route.size()>1 and route[-1].distance_to(bp.cell_to_world(bp.exit_cell))<1.6,"baked floor navigation "+label)
	var center: Vector3 = gate.frame.global_position
	var cross := NavigationServer3D.map_get_path(nav,center-axis*1.7,center+axis*1.7,true)
	_check(cross.size()>1 and cross[-1].distance_to(center+axis*1.7)<.8,"baked local passage "+label+" / "+str(spec[0]))

func _run() -> void:
	var qa := str(ProjectSettings.get_setting("application/config/name"))
	if not (qa.begins_with("QA Stairwell ") or qa.begins_with("DISINFEST QA ")):
		qa = "QA Stairwell FireGate%d" % OS.get_process_id()
		ProjectSettings.set_setting("application/config/name",qa)
	var root_path := ProjectSettings.globalize_path("user://")
	if not root_path.contains(qa) or DirAccess.make_dir_recursive_absolute(root_path)!=OK:
		printerr("Cannot isolate save data")
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fireproof=/tmp/") and DisplayServer.get_name()!="headless":
			proof = arg.trim_prefix("--fireproof=")
			DirAccess.make_dir_recursive_absolute(proof)
	_layout_audit()
	game = load("res://scenes/Main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	state = root.get_node("GameState")
	player = game.get_node("Player")
	game._on_start_new_game(770100,1)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for spec in CASES:
		await _case(spec)
	print("FIRE EXIT PAIR %d/%d; %d bidirectional seal rays" % [checks-failures,checks,rays])
	game.queue_free()
	await process_frame
	var audio := root.get_node("AudioManager")
	for child in audio.get_children():
		if child.has_method("stop"):
			child.stop()
	await process_frame
	audio.queue_free()
	await process_frame
	await create_timer(.32,true).timeout
	quit(0 if failures==0 else 1)
