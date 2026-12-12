extends "res://src/rendering/AfterHoursFixtures.gd"
## Original, batched visual dressing. Never adds support surfaces, a second
## source of pickup positions, collision bodies or shadow atlas entries.
const RACK_PATH := "res://assets/models/polyhaven/storage_rack/worn_metal_rack_1k.gltf"
const TRIM := Color("#554936")
const DAIRY := Color("#ead9ae")
const VERDIGRIS := Color("#426559")
const INK := Color("#1a2726")
const SERVICE := ["01     COFFEE", "02     LUNCH", "03     SOUP"]

# Revolve a bottom-to-top section, with a separate normal at every crease.
func _turn(at: Vector3, section: Array[Vector2], tint: Color, glow := 0.0, segments := 16) -> void:
	var coat := tint.srgb_to_linear()
	coat.a = glow
	for j in range(section.size()-1):
		var side := (section[j+1]-section[j]).normalized()
		var first := _v.size()
		for i in segments:
			var a := TAU * float(i)/float(segments)
			var radial := Vector3(cos(a),0,sin(a))
			var normal := radial * side.y - Vector3.UP * side.x
			for v in [section[j],section[j+1]]:
				_v.append(at + radial * float(v.x) + Vector3.UP * float(v.y))
				_n.append(normal)
				_c.append(coat)
			var s := first + i*2
			var t := first + ((i+1) % segments)*2
			if section[j].x > 0.0:
				_i.append_array([s,t,s+1])
			if section[j+1].x > 0.0:
				_i.append_array([s+1,t,t+1])

static func _letter(parent: Node3D, at: Vector3, frame: Basis, copy: String, size: float, tint: Color) -> void:
	var label := Label3D.new()
	label.name = "EnamelLettering"
	label.position = at
	label.basis = frame
	label.text = copy
	label.font_size = 56
	label.pixel_size = size/56.0
	label.outline_size = 0
	label.modulate = tint
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 27.0
	parent.add_child(label)

# Downward-only, short-range practicals: no spill around corners. Cut
# them with the physical pendants in tactical view and fade at distance.
static func _pool(parent: Node3D, p: Vector3, energy: float) -> void:
	var light := SpotLight3D.new()
	light.name = "PracticalSpill"
	light.light_color = Color("#ffc887")
	light.light_energy = energy
	light.spot_range = 2.59
	light.spot_angle = 37
	light.spot_angle_attenuation = .74
	light.spot_attenuation = 1.2
	light.position = p
	light.rotation.x = -PI*.5
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 14.0
	light.distance_fade_length = 5.0
	parent.add_child(light)

# South, east and west counters are the fallback when a stair, an
# opening or tall equipment occupies the preferred service wall.
static func _service_wall(bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary]) -> Array[int]:
	var faces := {}
	var best: Array[int] = []
	# Reserve the sign and clock bays. Never span an opening.
	for j in range(3,walls.size()-1):
		var w: Dictionary = walls[j]
		var facing := Basis(Vector3.UP,float(w.yaw))
		if not _clear(bp,room,w.at-facing.z*.048,facing,bp.cell_size):
			continue
		if not faces.has(w.yaw):
			faces[w.yaw] = []
		faces[w.yaw].append(j)
	for yaw in faces:
		var available := mini(faces[yaw].size(),SERVICE.size())
		if available > best.size() or (available == best.size() and is_zero_approx(yaw)):
			best.assign(faces[yaw].slice(0,available))
	return best

static func _nearest_seat(bp: FloorBlueprint, id: int, spot: Vector3, axes: Basis, fallback: float) -> float:
	var facing := fallback
	var nearest := 1.72
	for chair in bp.furniture:
		if chair.room_id != id or chair.kind != "lounge_chair":
			continue
		var relative := axes.inverse()*(Vector3(chair.pos)-spot)
		if absf(relative.z) < .43 or absf(relative.x) > .84:
			continue
		var d := Vector2(relative.x,relative.z).length()
		if d < nearest:
			nearest = d
			facing = signf(relative.z)
	return facing

