extends "res://src/rendering/NightShiftEcologies.gd"
## Exterior sightlines for perimeter offices. Nothing cuts the wall or moves
## the walkable boundary. All coordinates here are local to a glazed run.
const VIEW := preload("res://shaders/night_frontage.gdshader")
const SHAFT := preload("res://shaders/night_casement_light.gdshader")
const LIMIT := 3
const COAT := Color("#405351")
const REVEAL := Color("#202b2e")
const ALLOY := Color("#a5a58e")

static func exposed(bp: FloorBlueprint, at: Vector3, axis: Basis) -> bool:
	var step := Vector2i(roundi(-axis.z.x),roundi(-axis.z.z))
	var wall := bp.world_to_cell(at-axis.z*.15)
	if bp.get_cell(wall.x,wall.y) != FloorBlueprint.CellType.WALL:
		return false
	while bp.in_bounds(wall.x,wall.y):
		if bp.is_walkable(wall.x,wall.y):
			return false
		wall += step
	return true

static func eligible(bp: FloorBlueprint, room: Dictionary) -> bool:
	if bp.theme_id not in ["OFFICE","SAFE_FLOOR","COMMERCIAL"]:
		return false
	if room.is_exit or room.get("service_kitchen",false) or room.has("armoury"):
		return false
	return room.room_type in ["cubicle_bullpen","executive_office","conference_room","cafeteria",
		"safe_lounge","retail_gallery","atrium_lounge","pantry"]

# Group neighbours by actual position: a room alternates opposing faces in
# its wall array. Never bridge even a single missing, reserved or stair tile.
static func select_run(bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary], free: Array[int]) -> Array[int]:
	var best: Array[int] = []
	if not eligible(bp,room):
		return best
	var available := {}
	var score := -INF
	for j in free:
		var wall := walls[j]
		var axis := Basis(Vector3.UP,float(wall.yaw))
		if not exposed(bp,wall.at,axis):
			continue
		var ok := true
		for depth in [.48,1.48]:
			var c := bp.world_to_cell(wall.at + axis.z*bp.cell_size*float(depth))
			if not bp.is_walkable(c.x,c.y) or bp.get_room_at(c.x,c.y)!=room.id:
				ok = false
		if ok:
			available[bp.world_to_cell(wall.at-axis.z*.2)] = j
	for key: Vector2i in available:
		var first: int = available[key]
		var w := walls[first]
		var basis := Basis(Vector3.UP,float(w.yaw))
		var step := Vector2i(roundi(basis.x.x),roundi(basis.x.z))
		var run: Array[int] = [first]
		for k in range(1,3):
			var n: int = available.get(key+k*step,-1)
			if n < 0 or not is_equal_approx(walls[n].yaw,w.yaw):
				break
			run.append(n)
		var focus: Vector3 = (w.at+walls[run[-1]].at)*.5
		var central := absf(basis.x.dot(focus-bp.cell_to_world(room.center)))
		var view_bonus := 1.35 if room.is_spawn and is_zero_approx(float(w.yaw)) else 0.
		var noise := float(posmod(hash([bp.seed_hash,key]),100))*.007
		var merit := run.size()*1.67 + view_bonus + noise - central*.11
		if merit > score:
			score=merit
			best=run
	return best

