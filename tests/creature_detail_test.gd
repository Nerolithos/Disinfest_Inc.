extends SceneTree
const Sculpt = preload("res://src/enemies/DreamSculpture.gd")
var failed := 0
var checks := 0
func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		printerr("FAIL CREATURE: " + label)

func world_light(parent: Node3D, at: Vector3, color: Color, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = 9.0
	parent.add_child(lamp)

func run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#171d20")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#b3bebd")
	world.environment.ambient_light_energy = .40
	scene.add_child(world)
	var camera := Camera3D.new()
	camera.position = Vector3(.19,1.68,-4.02)
	camera.fov = 42
	scene.add_child(camera)
	camera.look_at(Vector3(0,1.03,0))
	camera.make_current()
	var floor := MeshInstance3D.new()
	var planar := PlaneMesh.new()
	planar.size=Vector2(22,22)
	floor.mesh=planar
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color=Color("#353a3a")
	concrete.roughness=1.0
	floor.material_override=concrete
	scene.add_child(floor)
	world_light(scene,Vector3(-2.8,3.8,-2.4),Color("#abc3c0"),3.3)
	world_light(scene,Vector3(2.0,2.2,-2.8),Color("#dfc8ac"),2.25)
	world_light(scene,Vector3(0.1,3.8,1.7),Color("#a6b4c4"),2.2)
	var spider = Sculpt.new()
	scene.add_child(spider)
	spider.position=Vector3(-1.0,0,-.25)
	spider.build("ceiling_stalker")
	var statue = Sculpt.new()
	scene.add_child(statue)
	statue.position=Vector3(1.0,0,0)
	statue.build("observer")
	var away = Sculpt.new()
	scene.add_child(away)
	away.build("ceiling_stalker")
	away.hide()
	check(spider.parts.size() == 7 and statue.parts.size() == 7,"animated body structure retained")
	check(spider.mounted_eyes.size() == 5 and statue.mounted_eyes.size() == 2,"correct socket counts")
	check(away.mounted_eyes.size() == spider.mounted_eyes.size(),"cached body preserves new attachments")
	for creature in [spider,statue,away]:
		for eye in creature.mounted_eyes:
			var model := eye.get_child(0) as Node3D
			var meshes := model.find_children("*","MeshInstance3D",true,false)
			if model is MeshInstance3D:
				meshes.push_front(model)
			check(meshes.size()==1 and (meshes[0] as MeshInstance3D).mesh.get_surface_count()==1,"visible imported eye mesh and material")
			check(eye.get_parent()==creature.parts[0],"eye anchored to moving head, not world")
	var initial := (statue.mounted_eyes[0] as Node3D).rotation
	statue.animate(.19,"Walk",.2,true,0,false,0,0,false)
	check((statue.mounted_eyes[0] as Node3D).rotation != initial,"subtle animated eye drift")
	statue.animate(.23,"Frozen",.2,true,0,false,0,0,false)
	check((statue.mounted_eyes[0] as Node3D).rotation.is_equal_approx(initial),"no eye drift when observer is frozen")
	var image_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			image_path=arg.trim_prefix("--capture=")
	if image_path != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		check(im.save_png(image_path)==OK,"native image captured")
	print("CREATURE_DETAIL ",checks-failed,"/",checks)
	quit(1 if failed else 0)
