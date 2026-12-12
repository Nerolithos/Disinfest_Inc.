extends Node3D
## The keyed corridor portal only; PhysicalStairwell owns its separate doors.
## Local +Z enters the stair room. The root is the existing 1.35 m hand-reach
## reference; frame and leaf origins sit at the floor. Decorative parts are
## batched per moving piece so their detail does not cost one draw per screw.

const FINISH := preload("res://shaders/fire_door_finish.gdshader")
const ENAMEL := 0
const STEEL := 1
const GLASS := 2
const LIGHT := 3
# At a 0.25 m Recast pitch the nominal 1.49 m opening can lose its last
# walkable voxel to a 0.5 m agent erosion. Use a real pair of 900 mm leaves.
const WIDTH := .90
const PIVOT := WIDTH-.089
const OUTER := WIDTH+.076
const PUSH := .09
const BAR_Y := 1.20
const HEIGHT := 2.24
const DEPTH := .068
const TRIM := Color("#465456")
const GASKET := Color("#252b2e")
const HIGHLIGHT := Color("#c0c5b9")
const WHITE := Color("#edffec")
const ENAMEL_RED := Color("#99483c")
const DARK_RED := Color("#612d29")

static var _cube: Array = []
static var _paint: ShaderMaterial
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _i := PackedInt32Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _light_floor := .23
var _height := HEIGHT
var leaves: Array[StaticBody3D] = []
var frame: StaticBody3D
var span := 0.
var swing_side := 1.0
var travel := 0.0:
	set(value):
		travel = clampf(value,0.,1.)
		var turn := swing_side * PI * .5 * smoothstep(0.,1.,travel)
		for j in leaves.size():
			leaves[j].rotation.y = -turn if j == 0 else turn


static func aperture(bp: FloorBlueprint, door: Dictionary) -> Dictionary:
	# FloorGenerator tags one tile even when a passage is two tiles wide.
	# Follow only the contiguous threshold sharing this room, not a cross
	# corridor. Place the sill at its room boundary, leaving bends intact.
	var seat: Vector2i = door.cell
	var side := Vector2i.RIGHT if door.horizontal else Vector2i.DOWN
	var inward := Vector2i.DOWN if door.horizontal else Vector2i.RIGHT
	var inner := seat+inward
	if bp.get_room_at(inner.x,inner.y)!=door.room_a:
		inward = -inward
	var cells: Array[Vector2i] = [seat]
	for heading: int in [-1,1]:
		var next := seat+side*heading
		while bp.get_cell(next.x,next.y) in [FloorBlueprint.CellType.CORRIDOR,FloorBlueprint.CellType.DOOR]:
			var neighbour := next+inward
			if bp.get_room_at(neighbour.x,neighbour.y)!=door.room_a:
				break
			cells.append(next)
			next += side*heading
	var center := Vector3.ZERO
	for tile in cells:
		center += bp.cell_to_world(tile)
	var normal := Vector3(inward.x,0.,inward.y)
	center = center / cells.size() + normal * (bp.cell_size*.5-.154)
	return {"center":center,"normal":normal,"width":cells.size()*bp.cell_size,"cells":cells,"inward":inward}


func fit(bp: FloorBlueprint, plan: Dictionary, nav: NavigationRegion3D, top: float) -> void:
	position = plan.center + Vector3.UP*1.35
	rotation.y = atan2(plan.normal.x,plan.normal.z)
	span = plan.width
	# Only the fixed jambs and opaque sidelights go into the navigation bake.
	# The live moving leaves, while solid, must not sever the unlocked path.
	frame = StaticBody3D.new()
	frame.name = "StairAccessPortal"
	nav.add_child(frame)
	frame.global_transform = global_transform
	frame.global_position.y -= 1.35
	var front := -.154
	var rear := .154
	var floor_no := bp.floor_number+1
	_height = minf(HEIGHT,top-.225)
	_light_floor = .024 if bp.theme_id=="SURREAL" else .245
	var depth := rear-front
	var middle := (front+rear)*.5
	for side: float in [-1.,1.]:
		var jamb := Vector3(side*(WIDTH+.042),_height*.5,middle)
		var jamb_size := Vector3(.068,_height,depth)
		_block(jamb,jamb_size,TRIM,STEEL)
		_collision(frame,jamb,jamb_size)
		# Compressible intumescent returns seat against the leaf edges;
		# the narrow gasket line is a solid, not a slot into the next room.
		_block(Vector3(side*(WIDTH+.004),_height*.5,0),Vector3(.008,_height,.064),GASKET)
		_collision(frame,Vector3(side*(WIDTH+.004),_height*.5,0),Vector3(.008,_height,.064))
	var head := Vector3(0.,(_height+top)*.5,middle)
	var head_size := Vector3(2.*OUTER,top-_height,depth)
	_block(head,head_size,TRIM)
	_collision(frame,head,head_size)
	for face: float in [-1.,1.]:
		var edge := front if face<0. else rear
		for side: float in [-1.,1.]:
			_block(Vector3(side*(WIDTH+.051),_height*.5,edge+face*.008),Vector3(.084,_height,.016),TRIM,STEEL)
			_block(Vector3(side*(WIDTH+.020),_height*.5,edge+face*.018),Vector3(.008,_height,.005),Color("#879391"),STEEL)
		_block(Vector3(0,_height+.041,edge+face*.008),Vector3(2.*OUTER+.036,.082,.016),TRIM,STEEL)
		_block(Vector3(0,_height+.009,edge+face*.018),Vector3(2.*WIDTH+.046,.009,.005),Color("#879391"),STEEL)
		_sign(frame,floor_no,edge,face,minf(top-.122,_height+.2))
	_wings(top)
	_bake(frame,"SteelRevealsAndSigns")
	for side: float in [-1.,1.]:
		_leaf(side)


