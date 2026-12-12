extends SceneTree
## Real F5 entry and WASD/E/Space/C events; waits for native physics. Positions
## only stage the distinct key/exit test phases. QA autosave is isolated.
const ENTRY:="res://scenes/Main.tscn"
var app
var player
var gs
var checks:=0
var errors:=0
var capture_dir:=""
const KEYS:={"interact":KEY_E,"move_forward":KEY_W,"dodge":KEY_SPACE,"crouch":KEY_C}
func _initialize() -> void: run.call_deferred()
func check(value:bool,message:String) -> void:
	checks+=1
	if not value:errors+=1;printerr("FAIL ",message)
func frame(count:int) -> void:
	for i in range(count):await physics_frame
func input(name:String, held:bool) -> void:
	var k:=InputEventKey.new()
	k.keycode=KEYS[name];k.physical_keycode=KEYS[name];k.pressed=held
	Input.parse_input_event(k);Input.flush_buffered_events()
func press(name:String, frames:int=2) -> void:
	input(name,true)
	await frame(frames)
	input(name,false)
	await frame(2)
func face(direction:Vector3) -> void:
	var a:=atan2(-direction.x,-direction.z)
	var rig=app._camera_rig
	rig.yaw=a;rig.iso_yaw=a;rig.pitch=-.03;rig.set_mode(1,true)
func climb_to(at:Vector3, max_frames:int=230) -> bool:
	face(at-player.global_position)
	input("move_forward",true)
	var done:=false
	for i in range(max_frames):
		await physics_frame
		if not is_instance_valid(player):break
		var p:Vector3=player.global_position
		if Vector2(at.x-p.x,at.z-p.z).length()<.19:
			done=true
			break
	input("move_forward",false)
	await frame(2)
	return done
