extends "res://src/rendering/NightShiftEcologies.gd"
## Original procedural canteen annex. One opaque batch per appliance bank;
## the shared plan controls the nav/physics footprint, orientation and tile.
const VAPOUR := preload("res://shaders/kitchen_vapour.gdshader")
const STEEL := Color("#84928b")
const EDGE := Color("#c5cbc0")
const SHADE := Color("#3e5150")
const COAT := Color("#42645c")
const CREAM := Color("#d6ceab")
const TOMATO := Color("#9a4632")
const WOOD := Color("#996640")
const WARM := Color("#ffcf89")
const LAMP := Color("#fff0c3")
const TILE := [Color("#bcbba7"), Color("#aaa997"), Color("#c4c3ae"), Color("#b6b9a7")]

static func dress(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary],
		overhead: Array[Node3D]) -> void:
	var set_root := Node3D.new()
	set_root.name = "ServiceKitchen"
	parent.add_child(set_root)
	var canopy := Node3D.new()
	canopy.name = "Overhead"
	set_root.add_child(canopy)
	overhead.append(canopy)
	_entry_marker(canopy, bp, room)
	var island_index := posmod(bp.seed_hash,4)
	var ceramic := new()
	for w in walls:
		var axes := Basis(Vector3.UP, w.yaw)
		ceramic._tile_base(w.at - axes.z*.048, axes, bp.cell_size)
	_mount(set_root, ceramic._bake(), "Dado", 36.)
	var rng := SeedRNG.new(bp.seed_hash, bp.floor_number, bp.generator_version, 72391)
	for f in bp.furniture:
		if f.room_id != room.id or f.kind != "kitchen_unit":
			continue
		var bay := new()
		var layout := Basis(Vector3.UP, f.rot_y)
		var front := Transform3D(layout, f.pos)
		var role := str(f.kitchen_role)
		var counter := Node3D.new()
		counter.name = role.capitalize()
		counter.transform = front
		set_root.add_child(counter)
		if role in ["range", "wash", "prep", "pass"]:
			bay._splash(rng)
			bay._base(role)
		match role:
			"range":
				var rim := bay._range_top(rng)
				_vapour(counter, rim)
				var hood := new()
				hood._extractor(bp.ceiling_height)
				var duct := Node3D.new()
				duct.name = "Extraction"
				duct.transform = front
				canopy.add_child(duct)
				_mount(duct, hood._bake(), "VentilatedHood", 32.)
				_letter(duct, Vector3(0,2.193,.512), Basis.IDENTITY, "KITCHEN   /   %s" % bp.displayed_floor_label, .12, LAMP)
				var pool := SpotLight3D.new()
				pool.name = "HoodTaskLight"
				pool.light_color = WARM
				pool.light_energy = 1.26
				pool.spot_range = 2.1
				pool.spot_angle = 42.
				pool.position = Vector3(0,2.006,.21)
				pool.rotation.x = -.5*PI
				pool.shadow_enabled = false
				pool.distance_fade_enabled = true
				pool.distance_fade_begin = 11.
				pool.distance_fade_length = 4.
				duct.add_child(pool)
			"wash":
				bay._wash()
			"prep":
				bay._prep(rng)
			"cold":
				bay._cooler(rng)
			"pass":
				bay._pass(rng)
			"supply":
				bay._shelves(rng)
			"island":
				bay._island(rng, island_index%4)
				island_index += 1
		_mount(counter, bay._bake(), "FittedBay", 38.)


# Fine offset enamel joints, not a repeated albedo pasted over openings.
func _splash(rng: SeedRNG) -> void:
	_block(Vector3(0,1.49,-.404), Vector3(2.236,1.404,.046), SHADE)
	for row in 8:
		for col in 9:
			var coat: Color = rng.pick(TILE)
			if row == 5: coat = COAT
			_block(Vector3((col-4)*.248, .888+row*.173,-.377), Vector3(.243,.168,.014), coat, .024)
	_block(Vector3(0,2.193,-.37),Vector3(2.23,.052,.058),STEEL)