static func canteen(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary], overhead: Array[Node3D]) -> void:
	var room_set := new()
	var ceiling := new()
	var pendants := Node3D.new()
	pendants.name = "LunchPendants_%02d" % room.id
	parent.add_child(pendants)
	overhead.append(pendants)
	var counters := _service_wall(bp,room,walls)
	var lit_table := false
	for j in walls.size():
		var w: Dictionary = walls[j]
		var axes := Basis(Vector3.UP,float(w.yaw))
		var anchor: Vector3 = w.at - axes.z*.048
		room_set._tile_base(anchor,axes,bp.cell_size)
		if bp.ceiling_height >= 2.80 and j in counters:
			room_set._counter(pendants,anchor,axes,bp.cell_size,counters.find(j))
	var floor_node := parent.get_parent()
	if floor_node.has_method("_placement_surface_at"):
		for f in bp.furniture:
			if f.room_id != room.id or f.get("asset_id","") != "conference_table":
				continue
			var support: Dictionary = floor_node.call("_placement_surface_at",f.pos,int(room.id),.30)
			if support.is_empty() or float(support.height) < .59:
				continue
			var extents: AABB = support.bounds
			var frame: Transform3D = support.frame
			if extents.size.x < 1.58 or extents.size.z < .78:
				continue
			var middle := frame * extents.get_center()
			if not lit_table and bp.ceiling_height > 2.9:
				_pool(pendants,Vector3(middle.x,2.13,middle.z),1.34)
				lit_table = true
			middle.y = support.height
			for side: float in [-1.0,1.0]:
				var spot := middle + frame.basis.x * side*extents.size.x*.275
				var seated := _nearest_seat(bp,int(room.id),spot,frame.basis,-side)
				spot += frame.basis.z*.103*seated
				var facing := frame.basis * Basis(Vector3.UP, (.0 if seated > 0 else PI) + side*.046)
				room_set._service(spot,facing,side < 0)
				if bp.ceiling_height > 2.9:
					ceiling._pendant(Vector3(spot.x,2.23,spot.z),bp.ceiling_height,side < 0)
	_mount(parent,room_set._bake(),"AfterLunch_%02d" % room.id,36.0)
	if not ceiling._v.is_empty():
		_mount(pendants,ceiling._bake(),"PendantPair",29.0)

func _tile_base(at: Vector3, axes: Basis, width: float) -> void:
	# Glazed dado and dark mullions run only along intact wall spans.
	_block(at + axes*Vector3(0,.54,.010),Vector3(width-.004,1.08,.024),Color("#567269"),.04,axes)
	_block(at + axes*Vector3(0,.067,.015),Vector3(width-.004,.134,.030),Color("#31453f"),0,axes)
	_block(at + axes*Vector3(0,.939,.017),Vector3(width-.004,.074,.027),Color("#b49367"),0,axes)
	for k in 7:
		var x := width*(float(k)/7.0-.5)
		_block(at + axes*Vector3(x+.005,.535,.023),Vector3(.008,.79,.005),Color("#415752"),0,axes)
	for k in 3:
		_block(at + axes*Vector3(0,.322+float(k)*.196,.024),Vector3(width-.007,.008,.005),Color("#3b554e"),0,axes)

func _counter(parent: Node3D, p: Vector3, frame: Basis, width: float, k: int) -> void:
	var span := minf(width-.09,2.25)
	_block(p+frame*Vector3(0,1.94,.023),Vector3(span,1.58,.050),TRIM,0,frame)
	_block(p+frame*Vector3(0,1.74,.052),Vector3(span-.12,1.13,.02),INK,0,frame)
	# Shut metal service hatch. A warm edge remains below the blinds.
	for j in 13:
		var y := 1.27+.081*float(j)
		var tint := Color("#73827a").lightened(.026*float(j % 2))
		_block(p+frame*Vector3(0,y,.073),Vector3(span-.19,.075,.025),tint,.018,frame*Basis(Vector3.RIGHT,.105))
	_block(p+frame*Vector3(0,1.201,.065),Vector3(span-.17,.053,.015),Color("#f1bb7c"),.8,frame)
	_block(p+frame*Vector3(0,1.154,.071),Vector3(span,.047,.146),Color("#c9b799"),0,frame)
	_block(p+frame*Vector3(0,2.50,.059),Vector3(span-.095,.36,.075),Color("#253e36"),.36,frame)
	_block(p+frame*Vector3(0,2.304,.081),Vector3(span-.14,.026,.058),DAIRY,.92,frame)
	_block(p+frame*Vector3(0,2.713,.064),Vector3(span+.025,.053,.133),Color("#834f39"),0,frame)
	_letter(parent,p+frame*Vector3(0,2.502,.101),frame,SERVICE[k],.219,Color("#ffeccc"))
	if k == 1:
		_pool(parent,p+frame*Vector3(0,2.28,.22),1.35)