func _leaf(side: float) -> void:
	var body := StaticBody3D.new()
	body.name = "LeftFireLeaf" if side<0. else "RightFireLeaf"
	body.position = Vector3(side*PIVOT,-1.35,0.)
	add_child(body)
	leaves.append(body)
	var mid := Vector3(side*(WIDTH*.5-PIVOT),_height*.5,0.)
	_collision(body,mid,Vector3(WIDTH,_height,DEPTH))
	_block(mid,Vector3(WIDTH,_height,DEPTH),DARK_RED)
	for face: float in [-1.,1.]:
		# A lapped rubber astragal belongs to one leaf, never a fixed post
		# at the centre. The soft lip covers the exact contact plane where
		# two touching physics boxes can otherwise miss a centreline ray.
		if side<0.:
			var seam := Vector3(PIVOT,_height*.5,face*.038)
			var lip := Vector3(.018,_height,.008)
			_block(seam,lip,GASKET)
			_collision(body,seam,lip)
		# Folded powder-coated face, rebated seam, metal strike and kickplate.
		_panel(side,face,WIDTH*.5,_height*.5,.035,WIDTH-.018,_height-.016,.004,ENAMEL_RED)
		_panel(side,face,.014,_height*.5,.038,.018,_height-.018,.005,TRIM,STEEL)
		_panel(side,face,.027,_height*.5,.038,.004,_height-.018,.004,Color("#b86d57"))
		_panel(side,face,WIDTH*.5,.173,.04,WIDTH-.069,.285,.006,Color("#747e7c"),STEEL)
		_panel(side,face,WIDTH*.5,.316,.043,WIDTH-.069,.006,.004,HIGHLIGHT,STEEL)
		for x: float in [.052,WIDTH-.052]:
			for y: float in [.053,.291]:
				_panel(side,face,x,y,.045,.011,.011,.005,TRIM,STEEL)
		# Wired privacy lights in raised stainless channel, not punched holes.
		var low := maxf(1.31,BAR_Y+.16)
		var high := _height-.235
		var cy := (low+high)*.5
		var h := high-low
		_panel(side,face,.286,cy,.042,.234,h,.010,DARK_RED)
		_panel(side,face,.286,cy,.049,.211,h-.020,.006,Color("#a5aaa1"),STEEL)
		_panel(side,face,.286,cy,.053,.18,h-.054,.005,GASKET)
		_panel(side,face,.286,cy,.056,.161,h-.072,.004,Color("#93b6a9"),GLASS,_light_floor*2.3)
		_panel(side,face,.286,low+.011,.047,.24,.018,.02,HIGHLIGHT,STEEL)
		for y: float in [low+.036,high-.036]:
			for x: float in [.188,.384]:
				_panel(side,face,x,y,.054,.009,.009,.004,TRIM,STEEL)
		# Closer head, inset arm and knuckle plates. All belong to one leaf.
		_panel(side,face,WIDTH-.20,_height-.118,.047,.274,.079,.021,TRIM,STEEL)
		_panel(side,face,WIDTH-.20,_height-.109,.06,.258,.055,.006,Color("#8a928e"),STEEL)
		_panel(side,face,WIDTH-.279,_height-.061,.060,.02,.041,.009,TRIM,STEEL)
		_panel(side,face,WIDTH-.35,_height-.044,.061,.166,.013,.01,HIGHLIGHT,STEEL)
		for y: float in [.22,_height*.49,_height-.244]:
			_panel(side,face,WIDTH-.049,y,.039,.058,.104,.005,Color("#6f7976"),STEEL)
			_panel(side,face,WIDTH-.021,y,.043,.014,.109,.006,HIGHLIGHT,STEEL)
		_panel(side,face,.438,BAR_Y,.041,.812,.126,.008,DARK_RED)
		_panel(side,face,.438,BAR_Y,.05,.794,.100,.016,TRIM,STEEL)
		for x: float in [.079,.797]:
			_panel(side,face,x,BAR_Y,.057,.064,.122,.016,Color("#87938d"),STEEL)
		_panel(side,face,.412,BAR_Y,.071,.781,.082,.026,TRIM,STEEL)
		_panel(side,face,.412,BAR_Y,PUSH-.004,.768,.057,.008,Color("#bfc5bc"),STEEL)
		_panel(side,face,.412,BAR_Y+.027,PUSH-.002,.764,.005,.005,Color("#e4e0cf"),STEEL)
		# A small enamel identification plate, carried by the active leaf.
		if side==face:
			_panel(side,face,.648,1.525,.041,.191,.202,.006,Color("#ede4bf"),STEEL)
			_panel(side,face,.648,1.529,.046,.17,.18,.005,Color("#74352d"))
			_text(body,Vector3(side*(.648-PIVOT),1.53,face*.052),face,"FIRE\nDOOR",.000435)
		else:
			# The reader changes only on a valid credential, not mere proximity.
			_panel(side,face,.648,1.51,.046,.155,.231,.018,DARK_RED)
			_panel(side,face,.648,1.51,.064,.139,.215,.020,TRIM,STEEL)
			_panel(side,face,.648,1.51,.077,.122,.196,.008,GASKET)
			_panel(side,face,.648,1.582,.083,.094,.018,.005,WHITE,4,1.3)
			_panel(side,face,.648,1.483,.083,.079,.051,.004,HIGHLIGHT,STEEL)
			_panel(side,face,.648,1.493,.086,.079,.009,.003,TRIM)
	_bake(body,"EnamelWireGlassAndPushPad")


