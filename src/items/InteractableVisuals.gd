extends RefCounted
## Quietly colored physical loot and terminals. These nodes carry no physics body,
## interaction range, inventory state or effects; FloorBuilder owns those.

const ScopedRifle = preload("res://src/items/ScopedRifleProp.gd")
const ARCADE = preload("res://src/items/ArcadeRelics.gd")
const ARMOURY = preload("res://src/items/ArmouryProps.gd")
const PAPER := Color(0.71, 0.70, 0.59)
const INK := Color(0.11, 0.15, 0.14)
const PLASTIC := Color(0.27, 0.32, 0.29)
const STEEL := Color(0.50, 0.55, 0.51)
const GLASS := Color(0.08, 0.16, 0.14)
const SAGE := Color(0.44, 0.64, 0.53)
const OCHRE := Color(0.74, 0.56, 0.33)
const RED := Color(0.67, 0.32, 0.29)
const VIOLET := Color(0.49, 0.43, 0.61)
static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}

static func pickup(item_id: String, category: String = "") -> Node3D:
	var r := Node3D.new()
	r.name = "Loot_%s" % item_id.validate_node_name()
	match item_id:
		"bandage": _bandage(r)
		"adrenaline": _injector(r)
		"ration": _ration(r)
		"night_token": r.add_child(ARCADE.token())
		"night_laser": r.add_child(ARCADE.laser())
		"battery": _batteries(r)
		"ammo_9mm": _magazine(r)
		"ammo_rifle":
			_case(r, "FieldBox", Vector3.ZERO, Vector3(0.34, 0.12, 0.21), _material(INK), 0.013)
			_box(r, "WideOrangeStripe", Vector3(-0.10, 0.061, 0), Vector3(0.059, 0.006, 0.200), _material(OCHRE))
			_label(r, "SCOPE / PACK", Vector3(0.026, 0.063, 0.0), 20, 0.00145, PAPER, true)
		"scoped_rifle":
			var prop := ScopedRifle.create()
			prop.rotation = Vector3(0.03, 0.78, PI * 0.50)
			r.add_child(prop)
		"katana", "revolver", "shotgun", "ammo_shotgun":
			var kit := ARMOURY.model(item_id)
			if item_id != "ammo_shotgun":
				kit.rotation.y = PI * .5
				if item_id in ["katana", "revolver"]: kit.rotation.z = PI * .5
				kit.scale *= .76 if item_id == "shotgun" or item_id == "katana" else 1.0
			r.add_child(kit)
		"c4", "grenade": r.add_child(preload("res://src/items/FieldCharge.gd").model(item_id == "grenade"))
		"anomaly_sample": _specimen(r)
		"crowbar", "pistol", "flashlight": _equipment(r, item_id)
		_:
			match category:
				"key": _keycard(r, item_id)
				"medical": _bandage(r)
				"food": _ration(r)
				"stim": _injector(r)
				"ammo": _magazine(r)
				"research": _specimen(r)
				_: _batteries(r)
	return r

static func station(kind: String) -> Node3D:
	var r := Node3D.new()
	r.name = "Fixture_%s" % kind
	match kind:
		"power_breaker", "boss_breaker": _breaker(r, kind == "boss_breaker")
		"office_terminal", "save_terminal": _terminal(r, kind == "save_terminal")
	return r

