extends SceneTree
## Godot geometry/animation contract and native sample renders for the complete roster.
## Headless: godot --headless --path . -s res://tests/enemy_art_review.gd
## Native: godot --path . -s res://tests/enemy_art_review.gd -- /absolute/existing/output-dir
const Sculpture = preload("res://src/enemies/DreamSculpture.gd")
const ROSTER := {
	"auditor": [1.15, 2.85], "ceiling_stalker": [0.81, 3.65],
	"mimic": [0.95, 3.25], "observer": [1.14, 2.95], "hedge_guest": [0.64, 2.65],
	"echo_guest": [0.56, 2.7], "boss_chief_auditor": [1.65, 4.5]
}
var checks := 0
var failures := 0
var base_triangles := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ENEMY ART: ", message)

func specimen(parent: Node3D, id: String) -> Node3D:
	var node := Sculpture.new()
	parent.add_child(node)
	node.build(id)
	return node

func count_triangles(mesh: Mesh) -> int:
	var triangles := 0
	for i in mesh.get_surface_count():
		var data := mesh.surface_get_arrays(i)
		if data.size() < Mesh.ARRAY_MAX:
			continue
		if data[Mesh.ARRAY_INDEX] != null and data[Mesh.ARRAY_INDEX].size() > 0:
			triangles += int(data[Mesh.ARRAY_INDEX].size() / 3.0)
		elif data[Mesh.ARRAY_VERTEX] != null:
			triangles += int(data[Mesh.ARRAY_VERTEX].size() / 3.0)
	return triangles

func inspect_model(parent: Node3D, id: String) -> void:
	var actor := specimen(parent, id)
	var clone := specimen(parent, id)
	var a := actor.find_children("*", "MeshInstance3D", true, false)
	var b := clone.find_children("*", "MeshInstance3D", true, false)
	check(a.size() >= 4 and a.size() == b.size(), id + " has complete geometry on warm and cold cache")
	check(actor.parts.size() >= 4 and actor.parts.size() == clone.parts.size(), id + " keeps articulated parts")
	var polygons := 0
	var surfaces := 0
	for i in mini(a.size(), b.size()):
		var mesh: Mesh = a[i].mesh
		check(mesh != null and mesh == b[i].mesh, id + " shares immutable geometry with another instance")
		if mesh:
			polygons += count_triangles(mesh)
			surfaces += mesh.get_surface_count()
	check(polygons >= 550 and polygons <= 150000, id + " mesh within triangle budget")
	check(surfaces <= 125, id + " within material surface budget")
	base_triangles += polygons
	if id in ["mimic", "hedge_guest"]:
		check(actor.idle_variant.visible and not actor.active_variant.visible, id + " hides awakened silhouette before encounter")
		actor.animate(0.3, "Idle", 0.23, true, 0.0, false, 0.0, 0.0, false)
		check(not actor.idle_variant.visible and actor.active_variant.visible, id + " reveals after wake")
		check(clone.idle_variant.visible and not clone.active_variant.visible, id + " reveal state isolated")
	actor.animate(0.19, "Walk", 0.4, true, 0.1, false, 0.55, 0.83, true)
	for k in actor.styles:
		var mat: ShaderMaterial = actor.styles[k]
		check(mat != clone.styles[k], id + " hit/phase parameters are instance-local")
		check(is_equal_approx(float(mat.get_shader_parameter("flare")), 0.83), id + " impact cue survives")
	actor.animate(1.3, "Death", 0.0, true, 0.0, false, 0.0, 0.0, false)
	check(actor.scale.y < 0.25 and is_equal_approx(clone.scale.y, 1.0), id + " finishes isolated death collapse")
	print("ENEMY MODEL ", id, " ", polygons, " triangles / ", surfaces, " surfaces")
	actor.free()
	clone.free()

func light(parent: Node3D, direction: Vector3, tint: String, power: float, shadow: bool = false) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = direction
	lamp.light_color = Color(tint)
	lamp.light_energy = power
	lamp.shadow_enabled = shadow
	parent.add_child(lamp)

func capture(dir: String, stage: Node3D, illustrated: bool) -> void:
	root.size = Vector2i(672, 600)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	world.environment = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#252b2c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#adb9b1")
	env.ambient_light_energy = 0.55
	stage.add_child(world)
	var floor := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(28, 28)
	floor.mesh = mesh
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("#3c4443")
	surface.roughness = 0.98
	floor.material_override = surface
	floor.position.y = -0.013
	stage.add_child(floor)
	light(stage, Vector3(-40, 145, 0), "#f1ddd1", 1.25, true)
	light(stage, Vector3(-32, -33, 0), "#c5dde7", 0.68)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(cam)
	cam.make_current()
	if illustrated:
		var ink := preload("res://src/rendering/IllustrationPass.gd").new()
		cam.add_child(ink)
		ink.show()
	for id: String in ROSTER:
		var actor := specimen(stage, id)
		var heights: Array = ROSTER[id]
		cam.size = heights[1]
		if id in ["mimic", "hedge_guest"]:
			await render_one(dir, id + "-dormant", cam, float(heights[0]), Vector3(-4.6, 1.6, -8.4))
		actor.animate(0.82, "Idle", 0.1, true, 0.02, false, 0.08, 0.0, false)
		await render_one(dir, id + "-front", cam, float(heights[0]), Vector3(0, 0.6, -10))
		await render_one(dir, id + "-side", cam, float(heights[0]), Vector3(-8.7, 1.85, -6.0))
		actor.free()

func render_one(dir: String, label: String, cam: Camera3D, y: float, angle: Vector3) -> void:
	var center := Vector3(0, y, 0)
	cam.position = center + angle
	cam.look_at(center)
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img != null and img.save_png(dir.path_join(label + ".png")) == OK, label + " rendered natively")

func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	# The capture directory is optional, so CI still validates the complete geometry without GPU.
	for id: String in ROSTER:
		inspect_model(stage, id)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await capture(args[0], stage, args.has("--ink"))
	stage.free()
	print("ENEMY ART REVIEW ", checks - failures, "/", checks, " / ", base_triangles, " triangles")
	quit(0 if failures == 0 else 1)
