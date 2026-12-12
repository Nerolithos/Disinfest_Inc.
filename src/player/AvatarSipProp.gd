extends RefCounted
## Small open glazed tumbler. The prop is socketed in the right-hand frame,
## not parented to a face or placed on the exterior of a flat palm.
const LIP := Vector3(0.0, 0.052, 0.0)
const BODY_CENTER := Vector3(-0.059, -0.044, -0.004)
const CUP_PROFILE := [[-.050,.018],[-.046,.021],[-.036,.0225],[-.020,.0232],
	[.002,.0238],[.027,.0249],[.043,.0258],[.049,.0264],[.052,.0260]]


static func mount() -> Transform3D:
	# The cup's vertical axis is at the thumbward (+Z) side of the palm.
	# Right-hand finger rays curl from their distal -X axis into -Y.
	return Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), BODY_CENTER)


static func sip_lip() -> Vector3:
	# Surface of the near rim; the empty center must not be placed at the mouth.
	return LIP + Vector3(-0.023, 0.0, 0.0085)


static func radius_at(height: float) -> float:
	for i in range(1, CUP_PROFILE.size()):
		var a: Array = CUP_PROFILE[i-1]
		var b: Array = CUP_PROFILE[i]
		if height <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), clampf(inverse_lerp(float(a[0]), float(b[0]), height), 0.0, 1.0))
	return float(CUP_PROFILE[-1][1])


static func grip_weight(phase: float) -> float:
	return smoothstep(0.055, 0.207, phase) * (1.0 - smoothstep(0.86, 0.993, phase))


static func cup_visible(phase: float) -> bool:
	# While visible the grip is already closed. Release finishes after the
	# cup has gone back to the seated resting position.
	return phase >= 0.218 and phase < 0.86


static func make() -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var glaze := _surface(Color("#77a6a4"), 0.31, 0.03)
	var base := _surface(Color("#547c7c"), 0.48, 0.02)
	var narrow := _surface(Color("#c6d9cd"), 0.38, 0.05)
	var interior := _surface(Color("#294c53"), 0.34, 0.03)
	var water := _surface(Color("#294450"), 0.13, 0.04)
	_band(mesh, [[-.050,0.0],[-.050,.018],[-.046,.021],[-.036,.0225]], base)
	_band(mesh, [[-.036,.0225],[-.034,.0228],[-.029,.0229]], narrow)
	_band(mesh, [[-.029,.0229],[-.020,.0232],[.002,.0238],[.027,.0249],[.043,.0258],[.047,.0262]], glaze)
	_band(mesh, [[.047,.0262],[.049,.0264],[.052,.0260],[.052,.0228],[.050,.0222],[.045,.0219]], narrow)
	# Real inset interior with a distinguishable inner lip and water surface.
	_band(mesh, [[.045,.0219],[.020,.0206],[-.019,.0192],[-.035,.0159],[-.037,0.0]], interior)
	_band(mesh, [[.010,.0206],[.010,.0105],[.010,0.0]], water)
	var instance := MeshInstance3D.new()
	instance.name = "GlazedWaterCup"
	instance.mesh = mesh
	instance.transform = mount()
	return instance


static func _surface(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.albedo_color = color
	out.roughness = roughness
	out.metallic = metallic
	return out


static func _band(mesh: ArrayMesh, profile: Array, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	for ring in range(profile.size() - 1):
		for i in 40:
			var a := TAU * float(i) / 40.0
			var b := TAU * float(i+1) / 40.0
			var p := Vector3(cos(a) * profile[ring][1], profile[ring][0], sin(a) * profile[ring][1])
			var q := Vector3(cos(b) * profile[ring][1], profile[ring][0], sin(b) * profile[ring][1])
			var r := Vector3(cos(a) * profile[ring+1][1], profile[ring+1][0], sin(a) * profile[ring+1][1])
			var s := Vector3(cos(b) * profile[ring+1][1], profile[ring+1][0], sin(b) * profile[ring+1][1])
			for vertex in [p, r, q, q, r, s]:
				st.add_vertex(vertex)
	st.generate_normals()
	st.commit(mesh)