func open_away_from(actor: Node) -> void:
	if travel>0.:
		return
	if is_instance_valid(actor) and actor is Node3D:
		swing_side = -1. if to_local(actor.global_position).z>0. else 1.
	for leaf in leaves:
		leaf.get_node("EnamelWireGlassAndPushPad").set_instance_shader_parameter("granted",1.)
	var swing := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	swing.tween_property(self,"travel",1.,.46)


func _wings(top: float) -> void:
	# Pressed side returns close the full two-lane opening. These are fixed
	# colliding panels, never a transparent or disappearing corner patch.
	var wing := span*.5-OUTER
	var glass_h := minf(top-.6,1.83)
	for side: float in [-1.,1.]:
		var x := side*(OUTER+wing*.5)
		var at := Vector3(x,top*.5,0.)
		var dims := Vector3(wing,top,.286)
		_block(at,dims,Color("#727a72"))
		_collision(frame,at,dims)
		for face: float in [-1.,1.]:
			_block(Vector3(x,.104,face*.146),Vector3(wing,.208,.01),TRIM,STEEL)
			_block(Vector3(x,.214,face*.146),Vector3(wing,.012,.012),Color("#aca593"),STEEL)
			_block(Vector3(side*(span*.5-.035),top*.5,face*.153),Vector3(.07,top,.026),TRIM,STEEL)
			if wing<.54:
				continue
			# On wide shared corridors repeat full cassettes, not one
			# seven-metre-wide grille.
			var modules := maxi(1,roundi(wing/1.37))
			var pitch := wing/modules
			for module in modules:
				_infill(side*(OUTER+pitch*(module+.5)),pitch,face,glass_h)


func _infill(x: float, wing: float, face: float, glass_h: float) -> void:
	# Deep inset borrowed lights, with an opaque wired glass backing.
	var high := glass_h+.30
	var pane_y := (high+.85)*.5
	var pane_h := high-.85
	_block(Vector3(x,pane_y,.15*face),Vector3(wing-.27,pane_h,.018),TRIM,STEEL)
	_block(Vector3(x,pane_y,.162*face),Vector3(wing-.342,pane_h-.072,.012),GASKET)
	_block(Vector3(x,pane_y,.171*face),Vector3(wing-.378,pane_h-.10,.008),Color("#708c84"),GLASS,_light_floor*.86)
	_block(Vector3(x,pane_y,.182*face),Vector3(.044,pane_h,.025),TRIM,STEEL)
	_block(Vector3(x,.858,.177*face),Vector3(wing-.223,.032,.068),Color("#828b83"),STEEL)
	_block(Vector3(x,.52,.15*face),Vector3(wing-.28,.244,.021),TRIM)
	for j in 5:
		_block(Vector3(x,.432+j*.044,.174*face),Vector3(wing-.317,.022,.03),Color("#899189"),STEEL,-1.,Basis(Vector3.RIGHT,face*.50))


func _panel(side: float, face: float, x: float, y: float, offset: float, w: float,
		h: float, depth: float, tint: Color, kind:=ENAMEL, glow:=-1.) -> void:
	_block(Vector3(side*(x-PIVOT),y,offset*face),Vector3(w,h,depth),tint,kind,glow)


