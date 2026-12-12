extends SceneTree
## Dedicated ARCHIVE regression: the real main scene, physical doorway, visual
## shelf contact, and real E events. Does not use or write a save slot.
const IDS:=["ammo_9mm","ammo_rifle","ammo_shotgun","revolver","katana","shotgun"]
const DIRECTIONS:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
var game
var player
var state
var total:=0
var failures:=0
var screenshots:=""
func _initialize()->void:run.call_deferred()
func check(ok:bool,what:String)->void:
	total+=1
	if not ok:failures+=1;printerr("FAIL ",what)
func frames(n:int)->void:
	for i in n:await physics_frame
func tap(code:int,down:bool)->void:
	var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=down
	Input.parse_input_event(event);Input.flush_buffered_events()
func room(bp:FloorBlueprint)->Dictionary:
	for r in bp.rooms:
		if r.has("armoury"):return r
	return {}
func cells_reachable(bp:FloorBlueprint)->Dictionary:
	var blocked:Dictionary={}
	for edge in bp.doors:
		if not str(edge.get("locked_key_id","")).is_empty():blocked[edge.cell]=true
	var seen:Dictionary={bp.spawn_cell:true}
	var q:Array[Vector2i]=[bp.spawn_cell]
	var i:=0
	while i<q.size():
		var p:=q[i];i+=1
		for d:Vector2i in DIRECTIONS:
			var next:=p+d
			if seen.has(next) or blocked.has(next) or not bp.is_walkable(next.x,next.y):continue
			q.append(next);seen[next]=true
	return seen
func entrance(bp:FloorBlueprint,r:Dictionary)->Array[Vector3]:
	var reachable:=cells_reachable(bp)
	var rect:Rect2i=r.rect
	var choice:Array[Vector3]=[]
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var inside:=Vector2i(x,y)
			for dir:Vector2i in DIRECTIONS:
				var outside:=inside+dir
				if rect.has_point(outside) or not reachable.has(outside):continue
				choice=[bp.cell_to_world(outside,.08),bp.cell_to_world(inside,.08)]
				break
			if not choice.is_empty():break
		if not choice.is_empty():break
	return choice
func png(name:String)->void:
	if screenshots.is_empty() or DisplayServer.get_name()=="headless":return
	for i in 7:await process_frame
	await RenderingServer.frame_post_draw
	print("ARMOURY_SCREEN ",root.get_texture().get_image().save_png(screenshots.path_join(name+".png")))
