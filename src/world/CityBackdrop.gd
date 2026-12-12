extends Node3D
## A small stage backed by a much larger illustrated city. Gameplay runs on
## one closed, camera-transparent collision perimeter; the backdrop is optical.
const WALK_LIMITS := Rect2(-46.0, -31.0, 92.0, 88.0)
const PLAYER_BOUNDARY_MASK := 1 << 5
const PAVEMENT_SHADER := preload("res://shaders/city_last_light.gdshader")
const PALETTES := [
	["7d8282","5d696e","a2a3a0","7e7d70"],
	["838383","63747c","a2a8a9","827f72"],
	["706f6b","52616a","8c9291","787667"],
	["8b8990","626e74","a4aaa9","8e8679"],
	["7a7f86","526071","879094","7b776c"],
]
var _batches: Dictionary = {}
var _materials: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var building_count := 0

func build() -> void:
	name = "CityBackdrop"
	_rng.seed = 104719
	_make_floor_and_bounds()
	_terrain()
	_mark_the_foreground()
	_foreground_district()
	_transit_shelter(Vector2(36.0,42.60))
	_transit_shelter(Vector2(-39.0,17.30))
	_avenue_perspective()
	_far_massings()
	_flush()

func _make_floor_and_bounds() -> void:
	var support := StaticBody3D.new()
	support.name = "ContinuousStreetFoundation"
	support.collision_layer = 1
	support.collision_mask = 0
	add_child(support)
	var w := WALK_LIMITS.size.x
	var d := WALK_LIMITS.size.y
	var c := WALK_LIMITS.get_center()
	# Seamless support below the locally-authored asphalt, lobby and plaza
	# surfaces. Top -0.039 m; never competes with the marble or road physics.
	_hull(support, "Foundation", Vector3(c.x,-.229,c.y), Vector3(w+.78,.38,d+.78))
	var edge := StaticBody3D.new()
	edge.name = "InvisibleContinuousPerimeter"
	edge.collision_layer = PLAYER_BOUNDARY_MASK
	edge.collision_mask = 0
	add_child(edge)
	var x0 := WALK_LIMITS.position.x
	var x1 := WALK_LIMITS.end.x
	var z0 := WALK_LIMITS.position.y
	var z1 := WALK_LIMITS.end.y
	# Threshold inside face is the safe rectangle. The skins overlap around
	# every corner, covering dash, diagonal travel and standard walk positions.
	_hull(edge,"West",Vector3(x0-.35,6.3,c.y),Vector3(.70,16.6,d+1.42))
	_hull(edge,"East",Vector3(x1+.35,6.3,c.y),Vector3(.70,16.6,d+1.42))
	_hull(edge,"North",Vector3(c.x,6.3,z0-.35),Vector3(w+1.42,16.6,.70))
	_hull(edge,"South",Vector3(c.x,6.3,z1+.35),Vector3(w+1.42,16.6,.70))