func _sign(parent: Node3D, floor_no: int, edge: float, face: float, y: float) -> void:
	var mount := Vector3(0.,y,edge+face*.043)
	_block(mount,Vector3(1.25,.236,.086),GASKET,STEEL)
	var lens := mount+Vector3(0,0,face*.047)
	_block(lens,Vector3(1.222,.209,.012),Color("#11744c"),LIGHT,1.35)
	_block(lens+Vector3(.403*face,0,.007*face),Vector3(.356,.205,.006),Color("#0f543f"),LIGHT,1.0)
	var ink := lens+Vector3(0,0,face*.013)
	# Running figure, jamb and upward arrow: geometry is legible from both
	# sides, never double-sided text that reads backwards from the landing.
	_line(ink,face,Vector2(-.568,-.071),Vector2(-.568,.071),.012)
	_line(ink,face,Vector2(-.568,.071),Vector2(-.51,.071),.012)
	_line(ink,face,Vector2(-.568,-.071),Vector2(-.515,-.071),.012)
	_line(ink,face,Vector2(-.493,-.068),Vector2(-.460,-.027),.017)
	_line(ink,face,Vector2(-.460,-.027),Vector2(-.415,-.038),.017)
	_line(ink,face,Vector2(-.415,-.038),Vector2(-.405,-.071),.015)
	_line(ink,face,Vector2(-.460,-.027),Vector2(-.441,.027),.029)
	_line(ink,face,Vector2(-.489,.005),Vector2(-.472,.031),.012)
	_line(ink,face,Vector2(-.472,.031),Vector2(-.445,.027),.014)
	_line(ink,face,Vector2(-.442,.025),Vector2(-.418,.00),.013)
	_line(ink,face,Vector2(-.418,.00),Vector2(-.394,.01),.012)
	_line(ink,face,Vector2(-.433,.057),Vector2(-.428,.062),.028)
	_line(ink,face,Vector2(-.292,-.063),Vector2(-.292,.065),.022)
	_line(ink,face,Vector2(-.343,.017),Vector2(-.292,.068),.022)
	_line(ink,face,Vector2(-.292,.068),Vector2(-.241,.017),.022)
	_text(parent,ink+Vector3(-.005*face,0,.002*face),face,"EXIT",.00181)
	_text(parent,ink+Vector3(.402*face,0,.002*face),face,"%02dF" % floor_no,.0015)


func _line(at: Vector3, face: float, a: Vector2, b: Vector2, width: float) -> void:
	var v := (a+b)*.5
	_block(at+Vector3(v.x*face,v.y,0),Vector3(a.distance_to(b)+width*.4,width,.003),
		WHITE,LIGHT,1.2,Basis(Vector3.BACK,(b-a).angle()*face))


func _text(parent: Node3D, at: Vector3, face: float, words: String, px: float) -> void:
	var lab := Label3D.new()
	lab.name = ("ExitLegend" if words=="EXIT" else "StoreyLegend") + ("Inner" if face>0. else "Outer")
	if words.begins_with("FIRE"):
		lab.name = "FirePlate"
	lab.text = words
	lab.position = at
	lab.rotation.y = 0. if face>0. else PI
	lab.font_size = 96
	lab.pixel_size = px
	lab.outline_size = 0
	lab.modulate = WHITE if not words.begins_with("FIRE") else Color("#e1d9be")*clampf(_light_floor*3.5,.16,1.)
	lab.modulate.a = 1.
	lab.double_sided = false
	lab.shaded = false
	parent.add_child(lab)


func _collision(body: StaticBody3D, p: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = p
	body.add_child(collider)


func _block(p: Vector3, size: Vector3, tint: Color, kind:=ENAMEL, glow:=-1., basis3:=Basis.IDENTITY) -> void:
	if _cube.is_empty():
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE
		_cube = cube.get_mesh_arrays()
	var start := _v.size()
	var points: PackedVector3Array = _cube[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _cube[Mesh.ARRAY_NORMAL]
	var linear := tint.srgb_to_linear()
	var channels := Vector2(kind,glow if glow>=0. else _light_floor)
	for j in points.size():
		_v.append(p + basis3 * (points[j] * size))
		_n.append(basis3 * normals[j])
		_c.append(linear)
		_uv.append(channels)
	for j in _cube[Mesh.ARRAY_INDEX]:
		_i.append(j+start)


func _bake(parent: Node, label: String) -> MeshInstance3D:
	if not _paint:
		_paint = ShaderMaterial.new()
		_paint.shader = FINISH
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_INDEX] = _i
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,_paint)
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = mesh
	parent.add_child(piece)
	_v.clear()
	_i.clear()
	_n.clear()
	_c.clear()
	_uv.clear()
	return piece