func run()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--armoury-dir=/tmp/"):
			screenshots=a.trim_prefix("--armoury-dir=");DirAccess.make_dir_recursive_absolute(screenshots)
	var audio:=root.get_node("AudioManager")
	for dir_name in ["ambient","sfx","footsteps"]:
		var dir_path:="res://assets/audio/"+str(dir_name)
		for f in DirAccess.get_files_at(dir_path):
			if f.ends_with(".wav"):audio._sfx_cache[dir_path+"/"+f]=null
	state=root.get_node("GameState")
	var generator=load("res://src/pcg/FloorGenerator.gd")
	var selected_seed:=-1
	var selected_floor:=-1
	var absent:=0
	var invalid:=0
	for sd in range(62306,62329):
		for n in [3,4,6,8,11]:
			var plan:FloorBlueprint=generator.generate_floor(sd,n,state.GENERATOR_VERSION,"ARCHIVE")
			var r:=room(plan)
			if r.is_empty():absent+=1;continue
			var items:Dictionary={}
			for item:Dictionary in plan.items:
				if item.get("display_support",false):items[item.item_id]=true
			var exactly_one:=0
			for cell in plan.rooms:
				if cell.has("armoury"):exactly_one+=1
			if exactly_one!=1 or items.size()!=IDS.size() or not plan.verification.bfs_ok or not plan.verification.key_order_valid or entrance(plan,r).is_empty():invalid+=1
			if selected_seed<0:
				var actual:FloorBlueprint=generator.generate_floor(sd,n,state.GENERATOR_VERSION)
				if actual.theme_id=="ARCHIVE":
					selected_seed=sd;selected_floor=n
	check(absent==0,"all tested archive seeds create a room")
	check(invalid==0,"single room, six items, good original routes and unlocked approach")
	check(selected_seed>0,"one demo floor is natural selection")
	print("ARMOURY_PCG samples=115 absent=",absent," invalid=",invalid," natural=",selected_seed,"/",selected_floor)
	if selected_seed<0 or selected_floor<0:quit(1);return
	game=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(game);current_scene=game
	await frames(3)
	game._on_start_new_game(selected_seed,selected_floor)
	await frames(4)
	player=game._player
	var bp:FloorBlueprint=game._current_blueprint
	var marked:=room(bp)
	check(bp.theme_id=="ARCHIVE" and not marked.is_empty(),"main entry builds the natural archive room")
	if marked.is_empty():quit(1);return
	var depot=game._current_scene.find_child("ArchiveEquipmentRoom",true,false)
	check(is_instance_valid(depot) and depot.get_node_or_null("CaseFootprint") is StaticBody3D,"actual collision-backed display rack")
	var puts:=entrance(bp,marked)
	check(puts.size()==2,"optional room connects to reachable corridor before key gate")
	if puts.size()!=2:quit(1);return
	for e in get_nodes_in_group("enemies"):e.set_physics_process(false)
	player.global_position=puts[0];player.velocity=Vector3.ZERO
	var aim:=puts[1]-puts[0]
	game._camera_rig.yaw=atan2(-aim.x,-aim.z);game._camera_rig.set_mode(1,true)
	await frames(4)
	tap(KEY_W,true)
	var crossed:=false
	for i in 135:
		await physics_frame
		var t:=bp.world_to_cell(player.global_position)
		if bp.get_room_at(t.x,t.y)==int(marked.id):crossed=true;break
	tap(KEY_W,false)
	await frames(4)
	check(crossed,"real held W walks through the original doorway")
	var keys:=0
	for it in bp.items:
		if it.category=="key":keys+=1
	check(keys>0 and is_instance_valid(game._current_scene.stairwell),"original key and real exit stairs still exist")
	var target:Dictionary=marked.armoury
	var frame:=Basis(Vector3.UP,target.yaw)
	var all:Dictionary={}
	for it in get_nodes_in_group("interactables"):
		if it.kind=="pickup" and it.data.get("display_support",false):
			all[it.data.item_id]=it
	check(all.size()==IDS.size(),"real E-interactable stock is supported by rack")
	if not screenshots.is_empty() and DisplayServer.get_name()!="headless":
		var camera:=Camera3D.new()
		game.add_child(camera)
		camera.global_position=target.at+frame*Vector3(.2,2.35,4.50)
		camera.fov=61.0
		camera.look_at(target.at+Vector3.UP*1.36)
		camera.make_current()
		player.global_position=target.aisle+frame*Vector3(1.93,.05,.31)
		game._ui.hide_dialogue()
		await png("archive_armoury_room")
		game._camera_rig.get_camera().make_current()
		camera.queue_free()
	for id in IDS:
		if not all.has(id):continue
		var pickup:Node3D=all[id]
		var at:=pickup.global_position
		var loot:Node3D=pickup.data.visual_holder
		check(loot.get_meta("mount","")=="display_rack" and absf(loot.global_position.y-1.04)<.012,"known shelf support for "+id)
		player.global_position=Vector3(at.x,.08,at.z)+frame*Vector3(0,0,.84)
		player.velocity=Vector3.ZERO
		await frames(5)
		tap(KEY_E,true);await frames(2);tap(KEY_E,false);await frames(2)
		check(pickup._used,"E picks up "+id+" from in front")
	check(state.hotbar_ids[0]=="katana" and state.get_sidearm_id()=="revolver" and state.get_heavy_weapon_id()=="shotgun","each new weapon occupies its matching gear family")
	print("ARCHIVE_ARMOURY ",total-failures,"/",total)
	game.queue_free();await process_frame
	quit(1 if failures else 0)
