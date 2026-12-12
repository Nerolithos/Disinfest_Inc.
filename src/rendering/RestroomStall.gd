extends RefCounted
## Original solid phenolic panels and hardware; metre-scale local XZ floor pivot.
## Each bay is fitted by FloorBuilder and uses its normal static nav collider.
const FINISH := {
	"juniper": Color("#516c67"),
	"cream": Color("#a7a193"),
	"gray": Color("#666977"),
}
static var shared_materials: Dictionary = {}

static func make_piece(id: String, size: Vector2, height: float) -> Node3D:
	var leaf := id.begins_with("restroom_stall_door")
	var shade := "cream" if id.ends_with("_cream") else ("gray" if id.ends_with("_gray") else "juniper")
	var prop := Node3D.new()
	prop.name = id.to_pascal_case()
	var board := _finish(shade, FINISH[shade], .0, .67)
	var core := _finish(shade + "_edge", Color(FINISH[shade]).darkened(.38), .0, .55)
	var steel := _finish("brushed_steel", Color("#a5aaa6"), .63, .44)
	var latch := _finish("vacant", Color("#5b8b70"), .04, .65)
	var w := size.x
	var z := size.y
	var h := height
	var sill := .15 if leaf else .17
	_box(prop, Vector3(0,(h + sill)*.5,0), Vector3(w,h-sill,z*.81), board)
	for edge: float in [-1.0, 1.0]:
		_box(prop, Vector3(edge*(w*.5-.009),(h+sill)*.5,0), Vector3(.018,h-sill+.025,z), core)
	_box(prop, Vector3(0,h-.006,0), Vector3(w,.012,z), core)
	_box(prop, Vector3(0,sill+.01,0), Vector3(w,.020,z), core)
	if leaf:
		# Hinge straps, latch barrel and vacant/occupied indicator.
		for y: float in [.37, h-.18]:
			_box(prop, Vector3(-w*.5+.019,y,0), Vector3(.037,.086,z*1.2), steel)
		for side: float in [-1.0, 1.0]:
			_box(prop, Vector3(w*.5-.099,h*.55,side*z*.54), Vector3(.047,.089,.012), steel)
			_box(prop, Vector3(w*.5-.099,h*.55+.021,side*(z*.54+.007)), Vector3(.023,.015,.005), latch)
			if side < 0.0:
				_box(prop, Vector3(w*.50-.072,h*.55-.013,-z*.54-.018), Vector3(.081,.018,.035), steel)
	else:
		for edge: float in [-1.0, 1.0]:
			var x := edge*(w*.50-.052)
			_box(prop, Vector3(x,.104,0), Vector3(.042,.203,z), steel)
			_box(prop, Vector3(x,.010,0), Vector3(.086,.020,z), steel)
		_box(prop, Vector3(0,h-.072,0), Vector3(w,.021,z), steel)
	return prop

static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position = pos
	parent.add_child(part)

static func _finish(key: String, color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	if not shared_materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = roughness
		mat.metallic = metallic
		mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		shared_materials[key] = mat
	return shared_materials[key]