func _base(role: String) -> void:
	var oven := role == "range"
	_block(Vector3(0,.085,-.028), Vector3(1.86,.17,.701), INK)
	_block(Vector3(0,.493,-.033), Vector3(1.949,.722,.752), SHADE)
	if role != "wash":
		_block(Vector3(0,.889,0), Vector3(1.974,.071,.849), EDGE, .035)
	_block(Vector3(0,.838,.408), Vector3(1.974,.035,.028), STEEL)
	for side: float in [-1.,1.]:
		var x := .483*side
		_block(Vector3(x,.489,.35), Vector3(.944,.68,.051), STEEL if oven else COAT)
		if oven:
			_block(Vector3(x,.415,.38), Vector3(.78,.393,.026), INK)
			_block(Vector3(x,.401,.397), Vector3(.71,.32,.019), Color("#263534"))
			for j in 3:
				_block(Vector3(x,.289+j*.079,.408), Vector3(.65,.005,.004), SHADE)
			for j in 4:
				var dial := Vector3(x-.318+j*.208,.766,.407)
				_block(dial,Vector3(.069,.081,.052),INK,0,Basis(Vector3.BACK,.24*j))
				_block(dial + Vector3(0,.018,.027),Vector3(.011,.03,.005),CREAM)
			_block(Vector3(x+.372,.763,.391),Vector3(.034,.028,.025),TOMATO,.82)
		else:
			_block(Vector3(x,.687,.378), Vector3(.934,.01,.01), SHADE)
		_handle(Vector3(x,.646,.396), .64 if oven else .31)
	# Shallow rubber runners with ribbed edge bands.
	_block(Vector3(0,.008,.972), Vector3(1.8,.015,.748), Color("#2a3935"))
	for side: float in [-1.,1.]:
		_block(Vector3(0,.018,.972+side*.337),Vector3(1.744,.008,.014),STEEL)
	for x in 23:
		_block(Vector3((x-11)*.071,.017,.976),Vector3(.021,.007,.59), Color("#36423c"))


func _handle(p: Vector3, width: float) -> void:
	for side: float in [-1.,1.]:
		_block(p + Vector3((width*.5-.015)*side,0,0),Vector3(.033,.043,.061),SHADE)
	_block(p + Vector3(0,0,.027),Vector3(width,.032,.031),EDGE,.03)


func _range_top(rng: SeedRNG) -> Vector3:
	var plume := Vector3.ZERO
	for burner in 3:
		var at := Vector3((burner-1)*.614,.924,.022)
		_block(at+Vector3(0,.012,0), Vector3(.564,.026,.585), INK)
		_turn(at, [Vector2(.149,.026), Vector2(.157,.055), Vector2(.126,.055), Vector2(.126,.026)], SHADE)
		for i in 3:
			_block(at+Vector3(0,.059,0),Vector3(.527,.017,.021),SHADE,0,Basis(Vector3.UP, i*PI/3.))
		if burner == 1: continue
		var h := .307 if burner == 0 else rng.randf_range(.119,.193)
		var pot := at + Vector3(0,.068,0)
		_turn(pot,[Vector2(.166,0),Vector2(.198,.032),Vector2(.201,h),Vector2(.214,h+.013),Vector2(.21,h+.025),Vector2(.179,h+.025),Vector2(.179,h-.016),Vector2(0,h-.016)],STEEL, .05, 24)
		for side: float in [-1.,1.]:
			_block(pot+Vector3(side*.238,h-.049,0),Vector3(.095,.027,.105),SHADE)
			_block(pot+Vector3(side*.281,h-.044,0),Vector3(.028,.043,.119),INK)
		if burner == 0:
			_turn(pot,[Vector2(.211,h+.025),Vector2(.17,h+.063),Vector2(.072,h+.076),Vector2(0,h+.076)],EDGE,.03,24)
			_turn(pot,[Vector2(.029,h+.076),Vector2(.047,h+.104),Vector2(.047,h+.129),Vector2(0,h+.129)],INK)
		else:
			_turn(pot,[Vector2(.179,h-.014),Vector2(0,h-.014)],Color("#874333"))
			plume = pot + Vector3.UP*(h-.016)
	return plume


func _extractor(top: float) -> void:
	_block(Vector3(0, (top+2.48)*.5, -.118),Vector3(.854, top-2.48,.565), STEEL)
	for h: float in [2.77, top-.12]:
		_block(Vector3(0,h,-.118),Vector3(.88,.054,.584),EDGE)
	_block(Vector3(0,2.442,-.067),Vector3(1.86,.284,.64),STEEL)
	_block(Vector3(0,2.415,.308),Vector3(1.86,.391,.048),EDGE,0,Basis(Vector3.RIGHT,-.61))
	_block(Vector3(0,2.187,.027),Vector3(2.115,.243,.959),SHADE)
	_block(Vector3(0,2.298,.034),Vector3(2.122,.026,.96),STEEL)
	_block(Vector3(0,2.063,.034),Vector3(2.125,.028,.981),EDGE)
	_block(Vector3(0,2.036,.434),Vector3(1.878,.041,.061),LAMP,.957)
	for i in 23:
		_block(Vector3((i-11)*.086,2.027,-.014),Vector3(.063,.061,.59),STEEL,0,Basis(Vector3.BACK,.29))