static func _keycard(r: Node3D, item_id: String) -> void:
	r.rotation_degrees = Vector3(-10.0, -17.0, -13.0)
	_case(r, "PolymerCard", Vector3.ZERO, Vector3(0.36, 0.020, 0.222), _material(PAPER), 0.012)
	_case(r, "AccessBand", Vector3(-0.126, 0.012, 0), Vector3(0.083, 0.006, 0.202), _material(OCHRE), 0.004)
	_case(r, "ContactPad", Vector3(-0.057, 0.015, -0.030), Vector3(0.059, 0.008, 0.038), _material(OCHRE, 0.52), 0.003)
	for ii in range(3):
		_box(r, "EtchedContact", Vector3(-0.057, 0.020, -0.041 + ii * 0.011), Vector3(0.049, 0.001, 0.0025), _material(INK))
	_box(r, "MagneticStripe", Vector3(0, -0.013, 0.062), Vector3(0.324, 0.004, 0.048), _material(INK))
	for ii in range(8):
		_box(r, "Barcode", Vector3(0.008 + float(ii) * 0.016, 0.013, 0.063), Vector3(0.006 if ii % 3 == 0 else 0.003, 0.004, 0.033), _material(INK))
	var id_label := "B" + item_id.get_slice("_", 1).pad_zeros(2)
	_label(r, id_label, Vector3(0.083, 0.018, -0.036), 27, 0.00235, INK, true)
	_marker(r, Vector3(-0.13, 0.020, -0.080), OCHRE)

static func _bandage(r: Node3D) -> void:
	_case(r, "ClothPacket", Vector3.ZERO, Vector3(0.34, 0.104, 0.224), _material(PAPER), 0.020)
	_case(r, "StampedSeal", Vector3(0, 0.052, 0), Vector3(0.255, 0.012, 0.157), _material(Color(0.46, 0.53, 0.47)), 0.008)
	for x in [-0.146, 0.146]:
		for ii in range(4):
			_box(r, "CrimpedSeam", Vector3(x, 0.044, -0.07 + ii * 0.045), Vector3(0.026, 0.012, 0.023), _material(STEEL))
	_cross(r, Vector3(-0.076, 0.061, -0.015), 0.06, 0.008, RED)
	_label(r, "FIRST AID", Vector3(0.052, 0.062, 0.02), 19, 0.00155, PAPER, true)
	_marker(r, Vector3(-0.10, 0.063, 0.063), RED)

static func _injector(r: Node3D) -> void:
	_case(r, "TravelTray", Vector3(0, -0.044, 0), Vector3(0.40, 0.055, 0.132), _material(PLASTIC), 0.012)
	_rod(r, "SyringeGlass", Vector3(0.018, 0.013, 0), 0.031, 0.19, _material(GLASS, 0.20), Vector3(0, 0, PI * 0.5))
	_rod(r, "VisibleDose", Vector3(0.028, 0.016, 0), 0.025, 0.103, _material(SAGE, 0.16, 0.19), Vector3(0, 0, PI * 0.5))
	_rod(r, "CoveredTip", Vector3(0.142, 0.013, 0), 0.018, 0.070, _material(STEEL, 0.48), Vector3(0, 0, PI * 0.5))
	_rod(r, "Plunger", Vector3(-0.113, 0.013, 0), 0.012, 0.106, _material(PAPER), Vector3(0, 0, PI * 0.5))
	_rod(r, "ThumbPlate", Vector3(-0.173, 0.013, 0), 0.039, 0.016, _material(OCHRE), Vector3(0, 0, PI * 0.5))
	_case(r, "DoseStrip", Vector3(0.016, 0.042, 0), Vector3(0.123, 0.008, 0.052), _material(PAPER), 0.003)
	_label(r, "01 mL", Vector3(0.018, 0.050, 0.0), 18, 0.00132, INK, true)
	_marker(r, Vector3(0.152, -0.011, 0.042), SAGE)

static func _ration(r: Node3D) -> void:
	_case(r, "FoilPouch", Vector3.ZERO, Vector3(0.362, 0.100, 0.212), _material(Color(0.49, 0.50, 0.35), 0.12), 0.019)
	for x in [-0.153, 0.153]:
		for ii in range(5):
			_box(r, "FoilCrimp", Vector3(x, 0.045, -0.068 + ii * 0.034), Vector3(0.025, 0.009, 0.021), _material(OCHRE))
	_case(r, "RationLabel", Vector3(0.012, 0.053, -0.005), Vector3(0.227, 0.007, 0.155), _material(PAPER), 0.007)
	_label(r, "SHIFT  /  01", Vector3(0.012, 0.059, -0.021), 20, 0.00171, INK, true)
	_label(r, "DRY RATION", Vector3(0.012, 0.059, 0.021), 16, 0.00166, INK, true)
	_marker(r, Vector3(0.110, 0.063, 0.050), OCHRE)

