extends Node3D
## Fictional game presentation only. The flash is paper-cut geometry, and
## the authored rebound curve never alters gameplay direction or collision.
const POSE_SEC := 0.48
const LIFE := 0.18
const PAPER := Color("#ffe5ac")
const HONEY := Color("#e6a15d")
const TOE := Color("#f5c483")
var elapsed := 0.0
var core: MeshInstance3D
var corona: MeshInstance3D
var lamp: OmniLight3D
var flecks: Array[Dictionary] = []

static func strength(p: float) -> float:
	# First a fast collective rebound, then slower gathering of balance.
	return smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.22, 0.69, p))

static func back_step(p: float) -> float:
	return smoothstep(0.11, 0.45, p) * (1.0 - smoothstep(0.70, 1.0, p))

static func plant_bend(p: float) -> float:
	return smoothstep(0.37, 0.56, p) * (1.0 - smoothstep(0.65, 0.94, p))

static func step_lift(p: float) -> float:
	var lift := smoothstep(0.13, 0.46, p)
	var bring_back := smoothstep(0.72, 1.0, p)
	return sin(lift * PI) * 0.142 + sin(bring_back * PI) * 0.072

static func face_aim(p: float) -> float:
	# The first emitted frame is already pointed along the game aim. Fade
	# towards the everyday two-hand carriage only when the step concludes.
	return 1.0 - smoothstep(0.61, 1.0, p)

static func burst_for(player: Node3D, world_tip: Vector3, world_facing: Vector3) -> Node3D:
	if player == null or not player.is_inside_tree() or world_facing.length_squared() < 0.1:
		return null
	var floor_root := player.get_node_or_null("../WorldContainer")
	var parent := player.get_parent()
	if floor_root != null and floor_root.get_child_count() > 0:
		parent = floor_root.get_child(floor_root.get_child_count() - 1)
	var accent := new()
	accent.name = "ShotgunCosmetic"
	parent.add_child(accent)
	var direction := world_facing.normalized()
	var axis_up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.965 else Vector3.RIGHT
	accent.global_transform = Transform3D(Basis.looking_at(direction, axis_up), world_tip + direction * 0.006)
	accent.set_meta("aim_direction", direction)
	accent._paper_cut()
	return accent

func _paper_cut() -> void:
	# Layered irregular papercut, with a small bright front and shorter orange
	# corona. The orthogonal cuts read from the third-person and near views.
	corona = _star(0.112, 0.22, HONEY, 0.75)
	core = _star(0.068, 0.15, PAPER, 0.95)
	for i in 9:
		var spinning := (float(i) + 0.23) * TAU / 9.0
		var spread := Vector3(cos(spinning), sin(spinning), 0.0)
		var path := (Vector3.FORWARD * (0.60 + fposmod(i * 0.347, 0.74)) + spread * (0.30 + fposmod(i * 0.079, 0.42))).normalized()
		var side := path.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.01:
			side = Vector3.RIGHT
		var other := path.cross(side).normalized()
		var width := 0.0045 + fposmod(i * .0079, .007)
		var length := 0.04 + fposmod(i * .019, .05)
		var p := _new_mesh(PackedVector3Array([
			-side * width, path * length, side * width,
			-other * width, path * length, other * width
		]), TOE if i % 3 else HONEY, 0.88)
		var start := spread * (0.020 + .014 * (i % 3)) + Vector3.FORWARD * (0.055 + fposmod(i * .033, .124))
		p.position = start
		flecks.append({"mesh":p,"start":start,"path":path,"drift":0.32 + i * 0.026})
	lamp = OmniLight3D.new()
	lamp.name = "OneBeatWarmth"
	lamp.position = Vector3.FORWARD * .11
	lamp.light_color = HONEY
	lamp.light_energy = 0.76
	lamp.omni_range = 1.40
	lamp.shadow_enabled = false
	add_child(lamp)

func _star(radius: float, length: float, color: Color, alpha: float) -> MeshInstance3D:
	var points := PackedVector3Array()
	# Separate tapered spikes leave dark air between them even in profile.
	# The innermost splinter crosses the tip, so there is no detached cone.
	for k in 8:
		var angle := float(k) * TAU / 8.0 + 0.12
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var tangent := Vector3(-sin(angle), cos(angle), 0.0)
		var inner := radial * radius * (0.06 + fposmod(k * .019, .075)) + Vector3.FORWARD * 0.012
		var wider := radius * (0.10 + fposmod(k * .036, .08))
		var branch := radial * radius * (0.52 + fposmod(k * .077, .44))
		var target := branch + Vector3.FORWARD * length * (0.49 + fposmod(k * .133, .48))
		points.append_array(PackedVector3Array([
			inner - tangent * wider, target, inner + tangent * wider,
			inner - radial * wider, target, inner + radial * wider,
		]))
	points.append_array(PackedVector3Array([
		Vector3(0.0,-radius*.20,0.008), Vector3(0.0,0.0,-length*.91), Vector3(0.0,radius*.20,0.008),
		Vector3(-radius*.18,0.0,0.008), Vector3(0.0,0.0,-length*.91), Vector3(radius*.18,0.0,0.008),
	]))
	return _new_mesh(points, color, alpha)

func _new_mesh(points: PackedVector3Array, color: Color, alpha: float) -> MeshInstance3D:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point in points:
		builder.add_vertex(point)
	var mesh := MeshInstance3D.new()
	mesh.mesh = builder.commit()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color = Color(color, alpha)
	mesh.material_override = ink
	add_child(mesh)
	return mesh

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > LIFE:
		queue_free()
		return
	core.visible = elapsed < .063
	corona.visible = elapsed < .088
	core.scale = Vector3.ONE * lerpf(.86, 1.16, smoothstep(0.0,.060,elapsed))
	corona.scale = Vector3.ONE * lerpf(.95, 1.28, smoothstep(0.0,.088,elapsed))
	_fade(corona, HONEY, 0.75 * (1.0 - smoothstep(.029,.088,elapsed)))
	_fade(core, PAPER, .95 * (1.0 - smoothstep(.018,.063,elapsed)))
	lamp.light_energy = 0.76 * (1.0 - smoothstep(.014,.088,elapsed))
	var t := clampf(elapsed / LIFE, 0.0, 1.0)
	for i in flecks.size():
		var mote := flecks[i]
		var part: MeshInstance3D = mote.mesh
		part.position = mote.start + mote.path * mote.drift * smoothstep(0.0, 1.0, t) + Vector3.DOWN * t * t * .085
		part.scale = Vector3.ONE * (1.0 - .55 * t)
		_fade(part, TOE if i % 3 else HONEY, .88 * (1.0 - smoothstep(.12,1.0,t)))

func _fade(part: MeshInstance3D, color: Color, alpha: float) -> void:
	var ink := part.material_override as StandardMaterial3D
	ink.albedo_color = Color(color, alpha)
