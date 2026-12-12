extends SceneTree
## Actual Main scene: test the real player under sustained input on every edge
## (including diagonal corners), and the normal exterior-to-lobby route.
## Optional Metal captures: DISINFEST_STREET_CAPTURE=/tmp/disinfest-city
const CITY = preload("res://src/world/CityBackdrop.gd")
var checks := 0
var failures := 0
var game: Node3D
var player
var camera
var lobby
var city
var capture_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _ok(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("STREET: ",description)

func _physics(n: int) -> void:
	for i in range(n):
		await physics_frame

func _aim(dir: Vector3) -> void:
	camera.yaw = atan2(-dir.x,-dir.z)

func _run_into(label: String, initial: Vector3, dir: Vector3, is_corner: bool) -> void:
	player.global_position=initial
	player.velocity=Vector3.ZERO
	_aim(dir)
	await _physics(5)
	Input.action_press("move_forward")
	if is_corner:
		root.get_node("GameState").stamina = 100.0
		Input.action_press("sprint")
	for i in range(76):
		# Motion still goes through actual held input. Reject any host-side
		# mouse movement while the native screenshot window has focus.
		_aim(dir)
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _physics(6)
	var result: Vector3 = player.global_position
	var lim: Rect2 = CITY.WALK_LIMITS
	var contact_x := true if absf(dir.x)<.001 else (result.x > lim.end.x-.48 if dir.x > 0 else result.x < lim.position.x+.48)
	var contact_z := true if absf(dir.z)<.001 else (result.z > lim.end.y-.48 if dir.z > 0 else result.z < lim.position.y+.48)
	_ok(contact_x and contact_z and result.distance_to(initial)>1.6, label + " reached the actual perimeter " + str(result))
	_ok(lim.has_point(Vector2(result.x,result.z)) and result.y>-.12 and player.is_on_floor(),
		label + " blocked under input without falling " + str(result))

func _capture(name: String, pos: Vector3, target: Vector3, fov: float) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":
		return
	var lens := Camera3D.new()
	game.add_child(lens)
	lens.fov=fov
	lens.far=360.0
	lens.position=pos
	lens.look_at(target)
	lens.make_current()
	await _physics(27) # Give real depth fog time to settle.
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	_ok(picture.save_png(capture_dir.path_join(name+".png"))==OK,"native frame " + name)
	lens.clear_current()
	lens.queue_free()
	camera.get_camera().make_current()
	await _physics(2)

func _run() -> void:
	capture_dir=OS.get_environment("DISINFEST_STREET_CAPTURE")
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	game=load("res://scenes/Main.tscn").instantiate() as Node3D
	root.add_child(game)
	await process_frame
	game._on_start_new_game(20261213,0)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _physics(9)
	player=game.get_node("Player")
	camera=game.get_node("CameraRig")
	lobby=game.get_node("WorldContainer").get_child(0)
	city=lobby.get_node_or_null("CityBackdrop")
	_ok(is_instance_valid(city) and city.building_count>=70,"the Main city uses multi-block optical depth")
	var shell: StaticBody3D = city.get_node("InvisibleContinuousPerimeter")
	var foundation: StaticBody3D = city.get_node("ContinuousStreetFoundation")
	_ok(shell.get_child_count()==4 and shell.find_children("*","MeshInstance3D",true,false).is_empty(),"only invisible overlapping collision shapes at edges")
	_ok(shell.collision_layer == CITY.PLAYER_BOUNDARY_MASK and (player.collision_mask & shell.collision_layer) != 0,
		"the real player collides with the private perimeter layer")
	var floor_hits := 0
	var lim: Rect2=CITY.WALK_LIMITS
	var world: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	for i in range(14):
		for j in range(13):
			var x:=lerpf(lim.position.x+.24,lim.end.x-.24,float(i)/13.0)
			var z:=lerpf(lim.position.y+.24,lim.end.y-.24,float(j)/12.0)
			var q:=PhysicsRayQueryParameters3D.create(Vector3(x,.12,z),Vector3(x,-.4,z),1)
			if not world.intersect_ray(q).is_empty():
				floor_hits+=1
	_ok(floor_hits==182 and foundation.get_child_count()==1,"all 182 sampled grounding points have physical support")
	# A weapon/camera query on world layer 1 never hits the invisible limit.
	var lens_ray:=PhysicsRayQueryParameters3D.create(Vector3(45.5,1.1,29.0),Vector3(48.0,1.1,29.0),1)
	_ok(world.intersect_ray(lens_ray).is_empty(),"camera and visibility paths are not blocked by the invisible wall")
	await _capture("city-from-spawn",Vector3(-9.2,1.65,33.0),Vector3(-4.2,18.0,0.0),65.0)
	await _capture("city-east",Vector3(19.6,1.58,28.5),Vector3(114.0,3.8,28.8),59.0)
	await _capture("city-west",Vector3(-39.0,1.57,28.7),Vector3(-121.0,3.9,30.1),59.0)
	camera.set_mode(0,true)
	await _run_into("east",Vector3(43.8,.04,29),Vector3.RIGHT,false)
	await _run_into("west",Vector3(-43.8,.04,29),Vector3.LEFT,false)
	await _run_into("north",Vector3(0,.04,-28.8),Vector3.FORWARD,false)
	await _run_into("south",Vector3(0,.04,54.8),Vector3.BACK,false)
	for x: float in [-1.0,1.0]:
		for z: float in [-1.0,1.0]:
			var center:=lim.get_center()
			var dd:=Vector3(x,0,z).normalized()
			var origin:=Vector3(center.x+x*(lim.size.x*.5-2.2),.04,center.y+z*(lim.size.y*.5-2.2))
			await _run_into("diagonal corner " + str(Vector2(x,z)),origin,dd,true)
	# Original entrance retains the same seamless front walk and no phantom collision.
	player.global_position=Vector3(0,.05,22.0)
	player.velocity=Vector3.ZERO
	_aim(Vector3.FORWARD)
	await _physics(4)
	Input.action_press("move_forward")
	for i in range(500):
		if player.global_position.z < 1.0:
			break
		await physics_frame
	Input.action_release("move_forward")
	_ok(player.global_position.z < 1.0 and player.is_on_floor(),"uninterrupted held-W street to lobby entrance")
	_ok(is_instance_valid(lobby.get_node_or_null("ReceptionClerk")) and lobby.stairwell != null,
		"the physical stair and front desk remain present")
	print("STREET PERIMETER: %d/%d; %d floor samples, 8 actual movement directions, %d distant buildings" %
		[checks-failures,checks,floor_hits,city.building_count])
	game.queue_free()
	var audio := root.get_node_or_null("AudioManager")
	if is_instance_valid(audio):
		for child in audio.get_children():
			if child.has_method("stop"): child.stop()
	await process_frame
	if is_instance_valid(audio):audio.queue_free()
	await create_timer(.22,true).timeout
	quit(0 if failures==0 else 1)