static func _batteries(r: Node3D) -> void:
	_case(r, "BatteryPairCarrier", Vector3(0, -0.041, 0), Vector3(0.324, 0.037, 0.175), _material(INK), 0.013)
	for z in [-0.052, 0.052]:
		_rod(r, "CellCylinder", Vector3(0, 0.017, z), 0.039, 0.252, _material(Color(0.25, 0.42, 0.45), 0.28), Vector3(0, 0, PI * 0.5))
		_rod(r, "CellSleeve", Vector3(0.031, 0.017, z), 0.040, 0.117, _material(PAPER), Vector3(0, 0, PI * 0.5))
		_rod(r, "PositiveCap", Vector3(0.137, 0.017, z), 0.026, 0.020, _material(STEEL, 0.52), Vector3(0, 0, PI * 0.5))
		_rod(r, "Contact", Vector3(0.154, 0.017, z), 0.014, 0.016, _material(OCHRE, 0.53), Vector3(0, 0, PI * 0.5))
		_label(r, "LITHIUM", Vector3(0.015, 0.058, z), 13, 0.00127, INK, true)
	_marker(r, Vector3(-0.12, 0.059, -0.052), SAGE)

static func _magazine(r: Node3D) -> void:
	_case(r, "MagazineShell", Vector3(0, 0, 0), Vector3(0.307, 0.087, 0.125), _material(PLASTIC, 0.54), 0.012)
	_case(r, "Floorplate", Vector3(-0.155, 0, 0), Vector3(0.038, 0.102, 0.142), _material(INK), 0.008)
	for i in range(5):
		_rod(r, "WitnessPort", Vector3(-0.096 + i * 0.039, 0.044, 0.022), 0.009, 0.002, _material(INK))
	_case(r, "FeedLips", Vector3(0.155, 0.006, 0), Vector3(0.048, 0.086, 0.129), _material(INK, 0.42), 0.006)
	_label(r, "9 MM", Vector3(0.005, 0.046, -0.026), 16, 0.0017, PAPER, true)
	_marker(r, Vector3(-0.12, 0.053, -0.039), OCHRE)

static func _specimen(r: Node3D) -> void:
	_rod(r, "SpecimenBody", Vector3(0, 0.012, 0), 0.097, 0.206, _material(GLASS, 0.14))
	_rod(r, "BaseCap", Vector3(0, -0.108, 0), 0.107, 0.048, _material(INK, 0.35))
	_rod(r, "SpecimenSeal", Vector3(0, 0.127, 0), 0.108, 0.041, _material(PLASTIC, 0.32))
	for i in range(12):
		var a := TAU * i / 12.0
		var b := _box(r, "SealRib", Vector3(cos(a) * 0.107, 0.128, sin(a) * 0.107), Vector3(0.014, 0.030, 0.016), _material(STEEL))
		b.rotation.y = -a
	var prism := PrismMesh.new()
	prism.size = Vector3(0.111, 0.156, 0.058)
	var core := _part(r, "VisibleAnomalousCore", Vector3(0, 0.034, 0.087), prism, _material(VIOLET, 0.1, 0.76))
	core.rotation_degrees = Vector3(0, 0, 18.0)
	_case(r, "SpecimenLabel", Vector3(0, -0.050, 0.092), Vector3(0.153, 0.062, 0.013), _material(PAPER), 0.004)
	_label(r, "A-17", Vector3(0, -0.051, 0.101), 18, 0.002, INK)
	_marker(r, Vector3(0.025, 0.150, 0.035), VIOLET)

