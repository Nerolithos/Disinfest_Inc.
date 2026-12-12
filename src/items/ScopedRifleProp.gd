extends RefCounted
## Game-only cosmetic prop. No functional parts, dimensions or simulation.
## Local +Z forwards. Visual clamps specify the avatar's contact points, not a real object.
const OPTIONAL_MODEL := "res://assets/models/props/scoped_rifle_visual.tscn"
const MUZZLE := Vector3(0.0, 0.070, 0.60)
static var _mat_cache: Dictionary = {}

static func create() -> Node3D:
	var root := Node3D.new()
	root.name = "ScopedRifleVisual"
	if ResourceLoader.exists(OPTIONAL_MODEL):
		var scene := load(OPTIONAL_MODEL) as PackedScene
		if scene != null:
			root.add_child(scene.instantiate())
			return root
	var metal := _mat(Color("#323936"), 0.46, 0.56)
	var laminate := _mat(Color("#6f7466"), 0.16, 0.76)
	var rubber := _mat(Color("#252927"), 0.0, 0.87)
	var edge := _mat(Color("#939584"), 0.32, 0.62)
	var lens := _mat(Color("#27484a"), 0.21, 0.23)
	var brass := _mat(Color("#b49962"), 0.40, 0.52)
	_block(root, "Upper", Vector3(0, 0.073, 0.075), Vector3(0.076, 0.076, 0.335), metal)
	_block(root, "Chassis", Vector3(0, 0.034, 0.101), Vector3(0.084, 0.069, 0.307), laminate)
	_block(root, "RearStock", Vector3(0, 0.036, -0.252), Vector3(0.054, 0.064, 0.23), laminate)
	# Decorative polygon bridge keeps the stylized prop visibly contiguous.
	_block(root, "StockBridge", Vector3(0, 0.048, -0.112), Vector3(0.052, 0.056, 0.084), laminate)
	_block(root, "RibbedCheekPad", Vector3(0, 0.080, -0.251), Vector3(0.065, 0.030, 0.147), rubber)
	_block(root, "SoftEndPad", Vector3(0, 0.033, -0.375), Vector3(0.078, 0.122, 0.031), rubber)
	for i in 5:
		_block(root, "PadRib", Vector3(0, -0.004 + i * 0.019, -0.393), Vector3(0.066, 0.007, 0.004), metal)
	var grip := _block(root, "Grip", Vector3(0, -0.022, 0), Vector3(0.045, 0.092, 0.049), rubber)
	grip.rotation.x = -0.22
	var mag := _block(root, "Magazine", Vector3(0, -0.047, 0.104), Vector3(0.057, 0.084, 0.085), metal)
	mag.rotation.x = 0.18
	_block(root, "MagazinePad", Vector3(0, -0.088, 0.097), Vector3(0.061, 0.012, 0.088), laminate)
	_block(root, "ForeEnd", Vector3(0, 0.048, 0.243), Vector3(0.071, 0.066, 0.18), laminate)
	for i in 6:
		for sign_x in [-1.0, 1.0]:
			_block(root, "DarkSlot", Vector3(0.036 * sign_x, 0.054, 0.177 + 0.027 * i), Vector3(0.002, 0.018, 0.012), rubber)
	_axial(root, "OuterTube", Vector3(0, 0.07, 0.443), 0.015, 0.258, metal)
	_axial(root, "FrontCap", Vector3(0, 0.07, 0.575), 0.027, 0.055, metal)
	_axial(root, "PaintedFrontRim", MUZZLE, 0.025, 0.005, edge)
	_axial(root, "SolidInset", MUZZLE + Vector3(0, 0, 0.003), 0.014, 0.002, rubber)
	for i in 9:
		_block(root, "OpticRailNotch", Vector3(0, 0.115, -0.081 + i * 0.024), Vector3(0.054, 0.010, 0.012), edge)
	for z in [-0.065, 0.092]:
		_block(root, "OpticSaddle", Vector3(0, 0.133, z), Vector3(0.055, 0.032, 0.027), metal)
	_axial(root, "OpticBody", Vector3(0, 0.169, 0.025), 0.025, 0.26, rubber)
	_axial(root, "OcularShell", Vector3(0, 0.169, -0.102), 0.034, 0.057, metal)
	_axial(root, "OcularTint", Vector3(0, 0.169, -0.132), 0.026, 0.004, lens)
	_axial(root, "LensHood", Vector3(0, 0.169, 0.153), 0.042, 0.074, metal)
	_axial(root, "ObjTint", Vector3(0, 0.169, 0.192), 0.034, 0.004, lens)
	_block(root, "SurveyStripe", Vector3(0.042, 0.042, 0.139), Vector3(0.002, 0.009, 0.029), brass)
	_block(root, "SurveyStripe", Vector3(-0.042, 0.042, 0.139), Vector3(0.002, 0.009, 0.029), brass)
	return root

static func _mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var key := color.to_html()
	if not _mat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metallic
		m.roughness = roughness
		_mat_cache[key] = m
	return _mat_cache[key]

static func _block(p: Node3D, label: String, pos: Vector3, dims: Vector3, material: Material) -> MeshInstance3D:
	# Three nested offset chamfered sections (real beveled geometry, cheap).
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := dims.x * 0.5
	var hy := dims.y * 0.5
	var hz := dims.z * 0.5
	var cut := minf(minf(hx, hy), minf(hz, 0.012)) * 0.4
	var rings: Array[PackedVector3Array] = []
	for z in [-hz, -hz + cut, hz - cut, hz]:
		var taper := cut * 0.65 if absf(z) > hz - cut * 0.5 else 0.0
		var x := hx - taper
		var y := hy - taper
		rings.append(PackedVector3Array([Vector3(x-cut,y,z), Vector3(-x+cut,y,z), Vector3(-x,y-cut,z), Vector3(-x,-y+cut,z),
			Vector3(-x+cut,-y,z), Vector3(x-cut,-y,z), Vector3(x,-y+cut,z), Vector3(x,y-cut,z)]))
	for k in 3:
		for i in 8:
			var j := (i+1)%8
			for v in [rings[k][i],rings[k+1][i],rings[k][j], rings[k][j],rings[k+1][i],rings[k+1][j]]:
				st.add_vertex(v)
	for i in range(1,7):
		for v in [rings[0][0],rings[0][i],rings[0][i+1],rings[3][0],rings[3][i+1],rings[3][i]]:
			st.add_vertex(v)
	st.generate_normals()
	st.commit(mesh)
	return _part(p,label,pos,mesh,material)

static func _axial(p: Node3D, label: String, pos: Vector3, radius: float, length: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 18
	mesh.rings = 0
	_part(p,label,pos,mesh,material).rotation.x = PI * 0.5

static func _part(p: Node3D, label: String, pos: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = label
	n.mesh = mesh
	n.material_override = material
	n.position = pos
	p.add_child(n)
	return n
