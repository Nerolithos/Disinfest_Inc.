extends SceneTree
## Verifies the scenic model through the real archive pickup and avatar rig.
## No damage, ammo change, save file, or change to the game's controls.
const Props = preload("res://src/items/ArmouryProps.gd")
var checks := 0
var failed := 0
var captures := ""

func _initialize() -> void: run.call_deferred()
func expect(value: bool, label: String) -> void:
	checks += 1
	if not value: failed += 1; printerr("FAIL ", label)
func wait_for(count: int) -> void:
	for i in count: await physics_frame
func shape_info(prop: Node3D) -> Dictionary:
	var aabb := AABB()
	var first := true
	var textured := false
	var triangles := 0
	for raw in prop.find_children("*","MeshInstance3D",true,false):
		var mi := raw as MeshInstance3D
		var bounds := prop.global_transform.affine_inverse()*mi.global_transform*mi.get_aabb()
		aabb = bounds if first else aabb.merge(bounds)
		first = false
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as BaseMaterial3D
			textured = textured or (mat!=null and mat.albedo_texture!=null and mat.normal_texture!=null)
			var buffers := mi.mesh.surface_get_arrays(i)
			var ix = buffers[Mesh.ARRAY_INDEX]
			triangles += int((buffers[Mesh.ARRAY_VERTEX].size() if ix==null or ix.is_empty() else ix.size())/3.0)
	return {"box":aabb,"textured":textured,"triangles":triangles}

func _key(down:bool) -> void:
	var e:=InputEventKey.new();e.keycode=KEY_E;e.physical_keycode=KEY_E;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func photo(label:String,parent:Node3D,prop:Node3D,as_detail:=false) -> void:
	if captures.is_empty() or DisplayServer.get_name()=="headless": return
	var cam:=Camera3D.new();cam.fov=45.0 if as_detail else 51.0;cam.near=.025
	parent.add_child(cam)
	var b:=prop.global_basis.orthonormalized()
	var target:=prop.to_global(Vector3(0,.028,.057))
	cam.global_position=target+b.x*(.39 if as_detail else .79)+Vector3.UP*.16+b.z*.060
	cam.look_at(target);cam.make_current()
	var light:=OmniLight3D.new();light.light_energy=.62 if as_detail else .46
	light.omni_range=2.80;light.light_color=Color("#f8ead4");cam.add_child(light)
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	print("REVOLVER SCREEN ",label," ",root.get_texture().get_image().save_png(captures.path_join(label+".png")))
	cam.queue_free()

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--revolver-photos=/tmp/"):
			captures=a.trim_prefix("--revolver-photos=")
			DirAccess.make_dir_recursive_absolute(captures)
	var audio:=root.get_node("AudioManager")
	for folder in ["ambient","sfx","footsteps"]:
		var path:="res://assets/audio/"+str(folder)
		for f in DirAccess.get_files_at(path):
			if f.ends_with(".wav"):audio._sfx_cache[path+"/"+f]=null
	var game:=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate() as Node3D
	root.add_child(game);current_scene=game
	await wait_for(3)
	game._on_start_new_game(62307,6)
	await wait_for(7)
	var state:=root.get_node("GameState")
	var p:=game.get_node("Player") as CharacterBody3D
	var cam:=game.get_node("CameraRig") as CameraRig
	var stock:Node3D
	for node in get_nodes_in_group("interactables"):
		if node.kind=="pickup" and node.data.get("item_id")=="revolver" and node.data.get("display_support",false):
			stock=node;break
	expect(is_instance_valid(stock),"new textured revolver available as an actual rack pickup")
	if not is_instance_valid(stock):quit(2);return
	var holder:Node3D=stock.data.visual_holder
	var visual:Node3D=holder.find_child("WardenDisplay",true,false)
	expect(is_instance_valid(visual),"rack instance uses the same visual factory")
	for e in get_nodes_in_group("enemies"):e.set_physics_process(false)
	var facing:=Basis(Vector3.UP,float(stock.data.get("display_yaw",0.0)))
	p.global_position=Vector3(stock.global_position.x,.08,stock.global_position.z)+facing.z*.79
	p.velocity=Vector3.ZERO
	cam.yaw=atan2(facing.z.x,facing.z.z);cam.set_mode(1,true)
	await wait_for(5)
	_key(true);await wait_for(2);_key(false);await wait_for(3)
	expect(state.get_sidearm_id()=="revolver","normal E replaces the carried sidearm")
	p.call("select_hotbar_slot",1)
	p.call("update_equipped_visuals")
	await wait_for(14)
	if not captures.is_empty():
		p.set_physics_process(false)
		game.get_node("GameUI").visible=false
	var held:=p.get("_revolver_node") as Node3D
	var info:=shape_info(held)
	var grip:Vector3=Props.pose_points("revolver").right
	var front:Vector3=Props.pose_points("revolver").front
	var b:AABB=info.box
	expect(held.visible and info.textured and info.triangles==1982,"held model has the imported color and normal textures with the expected geometry")
	expect(absf(b.end.z-front.z)<.005 and grip.y>b.position.y and grip.y<b.end.y and absf(front.x)<.002,
		"mesh fits the original hand and virtual visual cue points")
	expect(held.find_children("*","AnimationPlayer",true,false).is_empty() and held.find_children("*","Skeleton3D",true,false).is_empty(),
		"imported piece is exterior artwork only")
	await photo("revolver-held-close",game,held)
	if not captures.is_empty():
		var fresh:=Props.model("revolver")
		game.add_child(fresh)
		fresh.global_position=p.global_position+Vector3(-2.06,1.32,.02)
		await photo("revolver-detail",game,fresh,true)
		fresh.queue_free()
	print("REVOLVER APPEARANCE ",checks-failed,"/",checks," ",info.triangles," triangles")
	game.queue_free();await process_frame
	quit(1 if failed else 0)
