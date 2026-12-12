extends RefCounted
## Geometry-based support for rendered props. This never adds a physical
## collider to loose loot and does not touch intentionally floating set pieces.

static func visual_bounds(root: Node3D) -> AABB:
	return _measure(root, Transform3D.IDENTITY, AABB())


static func _measure(node: Node3D, frame: Transform3D, bounds: AABB) -> AABB:
	if node is MeshInstance3D and node.mesh:
		# Compute a box from the mesh's local bounds in the actual rotated frame.
		var hit: AABB = frame * node.get_aabb()
		if hit.has_surface():
			bounds = bounds.merge(hit) if bounds.has_surface() else hit
	for child in node.get_children():
		if child is Node3D:
			var child_3d := child as Node3D
			bounds = _measure(child_3d, frame * child_3d.transform, bounds)
	return bounds


static func lower_to(node: Node3D, surface_height: float) -> void:
	var box := visual_bounds(node)
	if box.has_surface():
		var posed := Transform3D(node.basis, Vector3.ZERO) * box
		node.position.y = surface_height - posed.position.y + 0.001


static func floor_top(bp: FloorBlueprint, at: Vector3) -> float:
	var cell := bp.world_to_cell(at)
	# WATER's shallow basin has a decorative sheet at +.05 but a solid
	# rendered base .08 m beneath the dry-room flooring.
	return -.08 if bp.get_cell(cell.x,cell.y) == FloorBlueprint.CellType.WATER else 0.0


static func actual_wall(bp: FloorBlueprint, authored: Vector3, yaw: float, half_width: float,
		excluded: Array[Vector2i] = []) -> Dictionary:
	var normal := Vector3(roundf(sin(yaw)),0.0,roundf(cos(yaw)))
	var tangent := Vector3(normal.z,0.0,-normal.x)
	if normal.is_zero_approx():
		return {}
	var ref_plane := INF
	for offset: float in [-half_width, .0, half_width]:
		var ray := authored + tangent * offset
		var encountered := false
		for j in range(1,19):
			var sample := ray - normal * (float(j) * .065)
			var cell := bp.world_to_cell(sample)
			if bp.get_cell(cell.x,cell.y) != FloorBlueprint.CellType.WALL:
				continue
			if cell in excluded:
				return {}
			var grid_no := (cell.x if normal.x != 0.0 else cell.y)
			var face := (float(grid_no) + float(normal.x > .5 or normal.z > .5)) * bp.cell_size
			if is_inf(ref_plane):
				ref_plane = face
			elif not is_equal_approx(ref_plane, face):
				return {}
			encountered = true
			break
		if not encountered:
			return {}
	# XZ point on the same physical room-facing wall surface.
	return {"point": Vector3(ref_plane,authored.y,authored.z) if normal.x != 0.0
		else Vector3(authored.x,authored.y,ref_plane), "normal":normal}


static func box_prop(parent: Node3D, piece_name: String, at: Vector3, size: Vector3,
		pigment: Color, metal: float = 0.0) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color=pigment
	mat.metallic=metal
	mat.roughness=.64
	mat.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
	var instance:=MeshInstance3D.new()
	instance.name=piece_name
	instance.mesh=mesh
	instance.material_override=mat
	instance.position=at
	parent.add_child(instance)
	return instance


static func finish_vanity(vanity: Node3D, mounted: bool) -> void:
	var box := visual_bounds(vanity)
	var measured_counter := vanity.find_child("HW_Counter",true,false) as MeshInstance3D
	var counter := box
	counter.position.y -= box.size.y
	counter.size.y = .83
	if measured_counter != null:
		var way := Transform3D.IDENTITY
		var node: Node3D = measured_counter
		while node != vanity:
			way = node.transform * way
			node = node.get_parent() as Node3D
		counter = way * measured_counter.get_aabb()
	var counter_y := counter.end.y
	var glass := vanity.find_child("HW_Mirror",true,false) as MeshInstance3D
	var backing := vanity.find_child("HW_MirrorBacking",true,false) as Node3D
	if glass != null:
		var silvered := StandardMaterial3D.new()
		silvered.albedo_color=Color("#8b9c9d")
		silvered.metallic=.56
		silvered.roughness=.23
		silvered.emission_enabled=true
		silvered.emission=Color("#657778")
		silvered.emission_energy_multiplier=.105
		glass.material_override=silvered
	if mounted:
		# The lower tile facing projects from the original wall mesh. Draw
		# the mirror in front of it and span the *actual* recess with a rail.
		for piece in [glass,backing]:
			if piece!=null:
				piece.global_position+=vanity.global_basis.z.normalized()*.071
		box_prop(vanity,"MirrorWallRail",Vector3(box.get_center().x,1.51,box.position.z+.024),
			Vector3(counter.size.x*.62,.43,.106),Color("#657875"),.32)
	else:
		# Some tiny washrooms open directly into a corridor rather than having
		# an uninterrupted wall. Their mirror gets a real counter-supported
		# backsplash, not a panel suspended over the doorway opening.
		var back := box.position.z + .025
		var h := maxf(.42,box.end.y-counter_y-.034)
		box_prop(vanity,"CounterBackboard",Vector3(box.get_center().x,counter_y+h*.5-.012,back),
			Vector3(counter.size.x*.95,h,.049),Color("#798e87"),.08)
	var soap := Node3D.new()
	soap.name="CounterSoapDispenser"
	soap.position=Vector3(counter.get_center().x+counter.size.x*.352,counter_y+.001,counter.get_center().z+counter.size.z*.12)
	vanity.add_child(soap)
	soap.set_meta("counter_height",counter_y)
	# Subdued porcelain pump bottle; base starts exactly at the countertop.
	box_prop(soap,"CeramicBottle",Vector3(0,.061,0),Vector3(.081,.122,.062),Color("#a9b9a1"))
	box_prop(soap,"PrintedLabel",Vector3(0,.061,.032),Vector3(.053,.041,.002),Color("#5b6e68"))
	_rod(soap,"PumpCollar",Vector3(0,.127,0),.031,.017,Color("#687b72"))
	_rod(soap,"PumpStem",Vector3(0,.148,0),.008,.034,Color("#aabaae"))
	box_prop(soap,"Lever",Vector3(0,.171,.016),Vector3(.043,.026,.061),Color("#81968b"))


static func _rod(root: Node3D, name_hint: String, at: Vector3, rad: float, height: float, pigment: Color) -> void:
	var node := box_prop(root,name_hint,at,Vector3.ONE,pigment)
	var mesh := CylinderMesh.new()
	mesh.radial_segments=14
	mesh.top_radius=rad
	mesh.bottom_radius=rad
	mesh.height=height
	node.mesh=mesh