func photo(name:String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	for i in range(5):await process_frame
	await RenderingServer.frame_post_draw
	print("FLOOD SCREEN ",root.get_texture().get_image().save_png(capture_dir.path_join(name+".png")))
func setup_profile() -> bool:
	var current_name:=str(ProjectSettings.get_setting("application/config/name"))
	var name:=current_name if current_name.begins_with("QA Submerged ") else "QA Submerged %d"%OS.get_process_id()
	ProjectSettings.set_setting("application/config/name",name)
	var path:=ProjectSettings.globalize_path("user://")
	return path.contains(name) and DirAccess.make_dir_recursive_absolute(path)==OK
func run() -> void:
	if not setup_profile():printerr("Could not isolate test autosave");quit(2);return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--flood-dir=/tmp/"):
			capture_dir=arg.trim_prefix("--flood-dir=")
			DirAccess.make_dir_recursive_absolute(capture_dir)
	gs=root.get_node("GameState")
	# This fixture verifies physical and rendered behavior, not the audio backend.
	# Suppressing test-only audio avoids dummy driver playback refs at process exit.
	var audio:=root.get_node("AudioManager")
	for folder in ["ambient","sfx","footsteps"]:
		var dir:="res://assets/audio/"+str(folder)
		for file_name in DirAccess.get_files_at(dir):
			if file_name.ends_with(".wav"):audio._sfx_cache[dir+"/"+file_name]=null
	var version:String=gs.GENERATOR_VERSION
	var eligible:=0
	var flooded:=0
	var without_arrival:=0
	var gates_fail:=0
	var natural_example:=""
	var stairs=load("res://src/world/PhysicalStairwell.gd")
	var generator=load("res://src/pcg/FloorGenerator.gd")
	for seed_value in range(77601,77619):
		for n in range(3,25):
			var sample:FloorBlueprint=generator.generate_floor(seed_value,n,version)
			if n%5==0:
				if sample.theme_id=="SUBMERGED":gates_fail+=1
				continue
			eligible+=1
			if sample.theme_id!="SUBMERGED":continue
			flooded+=1
			if natural_example.is_empty():natural_example="%d/%dF"%[seed_value,n]
			var again:FloorBlueprint=generator.generate_floor(seed_value,n,version)
			if again.theme_id!=sample.theme_id or again.cells!=sample.cells or not sample.verification.key_order_valid:
				gates_fail+=1
			var ex:Dictionary=stairs.find_opening(sample,sample.get_room_at(sample.exit_cell.x,sample.exit_cell.y),sample.exit_cell)
			var en:Dictionary=stairs.find_opening(sample,sample.get_room_at(sample.spawn_cell.x,sample.spawn_cell.y),sample.spawn_cell,ex.get("wall",stairs.NO_CELL),false,stairs.footprint(sample,ex))
			if en.is_empty():without_arrival+=1
	check(flooded>=3 and flooded<ceili(float(eligible)*.25),"whole floor occurs occasionally")
	check(gates_fail==0,"stable generation, key gates, reserved five/ten floors")
	check(without_arrival==0,"generated submerged floors can keep the entrance dry")
	print("FLOOD PCG eligible=",eligible," rare=",flooded," missing intake=",without_arrival," natural example=",natural_example)
	app=load(ENTRY).instantiate();root.add_child(app);current_scene=app
	await frame(3)
	var demo:Button
	for item in app._ui._title_panel.find_children("*","Button",true,false):
		if String(item.text).contains("09F 淹水层试玩"):
			demo=item;break
	check(is_instance_valid(demo),"title menu exposes 09F natural flood demo")
	if is_instance_valid(demo):
		demo.pressed.emit()
		await frame(4)
		check(gs.current_floor==9 and gs.global_seed==77620 and app._current_blueprint.theme_id=="SUBMERGED" and not paused,"title button enters the natural 09F flooded floor")
	app._on_start_new_game(77603,0)
	# Exercise the arrival branch used when a prior floor was actually climbed.
	app._load_floor(3,"SUBMERGED",false,true)
	await frame(4)
	player=app._player
	var floor_scene=app._current_scene
	var wet=floor_scene.submerged_field
	var swimmer=player.swim_controller
	var gate=floor_scene.arrival_stair
	check(is_instance_valid(gate) and not gate.door_open and not swimmer.swimming and swimmer.air==20.0,"closed real intake with dry spawn")
	if not is_instance_valid(gate):
		quit(1);return
	face(-gate.global_basis.z)
	await frame(3)
	check(wet.wash_count==0 and not is_instance_valid(wet.wave),"loading an arrival landing does not prematurely surge")
	await photo("01_closed_airlock")
	await press("interact")
	await frame(12)
	check(wet.wash_count==1 and is_instance_valid(wet.wave),"real E triggers one visible pressure surge")
	await photo("02_door_surge")
	await frame(27)
	check(gate.door_open,"arrival fire door opens physically")
	var inner:Vector3=gate.to_global(Vector3(0,0,-2.1))
	check(await climb_to(inner,125),"held W passes the real bulkhead")
	await frame(5)
	check(swimmer.swimming and swimmer.submerged and swimmer.air<20.0,"water switches to swimming and counts down oxygen")
	check(wet.air_hud.visible,"oxygen shown only when relevant")
	var motion=player._standard_motion
	var rig:Skeleton3D=player._skeleton
	check(motion!=null and motion._state=="Swim","water switches the real rig to its swim animation")
	check(motion!=null and motion._item=="" and player.get_equipped_item_id()=="crowbar" and not player._crowbar_node.visible,"stows held visuals but retains equipment")
	var arm_l:=rig.find_bone("J_Bip_L_UpperArm")
	var arm_r:=rig.find_bone("J_Bip_R_UpperArm")
	var from_l:=rig.get_bone_pose_rotation(arm_l)
	var from_r:=rig.get_bone_pose_rotation(arm_r)
	var changed_l:=false
	var changed_r:=false
	input("move_forward",true)
	for i in range(25):
		await physics_frame
		changed_l = changed_l or absf(from_l.dot(rig.get_bone_pose_rotation(arm_l)))<.997
		changed_r = changed_r or absf(from_r.dot(rig.get_bone_pose_rotation(arm_r)))<.997
	check(changed_l and changed_r,"both upper arm joints articulate during real swim input")
	if not capture_dir.is_empty() and DisplayServer.get_name()!="headless":
		await photo("03_underwater")
		await frame(16)
		await photo("03b_swim_stroke")
	input("move_forward",false)
	await frame(3)
	var low:float=player.global_position.y
	await press("dodge",92)
	check(player.global_position.y>low+.68 and not player.is_dodging and not swimmer.submerged,"holding Space rises and surfaces instead of dodging")
	await frame(25)
	check(swimmer.air>=19.5,"air restored when mouth clears water")
	await photo("04_surface")
	await press("crouch",61)
	check(swimmer.submerged and player.global_position.y<.43,"C dives without toggling the dry crouch")
	var hp:float=gs.hp
	swimmer.air=.20
	await frame(74)
	check(swimmer.air==0.0 and gs.hp<hp and not player.is_dead,"lack of air damages health without instant death")
	await press("dodge",105)
	check(swimmer.air>0.0 and not swimmer.submerged,"surfacing interrupts suffocation")
	var moving:int=0
	var float_starts:Array[Vector3]=[]
	for entry:Dictionary in wet.floats:
		float_starts.append(entry.prop.position)
	await frame(35)
	for i in range(wet.floats.size()):
		if wet.floats[i].prop.position.distance_to(float_starts[i])>.015:moving+=1
	check(moving>0,"some real furniture drifts")
	var bb:FloorBlueprint=floor_scene.blueprint
	var low_cell:=Vector2i(-1,-1)
	for z in bb.grid_h:
		for x in bb.grid_w:
			if not wet.is_low_tile(Vector2i(x,z)):continue
			low_cell=Vector2i(x,z);break
		if low_cell.x>=0:break
	check(low_cell.x>=0,"waterlogged low-ceiling connector generated")
	if low_cell.x>=0:
		player.global_position=bb.cell_to_world(low_cell,.08)
		player.velocity=Vector3.ZERO
		await frame(4)
		await press("dodge",105)
		check(swimmer.submerged and player.global_position.y<.87,"physical corridor roof requires another high room to breathe")
	var key_item:Node3D
	for node in get_nodes_in_group("interactables"):
		if node.kind=="pickup" and str(node.data.get("category",""))=="key":
			key_item=node;break
	check(is_instance_valid(key_item),"physical door key present")
	if is_instance_valid(key_item):
		player.global_position=key_item.global_position+Vector3(0,-key_item.global_position.y+.08,.39)
		player.velocity=Vector3.ZERO
		await frame(4)
		await press("interact")
	check(gs.has_key(floor_scene._exit_key_id),"E collects the existing keycard while swimming")
	var exit=floor_scene.stairwell
	player.global_position=exit.to_global(Vector3(0,.12,-.72))
	player.velocity=Vector3.ZERO
	face(exit.global_basis.z)
	await frame(3)
	await press("interact")
	await frame(37)
	check(exit.door_open,"key unlocks real submerged-floor egress")
	face(exit.global_basis.z)
	input("move_forward",true)
	var climbed:=0.0
	for i in range(330):
		await physics_frame
		if gs.current_floor==4:break
		climbed=maxf(climbed,player.global_position.y)
	input("move_forward",false)
	check(gs.current_floor==4 and climbed>2.54,"held W climbs to the dry upper landing and advances")
	app._load_floor(4,"POOL")
	await frame(3)
	check(player.swim_controller==null and app._current_scene.submerged_field==null and player.motion_mode==CharacterBody3D.MOTION_MODE_GROUNDED,"ordinary shallow pool keeps previous movement and no oxygen system")
	check(player._crowbar_node.visible,"dry floors restore held equipment visuals")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.SAVE_PATH))
	print("FLOOD RUNTIME ",checks-errors,"/",checks)
	app.queue_free()
	for child in audio.get_children():
		if child.has_method("stop"):child.stop()
	await process_frame
	audio.queue_free()
	await process_frame
	await create_timer(.25,true).timeout
	quit(1 if errors else 0)