static func install(parent: Node3D, bp: FloorBlueprint, room: Dictionary, walls: Array[Dictionary],
		run: Array[int], overhead: Array[Node3D]) -> void:
	var w := walls[run[0]]
	var axis := Basis(Vector3.UP,float(w.yaw))
	var at: Vector3 = (w.at+walls[run[-1]].at)*.5 - axis.z*.048
	var bay := Node3D.new()
	bay.name = "WorkingLate_%02d" % room.id
	bay.transform = Transform3D(axis,at)
	bay.set_meta("bays",run.size())
	parent.add_child(bay)
	overhead.append(bay)
	var scene := new()
	var width := bp.cell_size*run.size()-.23
	var sill := 1.196 if bp.theme_id=="COMMERCIAL" else 1.025
	var top := minf(bp.ceiling_height-.275,3.11)
	var warm := posmod(bp.seed_hash,5) in [1,2] or bp.theme_id == "SAFE_FLOOR"
	var rng := RandomNumberGenerator.new()
	rng.seed=hash([bp.seed_hash,room.id,"blind"])
	var count := run.size()*2
	var drop := rng.randi_range(2,6)
	var shade := .84 if warm else .09
	scene._frame(width,sill,top,count,drop,rng)
	_mount(bay,scene._bake(),"WeatherGaskets",57.)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(width-.07,top-sill-.06)
	var city := ShaderMaterial.new()
	city.shader = VIEW
	city.set_shader_parameter("district",float(posmod(hash([bp.seed_hash,w.yaw]),431)))
	city.set_shader_parameter("dimensions",mesh.size)
	city.set_shader_parameter("dusk",shade)
	mesh.material=city
	var view := MeshInstance3D.new()
	view.mesh=mesh
	view.position=Vector3(0.,(sill+top)*.5,.021)
	view.name="LastTrainHome"
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bay.add_child(view)
	# The light footprint is checked against the first two complete rows of
	# the same room. Cast only inward, with a fade before the opposite wall.
	var imprint := PlaneMesh.new()
	var length := bp.cell_size*1.84
	imprint.size=Vector2(width,length)
	var light_mat := ShaderMaterial.new()
	light_mat.shader=SHAFT
	light_mat.set_shader_parameter("panes",float(count))
	light_mat.set_shader_parameter("slant",rng.randf_range(-.12,.12))
	light_mat.set_shader_parameter("louvers",float(drop)*.047)
	light_mat.set_shader_parameter("dusk",shade)
	imprint.material=light_mat
	var cast := MeshInstance3D.new()
	cast.name="LightThroughBlinds"
	cast.mesh=imprint
	cast.position=Vector3(0,.003,length*.5)
	cast.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cast.visibility_range_end=27.
	bay.add_child(cast)
	var source := SpotLight3D.new()
	source.name="ColdFrontage"
	source.position=Vector3(0.,top-.36,.14)
	source.basis=Basis.looking_at(Vector3(0.,-.80,1.),Vector3.UP)
	source.spot_range= minf(4.15,length)
	source.spot_angle=23. if count==2 else 33.
	source.spot_angle_attenuation=.87
	source.light_color=Color("#ffd5a8") if warm else Color("#9acbd8")
	source.light_energy=2.85
	source.shadow_enabled=false
	source.distance_fade_enabled=true
	source.distance_fade_begin=16.
	source.distance_fade_length=6.
	bay.add_child(source)

func _frame(w: float, low: float, top: float, count: int, drop: int, rng: RandomNumberGenerator) -> void:
	var h := top-low
	var mid := (top+low)*.5
	var span := w/count
	var paint := COAT.lerp(ALLOY,rng.randf_range(.0,.21))
	_block(Vector3(0,mid,.006),Vector3(w+.043,h+.06,.024),REVEAL)
	_block(Vector3(0,low,.071),Vector3(w+.122,.068,.148),paint)
	_block(Vector3(0,low+.033,.071),Vector3(w+.128,.014,.153),ALLOY)
	_block(Vector3(0,top,.049),Vector3(w+.046,.093,.098),paint)
	for j in count+1:
		var x := j*span-.5*w
		var closed := j%2==0
		var thickness := .071 if closed else .041
		_block(Vector3(x,mid,.052),Vector3(thickness,h,.096),paint)
		_block(Vector3(x,mid,.091),Vector3(thickness+.012,h,.012),REVEAL)
		_block(Vector3(x,mid,.102),Vector3(thickness-.005,h,.021),paint)
		_block(Vector3(x-.008,mid,.112),Vector3(.007,h,.006),ALLOY)
		if j==count:
			break
		_block(Vector3(x+.5*span,low+h*.566,.067),Vector3(span-.034,.044,.057),paint)
		if not closed:
			_block(Vector3(x+.061,low+.22,.110),Vector3(.101,.027,.03),ALLOY)
	for j in count/2:
		var x := float(2*j+1)*span-w*.5
		var tilt := rng.randf_range(-.44,-.22)
		var louvers := drop+rng.randi_range(-1,3)
		var valance := Color("#91a097").lerp(Color("#aa9b79"),rng.randf())
		_block(Vector3(x,top-.065,.105),Vector3(2.*span-.057,.076,.099),valance.darkened(.21))
		for i in louvers:
			_block(Vector3(x,top-.106-.059*i,.12),Vector3(2.*span-.081,.027,.074),valance,.027,Basis(Vector3.RIGHT,tilt))
		for side in [-1,1]:
			_block(Vector3(x+float(side)*span*.75,top-.08-.030*louvers,.15),Vector3(.012,.059*louvers+.02,.006),REVEAL)
		if rng.randf() < .62:
			var cord := rng.randf_range(.58,.93)
			_block(Vector3(x+.847*span,top-.085-.5*cord,.147),Vector3(.007,cord,.008),ALLOY)
			_block(Vector3(x+.847*span,top-.085-cord,.147),Vector3(.023,.046,.019),REVEAL)