func _service(p: Vector3, axes: Basis, left: bool) -> void:
	# Low items on registered table tops only, leaving the centre clear.
	_block(p+axes*Vector3(0,.008,0),Vector3(.59,.016,.398),VERDIGRIS if left else Color("#914f3e"),0,axes)
	_block(p+axes*Vector3(0,.017,0),Vector3(.565,.003,.375),Color("#c2b08b"),0,axes)
	var plate := p+axes*Vector3(-.077,.018,0)
	_turn(plate,[Vector2(.097,0),Vector2(.146,.020),Vector2(.146,.026),Vector2(.09,.010),Vector2(0,.010)],Color("#eadbb9"))
	var cup := p+axes*Vector3(.173,.018,-.083)
	_turn(cup,[Vector2(.041,0),Vector2(.058,.106),Vector2(.05,.106),Vector2(.046,.092)],DAIRY)
	_turn(cup,[Vector2(.05,.093),Vector2(0,.093)],Color("#593d2b"))
	for dx in [.146,.166]:
		_block(p+axes*Vector3(dx,.022,.09),Vector3(.007,.008,.159),TRIM,0,axes)

func _pendant(p: Vector3, height: float, left: bool) -> void:
	var drop := height-p.y
	_turn(p,[Vector2(.056,drop-.055),Vector2(.056,drop)],INK)
	_turn(p,[Vector2(.009,.171),Vector2(.009,drop)],INK,0,8)
	_turn(p,[Vector2(0,.006),Vector2(.251,.006),Vector2(.251,.028),Vector2(.145,.145),
		Vector2(.066,.164),Vector2(.048,.217),Vector2(0,.217)],VERDIGRIS if left else Color("#b16a4a"))
	_turn(p,[Vector2(0,-.070),Vector2(.082,-.042),Vector2(.12,0),Vector2(.242,0),Vector2(.243,.011)],Color("#ffe0a3"),.92)

static func warehouse(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary], overhead: Array[Node3D]) -> void:
	var bay := new()
	var terminal := Vector3.ZERO
	for obj in bp.interactables:
		if obj.get("kind","") == "save_terminal" and obj.room_id == room.id:
			terminal = obj.pos
			break
	if terminal == Vector3.ZERO:
		return
	var base := Vector3(terminal.x,0,terminal.z)
	for w in walls:
		if not is_zero_approx(float(w.yaw)) or absf(w.at.x-base.x) > bp.cell_size*1.1:
			continue
		var anchor: Vector3 = w.at-Vector3.BACK*.048
		if _clear(bp,room,anchor,Basis.IDENTITY,bp.cell_size):
			bay._clerestory(anchor,bp.cell_size)
	# The two freestanding Poly Haven racks have measured shelves. No
	# extra boxes on archive bookcases, substitutes, or missing models.
	var stack_index := 0
	for prop in parent.get_parent().get_children():
		if not prop is Node3D or prop.scene_file_path != RACK_PATH:
			continue
		var cell := bp.world_to_cell(prop.position)
		if bp.get_room_at(cell.x,cell.y) != room.id:
			continue
		bay._stock(prop.transform,stack_index)
		stack_index += 1
	bay._floor_paint(base)
	_mount(parent,bay._bake(),"DistributionBay",36.0)
	if bp.ceiling_height > 2.92:
		var suspended := Node3D.new()
		suspended.name = "SaveStationLightbox"
		parent.add_child(suspended)
		overhead.append(suspended)
		var canopy := new()
		canopy._display(suspended,base,bp.ceiling_height,bp.floor_number)
		_mount(suspended,canopy._bake(),"StationHousing",32.0)