func _wash() -> void:
	# Rim and two recessed bowls with individual drains and bridging mixers.
	for side: float in [-1., 1.]:
		_block(Vector3(0,.887,side*.35),Vector3(1.97,.076,.15),EDGE)
		_block(Vector3(side*.904,.887,0),Vector3(.162,.076,.55),EDGE)
		var x := side*.448
		_block(Vector3(x,.855,0),Vector3(.756,.008,.56),SHADE)
		_turn(Vector3(x,.86,0),[Vector2(.05,0),Vector2(.05,.007),Vector2(0,.007)],STEEL)
		var tap := Vector3(x,.923,-.318)
		_turn(tap,[Vector2(.064,0),Vector2(.053,.061),Vector2(.023,.075),Vector2(.023,.368),Vector2(0,.368)],STEEL)
		_block(tap+Vector3(0,.359,.125),Vector3(.05,.036,.286),EDGE)
		_block(tap+Vector3(0,.324,.247),Vector3(.048,.078,.049),STEEL)
		_block(tap+Vector3(.052,.089,0),Vector3(.127,.028,.03),STEEL)
	_block(Vector3(0,.887,0),Vector3(.143,.076,.55),EDGE)
	for y in [1.51,1.89]:
		_block(Vector3(0,y,-.225),Vector3(1.823,.04,.33),STEEL)
		for x: float in [-.818,.818]:
			_block(Vector3(x,y-.1,-.281),Vector3(.038,.247,.038),SHADE,0,Basis(Vector3.RIGHT,.74))
		for col in 5:
			_plates(Vector3((col-2)*.347,y+.02,-.197),3 + (col%3))


func _plates(at: Vector3, count: int) -> void:
	for i in count:
		_turn(at+Vector3(0,.024*i,0), [Vector2(.081,0), Vector2(.128,.022),
			Vector2(.127,.033), Vector2(.067,.017), Vector2(0,.017)], CREAM,.024,14)


func _prep(rng: SeedRNG) -> void:
	var board := Vector3(-.3,.95,.094)
	_block(board,Vector3(.821,.051,.498),WOOD, 0, Basis(Vector3.UP,.048))
	var jars := [TOMATO, COAT, Color("#a68540"), SHADE]
	for i in 4:
		_condiment(Vector3(-.853+i*.144,.926,-.238),jars[i],rng.randf_range(.192,.288))
	_bowl(Vector3(.47,.926,.033),rng)
	_tickets(rng)
	_block(Vector3(0,2.06,-.235),Vector3(1.836,.067,.292),SHADE)
	_block(Vector3(0,2.025,-.131),Vector3(1.65,.022,.063),LAMP,.63)


func _tickets(rng: SeedRNG) -> void:
	_block(Vector3(0,1.843,-.328),Vector3(1.781,.068,.072),SHADE)
	for j in 7:
		if rng.randf() < .22: continue
		var length := rng.randf_range(.193,.351)
		var clip := Vector3((j-3)*.238,1.826,-.27)
		var frame := Basis(Vector3.BACK,rng.randf_range(-.11,.11))
		_block(clip+frame*Vector3(0,-length*.5,0),Vector3(.153,length,.009),CREAM if j%3 else Color("#c49877"),0,frame)
		_block(clip,Vector3(.037,.061,.068),STEEL)
		for i in 4:
			_block(clip+frame*Vector3(0,-.053-.023*i,.005),Vector3(.1 if i!=2 else .068,.007,.003),SHADE,0,frame)


func _condiment(at: Vector3, tint: Color, h: float) -> void:
	_turn(at, [Vector2(.052,0),Vector2(.058,h*.032),Vector2(.058,h*.7),Vector2(.031,h*.84),Vector2(.028,h),Vector2(0,h)],tint,.018,10)
	_turn(at,[Vector2(.061,h*.22),Vector2(.061,h*.58)],CREAM,0,10)
	_turn(at,[Vector2(.033,h*.91),Vector2(.032,h+.014),Vector2(0,h+.015)],INK,0,10)