static func _equipment(r: Node3D, id: String) -> void:
	var file: String = {"crowbar": "crowbar", "pistol": "service_pistol", "flashlight": "flashlight"}.get(id, "")
	var file_path := "res://assets/models/props/%s.glb" % file
	if ResourceLoader.exists(file_path):
		var source := load(file_path) as PackedScene
		if source:
			var model := source.instantiate() as Node3D
			if model:
				r.add_child(model)
				return
	_batteries(r)

static func _breaker(r: Node3D, is_boss: bool) -> void:
	var accent := RED if is_boss else OCHRE
	_case(r, "SteelPlate", Vector3(0.0, 0.90, 0.0), Vector3(0.43, 0.57, 0.105), _material(STEEL, 0.22), 0.022)
	_case(r, "BakeliteInsert", Vector3(0, 0.90, 0.055), Vector3(0.347, 0.457, 0.048), _material(INK), 0.016)
	_case(r, "LeverAperture", Vector3(0, 0.853, 0.083), Vector3(0.137, 0.185, 0.024), _material(PLASTIC), 0.012)
	var lever := _case(r, "IsolatorLever", Vector3(0, 0.856, 0.14), Vector3(0.102, 0.153, 0.083), _material(accent), 0.011)
	lever.rotation.x = -0.38
	_label(r, "ISOLATOR", Vector3(0, 1.073, 0.086), 22, 0.00205, PAPER)
	for angle in [-1.0, 1.0]:
		_rod(r, "Fastener", Vector3(angle * 0.15, 1.026, 0.085), 0.017, 0.011, _material(STEEL), Vector3(PI * 0.5, 0, 0))
	_rod(r, "WarningLamp", Vector3(0, 0.716, 0.090), 0.021, 0.02, _material(accent, 0.0, 0.62), Vector3(PI * 0.5, 0, 0))

static func _terminal(r: Node3D, is_save: bool) -> void:
	var accent := SAGE if is_save else OCHRE
	_case(r, "WeightedBase", Vector3(0, 0.053, 0), Vector3(0.59, 0.11, 0.39), _material(PLASTIC, 0.22), 0.033)
	_case(r, "Stem", Vector3(0, 0.51, -0.078), Vector3(0.221, 0.83, 0.19), _material(STEEL, 0.37), 0.024)
	_case(r, "DisplayHousing", Vector3(0, 1.08, 0), Vector3(0.606, 0.399, 0.199), _material(INK, 0.22), 0.038)
	_case(r, "DisplayBezel", Vector3(0, 1.08, 0.101), Vector3(0.505, 0.301, 0.023), _material(PLASTIC), 0.015)
	_case(r, "DisplayGlass", Vector3(0, 1.08, 0.115), Vector3(0.463, 0.259, 0.01), _material(GLASS, 0.12, 0.15), 0.009)
	_label(r, "SHIFT RECORD" if is_save else "ARCHIVE / READ", Vector3(0, 1.146, 0.127), 27, 0.00245, accent)
	for i in range(3):
		_box(r, "ScreenRule", Vector3(-0.01 - 0.012 * i, 1.090 - 0.025 * i, 0.123),
			Vector3(0.322 - i * 0.044, 0.004, 0.002), _material(accent, 0.0, 0.19))
	_case(r, "NumericalPad", Vector3(0, 0.832, 0.117), Vector3(0.419, 0.071, 0.204), _material(PLASTIC), 0.012)
	for i in range(4):
		for j in range(2):
			_case(r, "Key", Vector3(-0.113 + i * 0.055, 0.874, 0.130 + j * 0.048), Vector3(0.039, 0.014, 0.031), _material(PAPER), 0.004)
	_marker(r, Vector3(0.180, 0.879, 0.158), accent)