func _display(parent: Node3D, base: Vector3, h: float, level: int) -> void:
	var panel := base+Vector3(0,2.41,.07)
	_pool(parent,base+Vector3(0,2.10,.055),1.18)
	for side: float in [-1.0,1.0]:
		_block(panel+Vector3(side*.86,(h-2.41)*.5,0),Vector3(.021,h-2.41,.021),INK)
		_block(panel+Vector3(side*.86,h-2.427,0),Vector3(.14,.034,.094),TRIM)
	_block(panel,Vector3(2.85,.537,.23),Color("#263c38"))
	_block(panel+Vector3(0,-.262,0),Vector3(2.78,.018,.17),DAIRY,.85)
	for side: float in [-1.0,1.0]:
		var axes := Basis(Vector3.UP,0.0 if side == 1 else PI)
		_block(panel + axes*Vector3(-1.106,0,.117),Vector3(.562,.475,.016),Color("#daab75"),.75,axes)
		_block(panel + axes*Vector3(.284,0,.119),Vector3(2.18,.475,.012),VERDIGRIS,.17,axes)
		_letter(parent,panel + axes*Vector3(-1.106,0,.129),axes,"%02d" % level,.265,INK)
		_letter(parent,panel + axes*Vector3(.284,0,.129),axes,"SAVE   /   REST",.214,DAIRY)

func _clerestory(at: Vector3, width: float) -> void:
	_block(at+Vector3(0,1.89,.023),Vector3(width-.005,1.65,.050),TRIM)
	_block(at+Vector3(0,1.89,.050),Vector3(width-.11,1.54,.02),Color("#a4ae9b"),.26)
	for j in 13:
		_block(at+Vector3(0,1.155+.119*float(j),.082),Vector3(width-.12,.044,.066),
			Color("#5d6559"),0.0,Basis(Vector3.RIGHT,-.38))
	for x: float in [-.32,.32]:
		_block(at+Vector3(x*width,1.89,.119),Vector3(.019,1.56,.008),TRIM)
	_block(at+Vector3(0,1.07,.073),Vector3(width-.01,.05,.156),Color("#a88f72"))

func _floor_paint(desk: Vector3) -> void:
	# The issue bay is a painted rectangle on this fixed plan. No per-item
	# markers follow the player or reveal loot through the fog of other rooms.
	var amber := Color("#be9a60")
	var cream := Color("#c4ba98")
	for side: float in [-1.0,1.0]:
		_block(desk+Vector3(3.136*side,.0012,4.53),Vector3(.065,.0024,5.78),amber)
		_block(desk+Vector3(3.23*side,.0011,4.53),Vector3(.022,.0022,5.78),cream)
		_block(desk+Vector3(2.185*side,.0012,1.665),Vector3(1.836,.0024,.05),amber)
		_block(desk+Vector3(2.50*side,.0012,7.393),Vector3(1.201,.0024,.05),amber)
		for row in 5:
			_block(desk+Vector3(2.976*side,.0012,2.06+1.085*row),Vector3(.244,.0024,.032),cream)

func _stock(frame: Transform3D, index: int) -> void:
	# y values are top faces in worn_metal_rack_1k.gltf local coordinates.
	# Restrict the stack depth to 43 cm inside a 60 cm metal pan.
	var shelves := [.430,.920,1.410]
	for j in shelves.size():
		for col in 2:
			if (index+j*2+col)%5==0:
				continue
			var h := .228 + float((j+col+index)%3)*.068
			var p := frame*Vector3(-.19+.38*col,shelves[j],.014)
			var tone: Color = CARDS[(index+col+3*j)%CARDS.size()]
			_block(p+Vector3.UP*h*.5,Vector3(.34,h,.417),tone,0,frame.basis)
			_block(p+Vector3.UP*h,Vector3(.356,.034,.43),tone.lightened(.12),0,frame.basis)
			for side: float in [-1.0,1.0]:
				var label := p+frame.basis*Vector3(0,h*.55,side*.21)
				_block(label+frame.basis*Vector3(.129,0,0),Vector3(.038,h*.87,.003),tone.lightened(.20),0,frame.basis)
				_block(label+frame.basis*Vector3(0,.000,-side*.0005),Vector3(.208,.092,.004),TRIM,0,frame.basis)
				_block(label,Vector3(.19,.077,.005),DAIRY,0,frame.basis)
				_block(label+frame.basis*Vector3(-.009,.009,side*.003),Vector3(.124,.012,.003),TRIM,0,frame.basis)
				_block(label+frame.basis*Vector3(-.028,-.011,side*.003),Vector3(.086,.006,.003),TRIM,0,frame.basis)
