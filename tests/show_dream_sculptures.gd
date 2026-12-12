extends SceneTree
## Optional proof of native runtime art; sets no save state and downloads nothing.
func _initialize()->void:
	make_plate.call_deferred()
func make_plate()->void:
	var sculpt:Script=load("res://src/enemies/DreamSculpture.gd")
	root.size=Vector2i(1440,860)
	var stage:=Node3D.new();root.add_child(stage)
	var w:=WorldEnvironment.new()
	var env:=Environment.new();w.environment=env
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#626664")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#b4bfb9")
	env.ambient_light_energy=0.70
	stage.add_child(w)
	var floor_plane:=PlaneMesh.new();floor_plane.size=Vector2(60,60)
	var surf:=MeshInstance3D.new();surf.mesh=floor_plane
	var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#787971");mat.roughness=.92
	surf.material_override=mat;surf.position.y=-.005;stage.add_child(surf)
	var key:=DirectionalLight3D.new()
	key.rotation_degrees=Vector3(-57,139,0)
	key.light_energy=1.05
	key.light_color=Color("#f2e1cb")
	key.shadow_enabled=true;stage.add_child(key)
	var rim:=DirectionalLight3D.new();rim.rotation_degrees=Vector3(-28,-35,0)
	rim.light_energy=.24
	rim.light_color=Color("#b5d5dc")
	stage.add_child(rim)
	var names:=["auditor","ceiling_stalker","observer","boss_chief_auditor","mimic","hedge_guest","echo_guest"]
	var points:=[Vector3(4.1,0,1.5),Vector3(2.05,0,1.3),Vector3(.1,0,1.5),Vector3(-2.55,0,1.83),Vector3(3.02,0,-2.75),Vector3(.04,0,-1.85),Vector3(-2.70,0,-1.45)]
	for i in names.size():
		var mount:=Node3D.new();mount.position=points[i];mount.rotation.y=.19*sin(i*2.5)
		stage.add_child(mount)
		var sc=_make_sculpture(sculpt,mount,names[i])
		sc.animate(.86,"Idle",.14,true,1.0 if i==1 else .0,false,.1,0.0,false)
		var caption:=Label3D.new()
		caption.text=["A / CARBON RECEIPT","B / CEILING LISTENER","C / WEEPING OBSERVER","D / CHIEF AUDITOR","E / DRAWER ORGAN","F / HEDGE GUEST","G / BACKWASH ECHO"][i]
		caption.font_size=39;caption.outline_size=2;caption.pixel_size=.0038
		caption.position=points[i]+Vector3(0,.09,-.85)
		caption.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		caption.no_depth_test=true
		caption.modulate=Color("#dfd8c0")
		stage.add_child(caption)
	var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=6.33;cam.position=Vector3(.55,9.2,-16.0);stage.add_child(cam)
	cam.look_at(Vector3(.40,1.42,0.0),Vector3.UP);cam.make_current()
	for i in 10:await process_frame
	await RenderingServer.frame_post_draw
	var path:=OS.get_environment("DREAM_CREATURES_PNG")
	if path.is_empty():path="/tmp/disinfest-dream-creatures.png"
	var save_err:=root.get_texture().get_image().save_png(path)
	print("DREAM_CREATURES_VISUAL ",save_err," ",path)
	stage.queue_free();await process_frame
	sculpt=null
	quit(save_err)
func _make_sculpture(sculpt:Script,mount:Node3D,kind:String):
	var object=sculpt.new()
	mount.add_child(object)
	object.build(kind)
	return object
