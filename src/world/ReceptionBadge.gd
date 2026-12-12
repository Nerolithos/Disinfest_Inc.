extends RefCounted
## The diegetic ID card, held by its short edge in the receptionist animation.
static func make_card() -> Node3D:
	var badge := Node3D.new()
	badge.name = "EmployeeBadge"
	var ivory := _pigment(Color("#d8cbb0"), .53)
	var edging := _pigment(Color("#65857b"), .61)
	var ink := _pigment(Color("#28363b"), .74)
	var bronze := _pigment(Color("#b69350"), .38)
	_box(badge, Vector3.ZERO, Vector3(.110,.068,.006), edging)
	_box(badge, Vector3(0,0,.0031), Vector3(.104,.061,.0011), ivory)
	_box(badge, Vector3(0,.021,.004), Vector3(.102,.012,.0008), edging)
	_box(badge, Vector3(-.030,-.005,.004), Vector3(.019,.023,.0008), bronze)
	_box(badge, Vector3(-.030,-.010,.0046), Vector3(.011,.010,.0008), ink)
	for index in range(3):
		_box(badge, Vector3(.010,-.007 + index*.005,.0046), Vector3(.032-.003*index,.0011,.0009), ink)
	for index in range(11):
		_box(badge, Vector3(.001+.003*index,-.020,.0046), Vector3(.0008 if index%3>0 else .0015,.006,.0008), ink)
	var id := Label3D.new()
	id.text = "INV-0419"
	id.font_size=60
	id.pixel_size=.000112
	id.outline_size=0
	id.modulate=Color("#27383c")
	id.position=Vector3(.015,.011,.0055)
	badge.add_child(id)
	return badge

static func _pigment(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=roughness
	mat.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
	return mat

static func _box(root: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var child := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size=size
	child.mesh=box;child.material_override=mat;child.position=at
	root.add_child(child)
