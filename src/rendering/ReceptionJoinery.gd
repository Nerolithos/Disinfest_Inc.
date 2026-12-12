extends RefCounted
## The imported counter carries a 5.20 x 1.15 m collision footprint. Its new
## brass file rails, recessed flutes and backboard all stay below the hand-off.
## No new collision body, interactor or light. Three instanced draws in total.
static func install(lobby: Node3D) -> void:
	var oak: Array[Transform3D] = []
	var bronze: Array[Transform3D] = []
	var opal: Array[Transform3D] = []
	var joinery := Node3D.new()
	joinery.name = "ReceptionJoinery"
	lobby.add_child(joinery)
	# Dark backing leaves polished marble returns at both corners.
	_box(oak, Vector3(0,.625,-3.917), Vector3(5.10,.936,.028))
	for i in 63:
		var x := (i-31)*.079
		_box(oak, Vector3(x,.625,-3.889), Vector3(.056,.882,.052))
	for side in [-1,1]:
		_box(bronze, Vector3(2.53*side,.625,-3.889), Vector3(.026,.936,.054))
		for off in [-.047,.047]:
			_box(bronze, Vector3(1.57*side+off,.626,-3.857), Vector3(.011,.880,.024))
		# Low guides in the transparent security partitions behind reception.
		_box(bronze, Vector3(8.6*side,.265,-10.404), Vector3(6.8,.075,.025))
		_box(bronze, Vector3(8.6*side,2.775,-10.404), Vector3(6.8,.049,.025))
		for pane in 5:
			_box(bronze, Vector3(side*(5.22+pane*1.68),1.42,-10.398), Vector3(.028,2.72,.041))
		for i in 28:
			_box(opal, Vector3(side*(5.33+i*.237),1.33,-10.396), Vector3(.117,.036,.013))
	_box(bronze, Vector3(0,.163,-3.879), Vector3(5.10,.038,.061))
	_box(bronze, Vector3(0,1.087,-3.891), Vector3(5.10,.038,.065))
	_box(opal, Vector3(0,1.051,-3.860), Vector3(5.03,.016,.011))
	# A silent clock on either side of the reception wall reads a different
	# hour. Same minute hand; one shift has never ended.
	for side in [-1,1]:
		var center := Vector3(side*1.84,2.66,-6.982)
		for tick in 12:
			var a := tick*TAU/12.
			var r := Vector3(sin(a),cos(a),0)
			_box(bronze,center+r*.334,Vector3(.025,.089 if tick%3==0 else .046,.039),-a)
		for phase in [.72,3.7 if side==1 else -1.58]:
			var arm := .267 if phase==.72 else .194
			_box(opal,center+Vector3(sin(phase),cos(phase),0)*arm*.5,Vector3(.022,arm,.024),-phase)
	_batch(joinery,"SmokedOak",oak,Color("#76513e"),.05,.58,0.)
	_batch(joinery,"SatinBrass",bronze,Color("#c4a16a"),.48,.37,.075)
	_batch(joinery,"OpalineInlay",opal,Color("#f5d29f"),.05,.32,.55)

static func _box(parts: Array[Transform3D], at: Vector3, dims: Vector3, angle:=0.) -> void:
	parts.append(Transform3D(Basis(Vector3.BACK,angle)*Basis.from_scale(dims),at))

static func _batch(root: Node3D, label: String, parts: Array[Transform3D], tint: Color, metal: float, width: float, glow: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metal
	mat.roughness = width
	mat.emission_enabled = glow>0.
	mat.emission = tint
	mat.emission_energy_multiplier = glow
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = parts.size()
	for i in parts.size():
		mm.set_instance_transform(i,parts[i])
	var group := MultiMeshInstance3D.new()
	group.name = label
	group.multimesh = mm
	group.material_override = mat
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(group)
