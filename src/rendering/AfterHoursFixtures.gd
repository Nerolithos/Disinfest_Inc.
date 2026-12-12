extends RefCounted
## Original in-house mesh dressing. One opaque surface per compartment/room,
## not a scene node or shadow caster per file, vent or slat. No collision.
const SHADER := preload("res://shaders/after_hours_fixtures.gdshader")
const CARDS := [Color("#ada080"), Color("#878d7e"), Color("#bba888"), Color("#8e735a"),
	Color("#607772"), Color("#745851"), Color("#a59676"), Color("#555e53")]
# Top planes and next shelf undersides measured in archive_shelf.glb, unscaled.
const PANS := [[.1074,.3478], [.3919,.6277], [.6715,.9166], [.9605,1.2325],
	[1.2764,1.6194], [1.6637,2.0161]]
static var _paint: ShaderMaterial
static var _profiles := {}
static var _cube: Array = []
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _i := PackedInt32Array()
var _c := PackedColorArray()

func _block(p: Vector3, size: Vector3, tint: Color, glow := 0.0, frame := Basis.IDENTITY) -> void:
	if _cube.is_empty():
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		_cube = box.get_mesh_arrays()
	var index := _v.size()
	var vertices: PackedVector3Array = _cube[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _cube[Mesh.ARRAY_NORMAL]
	var color := tint.srgb_to_linear()
	color.a = glow
	for j in vertices.size():
		_v.append(p + frame * (vertices[j] * size))
		_n.append(frame * normals[j])
		_c.append(color)
	for j in _cube[Mesh.ARRAY_INDEX]:
		_i.append(j + index)

func _bake() -> ArrayMesh:
	if not _paint:
		_paint = ShaderMaterial.new()
		_paint.shader = SHADER
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _v
	data[Mesh.ARRAY_INDEX] = _i
	data[Mesh.ARRAY_NORMAL] = _n
	data[Mesh.ARRAY_COLOR] = _c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.surface_set_material(0,_paint)
	return mesh

static func _mount(parent: Node3D, mesh: ArrayMesh, title: String, cut: float) -> void:
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = cut
	instance.visibility_range_end_margin = 1.5
	parent.add_child(instance)

static func dress_models(floor_node: Node3D, bp: FloorBlueprint) -> void:
	# Read actual, fitted props rather than the blueprint: unsatisfied surfaces
	# never acquire a free-standing display. Scale and pivot stay on the GLB.
	for prop in floor_node.get_children():
		if not prop is Node3D:
			continue
		var model := prop.get_node_or_null("Model") as Node3D
		if not model:
			continue
		var kind := ""
		for id in ["archive_shelf", "computer_monitor", "server_rack", "office_desk_alt"]:
			if model.scene_file_path.ends_with("/" + id + ".glb"):
				kind = id
		if kind.is_empty():
			continue
		var cell := bp.world_to_cell(prop.position)
		var variant := posmod(cell.x * 5 + cell.y * 7 + bp.floor_number, 6)
		if kind == "office_desk_alt":
			_tone_desk(model,variant)
			var has_display := false
			for other in bp.furniture:
				if other.get("asset_id", "") != "computer_monitor":
					continue
				var local: Vector3 = prop.transform.affine_inverse() * Vector3(other.pos)
				if absf(local.x) < .35 and absf(local.z)<.30:
					has_display = true
					break
			if not has_display:
				continue
		var key := kind + str(variant)
		if not _profiles.has(key):
			var fixture := new()
			match kind:
				"archive_shelf": fixture._records(variant)
				"office_desk_alt": fixture._keyboard()
				"computer_monitor": fixture._monitor(variant)
				"server_rack": fixture._rack(variant)
			_profiles[key] = fixture._bake()
		_mount(model, _profiles[key], "NightShiftDetail", 30.0 if kind != "computer_monitor" else 15.0)

static var _desk_enamels := {}

static func _tone_desk(model: Node3D, variant: int) -> void:
	# Avoid bright, identical white pedestals. Keep baked texture maps and
	# duplicate just three material variants, never editing the shared GLB.
	for part in model.find_children("*","MeshInstance3D",true,false):
		var surface := part as MeshInstance3D
		var source := surface.get_active_material(0) as StandardMaterial3D
		if not source:
			continue
		var slot := variant % 3
		var key := str(source.get_instance_id()) + "/" + str(slot)
		if not _desk_enamels.has(key):
			var finish := source.duplicate() as StandardMaterial3D
			finish.albedo_color *= [Color("#a4aaa1"),Color("#b6ac97"),Color("#979f97")][slot]
			finish.roughness = maxf(finish.roughness, .62)
			_desk_enamels[key] = finish
		surface.set_surface_override_material(0,_desk_enamels[key])

func _keyboard() -> void:
	# Slim graphite keyboard and wrist mat on the actual .700 m desk top.
	var mat := Vector3(-.115,.702,.112)
	_block(mat,Vector3(.722,.004,.268),Color("#43524b"))
	var center := mat + Vector3(-.079,.010,-.016)
	_block(center,Vector3(.462,.016,.154),Color("#303635"))
	for row in 4:
		for col in 12:
			if row == 3 and col in [4,5,6,7]:
				continue
			var bar := row == 3 and col == 3
			var p := center + Vector3(-.198+col*.036+(.072 if bar else 0.0),.010,-.048+row*.032)
			_block(p,Vector3(.174 if bar else .030,.006,.025), Color("#988f7b") if col>9 else Color("#727774"))
	_block(mat+Vector3(.226,.010,.0),Vector3(.073,.019,.105),Color("#3d4141"))
	_block(mat+Vector3(.226,.020,-.018),Vector3(.009,.005,.026),Color("#8a8679"))

func _records(variant: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7383 + variant * 919
	for row in PANS.size():
		var base := float(PANS[row][0])
		var clearance := float(PANS[row][1]) - base
		var x := -.589 + rng.randf_range(0.0, .15)
		var wide := (row + variant) % 3 != 1
		while x < .49:
			var width := rng.randf_range(.24,.36) if wide else rng.randf_range(.064,.105)
			if x + width > .589:
				break
			var h := clearance * rng.randf_range(.66,.92)
			var front := rng.randf_range(.15,.234)
			var center := Vector3(x + width*.5, base+h*.5, front)
			var shade: Color = CARDS[rng.randi_range(0, CARDS.size()-1)]
			_block(center - Vector3(0,0,.17), Vector3(width,h,.34), shade)
			if wide:
				_block(center + Vector3(0,h*.37,.002), Vector3(width+.008,h*.18,.018), shade.lightened(.11))
				_block(center + Vector3(0,-.018,.005), Vector3(.102,.054,.01), Color("#d9cdad"))
				_block(center + Vector3(0,-.016,.011), Vector3(.057,.012,.003), Color("#464a45"))
			else:
				_block(center + Vector3(0,h*.15,.002), Vector3(width*.64,h*.46,.006), Color("#d1c6a7"))
				_block(center + Vector3(0,-h*.33,.002), Vector3(width*.82,.014,.007), Color("#383e3a"))
			# Front and rear both read as physical archive boxes on open shelving.
			var back := center - Vector3(0,0,.342)
			_block(back,Vector3(width*.59,.049,.006),Color("#bcb293"))
			_block(back-Vector3(0,0,.005),Vector3(width*.32,.012,.005),Color("#45453f"))
			x += width + rng.randf_range(.009,.038)
			if rng.randf()<.18:
				x += .17

func _monitor(variant: int) -> void:
	# Registration screen, directly inside the display bezel.
	_block(Vector3(0,.313,.013), Vector3(.588,.326,.0015), Color("#243338"), .16)
	var colour := Color("#a8c6b3") if variant % 3 else Color("#d2b88d")
	_block(Vector3(0,.451,.014), Vector3(.55,.023,.001), colour, .28)
	for i in 7:
		var length := .045 + .025 * posmod(i*7 + variant * 3, 12)
		_block(Vector3(-.222 + length*.5, .405-i*.033, .014), Vector3(length,.008,.001), colour, .42)
		_block(Vector3(.214,.405-i*.033,.014), Vector3(.046,.008,.001), colour, .24)
	_block(Vector3(-.258,.202,.014), Vector3(.006,.026,.001), Color("#ddc483"), .58)

func _rack(variant: int) -> void:
	for end in [-1.0, 1.0]:
		for row in 10:
			var y := .245 + row*.173
			_block(Vector3(0,y,end*.597), Vector3(.468,.132,.009), Color("#304045"))
			_block(Vector3(0,y+.038,end*.603), Vector3(.452,.015,.005), Color("#718080"))
			for j in 5:
				var lit := posmod(variant+row*3+j,5)
				var status := Color("#d69958") if lit==1 else Color("#6caf9a")
				_block(Vector3(-.19+j*.035,y-.012,end*.604),Vector3(.021,.020,.004),status,.11 if lit==0 else .76)
			_block(Vector3(.135,y-.012,end*.604),Vector3(.124,.034,.004),Color("#aeb5ab"),.09)

static func dress_walls(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary]) -> void:
	if bp.theme_id not in ["OFFICE","COMMERCIAL","SAFE_FLOOR","ARCHIVE","DATACENTER"] or room.has("armoury"):
		return
	var fixture := new()
	var wood := Color("#53483e") if bp.theme_id in ["COMMERCIAL", "SAFE_FLOOR"] else Color("#434c47")
	var panel_count := 0
	var row_counts := {}
	for j in walls.size():
		var src: Dictionary = walls[j]
		var yaw: float = src.yaw
		var basis := Basis(Vector3.UP,yaw)
		# Wall samples are already 48 mm inside the room.
		var origin: Vector3 = src.at - basis.z*.048
		var width := bp.cell_size - .003
		fixture._block(origin + basis * Vector3(0,.072,.015),Vector3(width,.144,.032),wood,0.0,basis)
		fixture._block(origin + basis * Vector3(0,.143,.019),Vector3(width,.013,.034),wood.lightened(.23),0.0,basis)
		if bp.theme_id not in ["OFFICE","COMMERCIAL","SAFE_FLOOR"] or room.room_type == "supply_warehouse":
			continue
		# Do not cover the room sign, clock, department board, a high cabinet,
		# interactive hardware or a stair/door opening. Only a few contiguous bays.
		if src.get("story_bay",false) or j <= 2 or j == walls.size()-1 or j == walls.size()*2/3 or panel_count >= 8:
			continue
		if int(row_counts.get(yaw,0)) >= 2:
			continue
		if not is_equal_approx(yaw,float(walls[j-1].yaw)):
			continue
		if not _clear(bp,room,origin,basis,width):
			continue
		fixture._bay(origin,basis,width, bp.theme_id, panel_count + int(room.id))
		panel_count += 1
		row_counts[yaw] = int(row_counts.get(yaw,0)) + 1
	_mount(parent, fixture._bake(), "WallDress_%02d" % room.id, 42.0)

static func _clear(bp: FloorBlueprint, room: Dictionary, origin: Vector3, axes: Basis, width: float) -> bool:
	for obj in bp.interactables:
		var local := axes.inverse() * (Vector3(obj.pos)-origin)
		if absf(local.x)<width*.60 and absf(local.z)<.72:
			return false
	for obj in bp.furniture:
		if obj.room_id != room.id or (obj.get("height",1.5)<1.07 and obj.pos.y<.5):
			continue
		var p := axes.inverse() * (Vector3(obj.pos)-origin)
		if absf(p.x)<width*.58 and absf(p.z)<.62:
			return false
	return true

func _bay(origin: Vector3, axes: Basis, width: float, theme: String, variant: int) -> void:
	# A sealed interior light well with real slats, rails, woven tapes and sill.
	# The blind silhouette is intentionally a little different in each bay.
	var warm := theme != "OFFICE"
	var trim := Color("#695744") if warm else Color("#485650")
	var glass := Color("#bea076") if warm else Color("#869f9b")
	var blind := Color("#98815e") if warm else Color("#77847d")
	var w := minf(width-.16,2.16)
	var low := 1.178 if theme == "COMMERCIAL" else 1.045
	var h := 2.425 - low
	var mid := (low + 2.425)*.5
	_block(origin + axes*Vector3(0,mid,.021),Vector3(w,h,.048),trim,0,axes)
	_block(origin + axes*Vector3(0,mid,.047),Vector3(w-.09,h-.09,.008),glass,.28 if warm else .24,axes)
	for side in [-1.0,1.0]:
		_block(origin + axes*Vector3(side*(w*.5-.027),mid,.05),Vector3(.055,h,.091),trim,0,axes)
		_block(origin + axes*Vector3(side*w*.32,mid,.085),Vector3(.013,h-.08,.008),trim,0,axes)
	_block(origin + axes*Vector3(0,low,.07),Vector3(w+.05,.049,.15),trim.lightened(.16),0,axes)
	_block(origin + axes*Vector3(0,2.402,.043),Vector3(w,.075,.092),trim,0,axes)
	var tilt := -.44 - float(variant % 3)*.115
	var step := (h-.12)/14.0
	for j in 14:
		var y := 2.32 - step*j
		_block(origin+axes*Vector3(0,y,.069),Vector3(w-.105,.032,.052),blind,0,axes*Basis(Vector3.RIGHT,tilt))

static func audit_columns(parent: Node3D, bp: FloorBlueprint, walls: Array[Dictionary]) -> void:
	# The original cover silhouettes stay authoritative. Narrow, flush bronze
	# reveals stop well below the ceiling, away from stairs and breaker cues.
	var fixture := new()
	var bronze := Color("#957657")
	var dark := Color("#353f3c")
	var height := bp.ceiling_height
	for prop in bp.furniture:
		if prop.kind != "pool_pillar": continue
		for face in 4:
			var frame := Basis(Vector3.UP, face * PI * .5)
			var width: float = prop.size.x if face % 2 == 0 else prop.size.y
			var depth: float = prop.size.y if face % 2 == 0 else prop.size.x
			var origin := Vector3(prop.pos) + frame.z * depth*.5
			fixture._block(origin+frame*Vector3(0,.134,.011),Vector3(width,.27,.027),dark,0,frame)
			fixture._block(origin+frame*Vector3(0,.272,.016),Vector3(width,.023,.037),bronze,0,frame)
			for side in [-1.0,1.0]:
				var pos := origin + frame*Vector3(side*(width*.5-.078),height*.5,.006)
				fixture._block(pos,Vector3(.087,height-.55,.017),dark,0,frame)
				fixture._block(pos+frame.z*.011,Vector3(.016,height-.62,.010),bronze,.10,frame)
			fixture._block(origin+frame*Vector3(0,height-.185,.011),Vector3(width,.368,.028),dark,0,frame)
			fixture._block(origin+frame*Vector3(0,height-.383,.016),Vector3(width,.032,.038),bronze,0,frame)
	for wall in walls:
		var frame := Basis(Vector3.UP,wall.yaw)
		var origin := Vector3(wall.at) - frame.z*.048
		if height < 3.3 or not _clear(bp,bp.rooms[0],origin,frame,bp.cell_size): continue
		var span := bp.cell_size - .064
		var h := height - 2.81
		fixture._block(origin+frame*Vector3(0,height-h*.5-.14,.011),Vector3(span,h,.036),dark,0,frame)
		for j in 5:
			var pos := origin+frame*Vector3((j-2)*span*.18,height-h*.5-.14,.042)
			fixture._block(pos,Vector3(span*.096,h*.87,.049),bronze.darkened(.32),0,frame)
			fixture._block(pos+frame.z*.028,Vector3(.022,h*.76,.015),Color("#cfb277"),.14,frame)
	_mount(parent,fixture._bake(),"AuditBronzework",85.0)