func _bowl(at: Vector3, rng: SeedRNG) -> void:
	_turn(at, [Vector2(.099,0),Vector2(.146,.03),Vector2(.222,.135),Vector2(.228,.166),
		Vector2(.208,.166),Vector2(.182,.128),Vector2(0,.128)], EDGE,.03,22)
	for i in 6:
		var offset := Vector3(cos(i*TAU/6.)*.134,.129,sin(i*TAU/6.)*.134)
		var tint: Color = rng.pick([TOMATO,Color("#b67d3e"), Color("#7b8b4b")])
		_turn(at+offset,[Vector2(.024,0),Vector2(.056,.031),Vector2(.062,.064),
			Vector2(.031,.106),Vector2(0,.103)],tint,.02,10)
	_turn(at+Vector3.UP*.13,[Vector2(.069,0),Vector2(.071,.058),Vector2(.044,.115),Vector2(0,.129)],TOMATO,.03,12)


func _cooler(rng: SeedRNG) -> void:
	_block(Vector3(0,.074,0),Vector3(1.75,.142,.7),INK)
	_block(Vector3(0,1.12,-.032),Vector3(1.921,2.03,.773),SHADE)
	for side:float in [-1.,1.]:
		_block(Vector3(side*.48,1.005,.357),Vector3(.932,1.705,.064),STEEL)
		_block(Vector3(side*.84,1.005,.389),Vector3(.013,1.655,.009),EDGE)
		_block(Vector3(side*.108,1.17,.404),Vector3(.039,.611,.051),INK)
		_block(Vector3(side*.112,1.17,.432),Vector3(.026,.568,.009),EDGE)
	_block(Vector3(0,1.993,.366),Vector3(1.882,.236,.081),STEEL)
	for vent in 6:
		_block(Vector3(-.24,1.929+.025*vent,.409),Vector3(1.263,.012,.013),INK)
	_block(Vector3(.684,2.024,.41),Vector3(.296,.127,.02),INK)
	_block(Vector3(.649,2.029,.422),Vector3(.121,.047,.014),Color("#90c19a"),.63)
	for i in 3:
		var at := Vector3(-.59+.175*i,rng.randf_range(1.29,1.7),.397)
		_block(at,Vector3(.125,.176,.012),CREAM,0,Basis(Vector3.BACK,rng.randf_range(-.22,.22)))
		_block(at+Vector3(0,.07,.014),Vector3(.039,.039,.024),TOMATO)


func _pass(rng: SeedRNG) -> void:
	_tickets(rng)
	for side: float in [-1.,1.]:
		_block(Vector3(side*.859,1.348,-.048),Vector3(.044,.842,.044),STEEL)
	_block(Vector3(0,1.587,-.015),Vector3(1.827,.098,.553),SHADE)
	_block(Vector3(0,1.517,.136),Vector3(1.68,.047,.106),WARM,.84)
	for i in 4:
		var point := Vector3((i-1.5)*.416,.927,.061)
		_plates(point,rng.randi_range(1,3))
		_plates(point+Vector3(0,.713,-.121),rng.randi_range(2,4))


func _shelves(rng: SeedRNG) -> void:
	for x:float in [-.91,.91]:
		for z:float in [-.328,.338]:
			_block(Vector3(x,1.053,z),Vector3(.044,2.106,.044),SHADE)
	var cans := [TOMATO, COAT, Color("#b08b4b"), SHADE]
	for row in 5:
		var y := .142+.43*row
		_block(Vector3(0,y,0),Vector3(1.9,.06,.733),STEEL)
		if row in [2,3]:
			for j in 9:
				if rng.randf()<.26: continue
				_condiment(Vector3((j-4)*.19,y+.03,.143),rng.pick(cans),rng.randf_range(.23,.34))
		else:
			for x:float in [-.451, .451]:
				var box := Vector3(x,y+.183,rng.randf_range(-.063,.063))
				_block(box,Vector3(.72,.304,.55), Color("#997351") if row else VERDIGRIS)
				_block(box+Vector3(0,0,.28),Vector3(.207,.093,.017),CREAM)
				_block(box+Vector3(0,.136,0),Vector3(.745,.042,.575),TRIM)