func _hull(parent: StaticBody3D, id: String, pos: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.name = id
	col.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	parent.add_child(col)

func _terrain() -> void:
	var pc := MeshInstance3D.new()
	pc.name = "ContinuousVisualCityGround"
	pc.position = Vector3(0.0,-.045,0.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1040.0,1040.0)
	pc.mesh = plane
	pc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = PAVEMENT_SHADER
	pc.material_override = mat
	add_child(pc)

func _mark_the_foreground() -> void:
	# Continue street fixtures into the atmospheric distance. The lane lines
	# share the single continuous floor shader; no crossing mesh seams.
	for sg: float in [-1.0,1.0]:
		for n in range(5):
			var x := sg*(19.0+n*16.2)
			_street_lamp(Vector2(x,37.8),false)
			if n>0:
				_street_lamp(Vector2(x,20.75),true)
	for i in range(3):
		# Far pavement island: no abrupt street end or flat backdrop plane.
		var at := Vector3(-28.0+i*28.0,-.010,49.25)
		_box("curb",at+Vector3(0,0,-.77),Vector3(12.8,.052,.20))
		_box("paver",at,Vector3(12.8,.054,1.48))
		for n in range(6):
			_box("paving_joint",at+Vector3(-5.4+n*2.14,.033,.01),Vector3(.024,.005,1.47))

func _street_lamp(p: Vector2, reverse: bool) -> void:
	var sign_z := -1.0 if reverse else 1.0
	var z := p.y
	var x := p.x
	var top := Vector3(x,4.44,z+sign_z*.82)
	_box("post",Vector3(x,2.26,z),Vector3(.12,4.52,.12))
	_box("post_foot",Vector3(x,.29,z),Vector3(.24,.57,.24))
	_box("post",Vector3(x,4.43,z+sign_z*.43),Vector3(.11,.11,.94))
	_box("post_foot",top,Vector3(.28,.14,.86))
	_box("lamp_lens",top+Vector3(0,-.064,0),Vector3(.23,.028,.72))

func _transit_shelter(p: Vector2) -> void:
	# A city-scale furnishing shared with the repeated lamps, offset from
	# the walking lane so it reads both up close and as a fog silhouette.
	var base := Vector3(p.x,0,p.y)
	for x: float in [-1.80,1.80]:
		_box("post",base+Vector3(x,1.15,-.38),Vector3(.081,2.30,.083))
		_box("post",base+Vector3(x,1.15,.40),Vector3(.081,2.30,.083))
		_box("post_foot",base+Vector3(x,.09,-.38),Vector3(.183,.18,.173))
	_box("post",base+Vector3(0,2.37,0),Vector3(3.94,.21,1.15))
	_box("lamp_lens",base+Vector3(0,2.29,.40),Vector3(3.05,.026,.047))
	_box("marquee",base+Vector3(0,2.40,.59),Vector3(3.56,.16,.05))
	_box("panel_glass",base+Vector3(0,1.34,-.42),Vector3(3.53,1.50,.034))
	_box("post",base+Vector3(.15,1.34,-.434),Vector3(.065,1.62,.077))
	_box("post_foot",base+Vector3(-.64,.48,-.12),Vector3(1.85,.09,.37))
	for x: float in [-1.43,.17]:
		_box("post",base+Vector3(x,.23,-.12),Vector3(.08,.46,.30))
	_box("base_stone",base+Vector3(1.11,1.33,-.373),Vector3(.68,1.04,.084))
	_box("printed_schedule",base+Vector3(1.11,1.349,-.323),Vector3(.59,.94,.02))
	for j in range(8):
		_box("paving_joint",base+Vector3(1.11,1.62-j*.071,-.309),Vector3(.44 if j%3!=0 else .31,.018,.007))
	_box("paver",base+Vector3(0,-.010,.13),Vector3(4.10,.055,1.52))
	var prop_body := StaticBody3D.new()
	prop_body.name="TransitShelterCollision"
	prop_body.collision_layer=1
	prop_body.collision_mask=0
	add_child(prop_body)
	_hull(prop_body,"RearGlazing",base+Vector3(0,1.22,-.44),Vector3(3.59,2.43,.097))
	_hull(prop_body,"Bench",base+Vector3(-.64,.23,-.11),Vector3(1.90,.46,.39))
	for x: float in [-1.8,1.8]:
		_hull(prop_body,"Upright",base+Vector3(x,1.15,.40),Vector3(.095,2.30,.095))


func _foreground_district() -> void:
	# Landmark podiums are set behind the playable edge. A central viewing
	# corridor remains open at Z = 29 from one side of the shot to the other.
	var specs := [
		[-60.0,-12.0,21.0,27.0,9,0], [59.0,-16.0,20.0,22.0,11,1],
		[-64.0,55.0,22.0,23.0,8,3], [62.0,54.5,20.0,23.0,8,1],
		[-35.0,-54.0,19.0,21.0,9,2], [-9.0,-55.0,19.0,20.0,13,0], [27.0,-57.0,22.0,19.0,8,3],
		[-34.0,72.0,21.0,18.0,9,4], [-7.0,80.0,18.0,22.0,11,0],
		[21.5,69.0,15.0,18.0,7,2], [45.5,78.0,19.0,22.0,13,1],
	]
	for spec in specs:
		_building(Vector2(spec[0],spec[1]),Vector2(spec[2],spec[3]),spec[4],spec[5],true)

func _avenue_perspective() -> void:
	# Offset towers and lit sash scales collapse in perspective. Distant
	# ground-floor openings bend away into cross streets rather than dead ends.
	for side: float in [-1.0,1.0]:
		for i in range(6):
			var x := side*(84.0+i*30.0)
			for fore: float in [-1.0,1.0]:
				var p := Vector2(x+_rng.randf_range(-4,4),29.0+fore*_rng.randf_range(21.5,29.0))
				_building(p,Vector2(_rng.randf_range(16,23),_rng.randf_range(14,24)),
					_rng.randi_range(6,14),_rng.randi_range(0,4),i<3)
			if i<4:
				_street_lamp(Vector2(x,37.8),false)
				_street_lamp(Vector2(x-4.0,20.75),true)
	for i in range(3):
		var z := 109.0+i*34.0
		for x: float in [-51.0,-28.0,1.0,29.0,56.0]:
			_building(Vector2(x+_rng.randf_range(-3,3),z+_rng.randf_range(-4,4)),Vector2(17.5,21.0),
				_rng.randi_range(7,16),_rng.randi_range(0,4),i==0)

func _far_massings() -> void:
	# Far roofline becomes almost monochrome under atmospheric perspective.
	for i in range(48):
		var a := float(i)/48.0*TAU
		var depth := _rng.randf_range(178.0,288.0)
		var p := Vector2.from_angle(a)*depth
		# Keep the lateral traffic vanishing lines open.
		if absf(p.y-29.0)<34.0:
			continue
		_building(p,Vector2(_rng.randf_range(19,31),_rng.randf_range(13,29)),
			_rng.randi_range(10,23),_rng.randi_range(0,4),false)
	for xx: float in [-51.0,-30.0,9.0,37.0,62.0]:
		_building(Vector2(xx,-101.0+_rng.randf_range(-15,5)),Vector2(16,21),_rng.randi_range(8,18),_rng.randi_range(0,4),false)

func _building(p: Vector2, footprint: Vector2, floors: int, tint: int, detailed: bool) -> void:
	building_count+=1
	var h := 3.08*float(floors)
	var w := footprint.x
	var d := footprint.y
	var stone := "wall%d"%tint
	var sash := "window%d"%tint
	var trim := "trim%d"%tint
	var void_pigment := "ground_glass"
	_box(stone,Vector3(p.x,h*.5,p.y),Vector3(w,h,d))
	_box(trim,Vector3(p.x,h+.28,p.y),Vector3(w+.38,.56,d+.42))
	if detailed:
		_box(trim,Vector3(p.x,4.17,p.y),Vector3(w+.30,.41,d+.32))
		_box("base_stone",Vector3(p.x,.63,p.y),Vector3(w+.13,1.29,d+.13))
		_box(stone,Vector3(p.x-w*.18,h+1.57,p.y+d*.16),Vector3(w*.31,2.27,d*.30))
		_box("unit",Vector3(p.x+w*.24,h+1.05,p.y-d*.18),Vector3(w*.18,1.25,d*.20))
	else:
		_box(stone,Vector3(p.x,h+1.55,p.y),Vector3(w*.48,2.85,d*.42))
	for side: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		var horizontal := side.x==0.0
		var normal := Vector3(side.x,0,side.y)
		var tangent := Vector3.RIGHT if horizontal else Vector3.BACK
		var face_span := w if horizontal else d
		var block_depth := d if horizontal else w
		var anchor := Vector3(p.x,0,p.y)+normal*(block_depth*.50)
		var count := maxi(3,floori(face_span/(2.12 if detailed else 2.72)))
		var bay := face_span/float(count)
		var stripe_w := bay*(.66 if detailed else .72)
		var window_shape := Vector3(stripe_w,1.36,.053) if horizontal else Vector3(.053,1.36,stripe_w)
		var divider_shape := Vector3(.058,1.37,.029) if horizontal else Vector3(.029,1.37,.058)
		var sill_shape := Vector3(stripe_w+.15,.072,.13) if horizontal else Vector3(.13,.072,stripe_w+.15)
		var ground_lite := Vector3(bay*.67,1.9,.065) if horizontal else Vector3(.065,1.9,bay*.67)
		for i in range(count):
			var line_pos := anchor+tangent*bay*(float(i)+.5-float(count)*.5)
			if detailed:
				_box(void_pigment,line_pos+Vector3.UP*2.41+normal*.042,ground_lite)
				_box(trim,line_pos+Vector3.UP*2.50+normal*.096,Vector3(.069,2.0,.03) if horizontal else Vector3(.03,2.0,.069))
			for v in range(1,floors):
				var air := line_pos+Vector3.UP*(3.08*float(v)+1.55)
				var shade := "office_lit" if _rng.randf() < (.105 if detailed else .063) else sash
				_box(shade,air+normal*.044,window_shape)
				if detailed:
					_box(trim,air+normal*.080,divider_shape)
					_box(trim,air-Vector3.UP*.70+normal*.085,sill_shape)
		if detailed:
			for n in range(0,count+1,2):
				var trim_at := anchor+tangent*(bay*float(n)-face_span*.5)+normal*.055+Vector3.UP*(h*.52)
				var zed := Vector3(.10,h*.90,.15) if horizontal else Vector3(.15,h*.90,.10)
				_box(trim,trim_at,zed)
		# Longer bands are only near; distant walls retain simple tonal strata.
		for n in range(1,floors,2 if detailed else 3):
			var line_h := 3.08*n+.58
			var band := Vector3(face_span,.15,.10) if horizontal else Vector3(.10,.15,face_span)
			_box(trim,anchor+normal*.055+Vector3.UP*line_h,band)

func _box(key: String, p: Vector3, size: Vector3) -> void:
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append(Transform3D(Basis.from_scale(size),p))

func _pigment(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var c := Color("#777a7e")
	if key.begins_with("wall"):
		c=Color("#"+PALETTES[int(key.right(1))][0])
	elif key.begins_with("window"):
		c=Color("#"+PALETTES[int(key.right(1))][1])
	elif key.begins_with("trim"):
		c=Color("#"+PALETTES[int(key.right(1))][2])
	else:
		var pigments := {
			"mark":"74756c", "mark_dim":"565b59", "curb":"797e7d", "paver":"565c5d",
			"paving_joint":"343a3d", "post":"343f47", "post_foot":"46525a",
			"lamp_lens":"cabe99", "ground_glass":"3b4a54", "office_lit":"b9ad8c",
			"base_stone":"666c6d", "unit":"676873", "marquee":"697e79",
			"printed_schedule":"ada58c", "panel_glass":"738487",
		}
		c=Color("#"+str(pigments.get(key,"777a7e")))
	var m := StandardMaterial3D.new()
	m.albedo_color=c
	m.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
	m.roughness=.86 if not key.begins_with("window") else .58
	if key=="panel_glass":
		m.albedo_color.a=.43
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness=.28
	if key in ["office_lit","lamp_lens"]:
		m.emission_enabled=true
		m.emission=c
		m.emission_energy_multiplier=.21 if key=="office_lit" else .36
	_materials[key]=m
	return m

func _flush() -> void:
	var mesh := BoxMesh.new()
	mesh.size=Vector3.ONE
	for key in _batches:
		var list: Array = _batches[key]
		if list.is_empty():continue
		var stream := MultiMesh.new()
		stream.transform_format=MultiMesh.TRANSFORM_3D
		stream.mesh=mesh
		stream.instance_count=list.size()
		for i in list.size():
			stream.set_instance_transform(i,list[i])
		var layer := MultiMeshInstance3D.new()
		layer.name="CityPrint_"+str(key)
		layer.multimesh=stream
		layer.material_override=_pigment(key)
		# These blocks supply atmospheric silhouettes, not hard sun shadows.
		# The real near-scene tower and street fixtures retain their shadows.
		layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(layer)
	_batches.clear()
