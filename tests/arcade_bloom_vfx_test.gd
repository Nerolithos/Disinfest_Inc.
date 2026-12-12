extends SceneTree
## Use the actual game effect entry; never synthesize damage in this test.
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func verify(ok: bool, detail: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(detail)
func run() -> void:
	var game := (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	current_scene=game
	game._on_start_new_game(77613,3)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	for frame in 8: await physics_frame
	var p: CharacterBody3D=game.get_node("Player")
	var source:Node=p.get_node("FieldCharge")
	var floor=game._current_scene
	var at:Vector3=floor.spawn_position+Vector3(.45,.041,-.3)
	source._effect(at)
	var v=source._afterimage
	v.set_process(false)
	verify(v.global_position.is_equal_approx(at+Vector3.UP*.045) and v.top_level,"Presentation stays on its actual world anchor")
	verify(v.find_children("*","CollisionObject3D",true,false).is_empty(),"FX cannot create collision")
	verify(v.flash.visible and v.sparks.visible and v.bounce.visible and not v.smoke.visible,"First instant warm bloom active, smoke not yet drawn")
	v.update_visuals(.12)
	verify(v.flash.visible and v.smoke.visible and v.bounce.light_color.r>v.bounce.light_color.g,"Warm petals and the start of the later smoke appear")
	var camera:Camera3D
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		camera=Camera3D.new()
		floor.add_child(camera)
		camera.global_position=at+Vector3(1.90,1.15,2.0)
		camera.look_at(at+Vector3.UP*.63)
		camera.fov=64
		camera.make_current()
		await picture("/tmp/disinfest-bloom-burst.png")
	v.update_visuals(1.17)
	verify(not v.flash.visible and not v.sparks.visible and not v.bounce.visible and v.smoke.visible,"Fire extinguishes and local light fades while smoke remains")
	var old_age:float=v.age
	var point:Dictionary=v._smoke_states[3]
	var before:Vector3=v._smoke_motion(point, old_age-float(point.start))
	var native_before:Transform3D=v.smoke.multimesh.get_instance_transform(3)
	v.update_visuals(.79)
	var after:Vector3=v._smoke_motion(point,v.age-float(point.start))
	var moved:bool=after.y>before.y and after.distance_to(before)>.10
	# Dummy headless rendering does not retain MultiMesh transforms. The GPU
	# test (including capture mode) must additionally see the moved instance.
	if DisplayServer.get_name()!="headless":
		moved=moved and not v.smoke.multimesh.get_instance_transform(3).is_equal_approx(native_before)
	verify(moved,"Smoke moves independently after initial flash")
	if is_instance_valid(camera): await picture("/tmp/disinfest-bloom-smoke.png")
	v.update_visuals(3.65)
	await process_frame
	verify(not is_instance_valid(v),"FX cleans itself up after the smoke tail")
	game.queue_free()
	await process_frame
	for a in root.get_node("AudioManager").get_children():
		if a.has_method("stop"): a.stop()
		if a is AudioStreamPlayer3D or a is AudioStreamPlayer:
			a.stream=null
	await create_timer(.26,true).timeout
	print("ARCADE BLOOM VFX %d/%d | anchor, no colliders, staged bloom, drifting smoke, cleanup"%[checks-failures,checks])
	quit(1 if failures else 0)

func picture(path: String) -> void:
	for _i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var png:=root.get_texture().get_image()
	if png: png.save_png(path)