func _island(rng: SeedRNG, style: int) -> void:
	for x:float in [-.847,.847]:
		for z:float in [-.327,.327]:
			_block(Vector3(x,.438,z),Vector3(.069,.876,.069),STEEL)
			_block(Vector3(x,.047,z),Vector3(.092,.093,.092),INK)
	_block(Vector3(0,.213,0),Vector3(1.84,.053,.758),STEEL)
	_block(Vector3(0,.831,0),Vector3(1.839,.089,.742),SHADE)
	_block(Vector3(0,.905,0),Vector3(1.973,.061,.852),Color("#a8794c"))
	for side:float in [-1.,1.]:
		_plates(Vector3(side*.304,.242,.051),rng.randi_range(5,9))
	# Distinct staging by station: produce, pastry, dispatch, or dirty dishes.
	for i in 13:
		_block(Vector3(rng.randf_range(-.875,.875),.936,rng.randf_range(-.341,.341)),
			Vector3(rng.randf_range(.046,.194),.002,.006),TRIM,0,Basis(Vector3.UP,rng.randf_range(-.16,.16)))
	match style:
		0:
			_bowl(Vector3(-.39,.938,.063),rng)
			for j in 3:
				_condiment(Vector3(.29+.14*j,.938,-.246),rng.pick([TOMATO,COAT,SHADE]),rng.randf_range(.164,.243))
		1:
			for j in 2:
				var tray := Vector3(-.452 + j*.924,.936,.028)
				_block(tray+Vector3(0,.019,0),Vector3(.743,.039,.558),SHADE)
				for k in 6:
					var at := tray + Vector3((k%3-1)*.218,.038,-.114 if k<3 else .114)
					_turn(at,[Vector2(.077,0),Vector2(.087,.029),Vector2(.051,.092),Vector2(0,.109)],rng.pick([WOOD,Color("#bc8c54")]),0,12)
		2:
			for j in 3:
				var crate := Vector3(-.597+.584*j,1.061,rng.randf_range(-.073,.073))
				_block(crate,Vector3(.513,.25,.514),TRIM)
				for k in 4:
					_block(crate+Vector3(0,.09-k*.061,.264),Vector3(.529,.051,.024),WOOD)
				_block(crate+Vector3(.105,.023,.283),Vector3(.219,.081,.023),CREAM)
		_:
			for j in 4:
				_plates(Vector3(-.758+j*.372,.936,rng.randf_range(-.21,.184)),rng.randi_range(2,9))
			var tub := Vector3(.716,.985,.056)
			_block(tub,Vector3(.359,.1,.49),COAT)
			_block(tub+Vector3(0,.052,0),Vector3(.309,.006,.442),SHADE)


static func _vapour(parent: Node3D, rim: Vector3) -> void:
	var plume := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	var mist := ShaderMaterial.new()
	mist.shader = VAPOUR
	sheet.size = Vector2(.58,.737)
	plume.name = "StockpotSteam"
	plume.mesh = sheet
	plume.material_override = mist
	plume.position = rim + Vector3.UP*.369
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.visibility_range_end = 15.
	plume.visibility_range_end_margin = 2.
	parent.add_child(plume)


static func _entry_marker(parent: Node3D, bp: FloorBlueprint, room: Dictionary) -> void:
	# Fit the sign above a real walkable threshold, never across a solid wall
	# or a locked anteroom. A hanging pair of rods anchors it to the ceiling.
	var bounds: Rect2i = room.rect
	for outward: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
		var first := bounds.position
		if outward.x == 1: first.x = bounds.end.x - 1
		if outward.y == 1: first.y = bounds.end.y - 1
		for j in (bounds.size.x if outward.y else bounds.size.y):
			var cell := first + Vector2i(absi(outward.y),absi(outward.x))*j
			var external := cell + outward
			if bp.get_cell(external.x,external.y) not in [FloorBlueprint.CellType.CORRIDOR,FloorBlueprint.CellType.DOOR]:
				continue
			if bp.doors.any(func(d): return d.cell == external and d.locked_key_id != ""):
				continue
			var normal := Vector3(outward.x,0,outward.y)
			var axes := Basis(Vector3.UP,atan2(normal.x,normal.z))
			var head := bp.cell_to_world(cell,2.701)+normal*(bp.cell_size*.5-.066)
			var marker := new()
			marker._block(head,Vector3(1.79,.307,.083),INK,.069,axes)
			marker._block(head+Vector3.UP*.147,Vector3(1.83,.025,.093),WARM,.38,axes)
			var drop := bp.ceiling_height - head.y - .15
			for side: float in [-.761,.761]:
				marker._block(head+axes.x*side+Vector3.UP*(.15+drop*.5),Vector3(.023,drop,.023),SHADE,0,axes)
			_mount(parent, marker._bake(),"ServiceHeader",32.)
			_letter(parent,head + normal*.044,axes,"STAFF    /    KITCHEN",.105,LAMP)
			return