static func _cross(r: Node3D, center: Vector3, size: float, height: float, col: Color) -> void:
	_box(r, "MedicalCrossX", center, Vector3(size, height, size * 0.30), _material(col))
	_box(r, "MedicalCrossZ", center, Vector3(size * 0.30, height, size), _material(col))

static func _marker(r: Node3D, p: Vector3, col: Color) -> void:
	_rod(r, "LocatorLens", p, 0.0134, 0.009, _material(col, 0.12, 0.95))

static func _box(r: Node3D, n: String, p: Vector3, dims: Vector3, mat: Material) -> MeshInstance3D:
	var key := ["box", dims]
	if not _meshes.has(key):
		var m := BoxMesh.new()
		m.size = dims
		_meshes[key] = m
	return _part(r, n, p, _meshes[key], mat)

static func _rod(r: Node3D, n: String, p: Vector3, radius: float, h: float, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var key := ["rod", radius, h]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = radius
		m.bottom_radius = radius
		m.height = h
		m.radial_segments = 16
		m.rings = 1
		_meshes[key] = m
	var node := _part(r, n, p, _meshes[key], mat)
	node.rotation = rot
	return node

static func _case(r: Node3D, n: String, p: Vector3, dims: Vector3, mat: Material, bevel: float) -> MeshInstance3D:
	var key := ["case", dims, bevel]
	if not _meshes.has(key):
		_meshes[key] = _beveled_box(dims, bevel)
	return _part(r, n, p, _meshes[key], mat)

static func _beveled_box(dims: Vector3, radius: float) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four genuine octagonal polygon rings: broad flat panel + reflected rolled edges.
	var r := minf(radius, minf(dims.x, dims.z) * 0.28)
	var inset := minf(r, dims.y * 0.27)
	var half_dims := dims * 0.5
	var rings: Array[PackedVector3Array] = []
	for i in range(4):
		var inn := inset if i == 0 or i == 3 else 0.0
		var x := half_dims.x - inn
		var z := half_dims.z - inn
		var yy := [-half_dims.y, -half_dims.y + inset, half_dims.y - inset, half_dims.y]
		var p := PackedVector3Array()
		for q: Vector2 in [Vector2(-x + r, -z), Vector2(x - r, -z), Vector2(x, -z + r),
				Vector2(x, z - r), Vector2(x - r, z), Vector2(-x + r, z), Vector2(-x, z - r), Vector2(-x, -z + r)]:
			p.append(Vector3(q.x, yy[i], q.y))
		rings.append(p)
	for i in range(3):
		for j in range(8):
			var next := (j + 1) % 8
			_tri(s, rings[i][j], rings[i][next], rings[i + 1][next])
			_tri(s, rings[i][j], rings[i + 1][next], rings[i + 1][j])
	for i in range(1, 7):
		_tri(s, rings[3][0], rings[3][i], rings[3][i + 1])
		_tri(s, rings[0][0], rings[0][i + 1], rings[0][i])
	return s.commit()

static func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for p in [a, b, c]:
		s.set_normal(normal)
		s.add_vertex(p)

static func _part(r: Node3D, n: String, p: Vector3, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = n
	node.position = p
	node.mesh = mesh
	node.material_override = mat
	r.add_child(node)
	return node

static func _label(r: Node3D, text: String, p: Vector3, size_px: int, pixel_scale: float, c: Color, top: bool = false) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size_px
	l.pixel_size = pixel_scale
	l.position = p
	l.outline_size = 0
	l.modulate = c
	l.shaded = false
	if top:
		l.rotation.x = -PI * 0.5
	r.add_child(l)

static func _material(c: Color, m: float = 0.0, e: float = 0.0) -> StandardMaterial3D:
	var key := [c, m, e]
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		mat.metallic = m
		mat.roughness = 0.51
		if e > 0.0:
			mat.emission_enabled = true
			mat.emission = c
			mat.emission_energy_multiplier = e
		_materials[key] = mat
	return _materials[key]

