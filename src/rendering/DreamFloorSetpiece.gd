extends Node3D
## Optional procedurally placed night-shift case. All the terminals in a room
## work on the same board. Geometry, keys and the mandatory exit are unchanged.
const SURFACE := preload("res://shaders/dream_floor_projection.gdshader")
const PROPS := preload("res://src/rendering/OfficePropLibrary.gd")
const Puzzle := preload("res://src/rendering/NightShiftPuzzle.gd")
const Console := preload("res://src/ui/NightShiftConsole.gd")
const LOG_CODES := ["A / DISPATCH","B / DISPATCH","C / DISPATCH"]
const AIR_CODES := ["A / RETURN AIR","B / RETURN AIR","C / RETURN AIR"]
const LAB_CODES := ["A / ORIENT","B / PHASE","C / ECHO"]
const LOG_AMBER := Color("#c8a785")
const LAB_LILAC := Color("#bac1d7")

class NearConsole extends Interactable:
	var actor: WeakRef
	func can_interact() -> bool:
		if not super.can_interact(): return false
		var player := actor.get_ref() as Node3D if actor else null
		if not is_instance_valid(player): return false
		var eye := player.global_position + Vector3.UP*1.12
		var to_actor := eye-global_position
		if to_actor.dot(global_basis.z)<.075 or to_actor.length()>1.59: return false
		var exclude: Array[RID] = []
		if player is CollisionObject3D: exclude.append(player.get_rid())
		var from := global_position + global_basis.z*.018
		var query := PhysicsRayQueryParameters3D.create(from,eye,1,exclude)
		return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

var lab := false
var complete := false
var puzzle := Puzzle.new()
var console: Console
var _paper: CanvasLayer
var _ledger_key := ""
var _pending: NearConsole
var _touch_time := 0.0
var _noted := false
var stations: Array[Interactable] = []
var meters: Array[Label3D] = []
var lights: Array[OmniLight3D] = []
var blades: Array[Node3D] = []
var pins: Array[StandardMaterial3D] = []
var _bed: AudioStreamPlayer3D
var _face := Console.Typography.ui_font()
var _clock := 0.0
var _status: Label3D
var _state: Color
static func supports(theme: String) -> bool:
	return theme in ["ARCHIVE","MAINTENANCE","SURREAL"]

static func material_for(bp: FloorBlueprint, is_ceiling: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	mat.set_shader_parameter("theme_code",float(["ARCHIVE","MAINTENANCE","SURREAL"].find(bp.theme_id)))
	mat.set_shader_parameter("tile_width",bp.cell_size)
	mat.set_shader_parameter("ceiling_height",bp.ceiling_height)
	mat.set_shader_parameter("ceiling_panel",is_ceiling)
	return mat

func build(bp: FloorBlueprint, rooms: Array[Dictionary], player: Node3D) -> void:
	lab=bp.theme_id=="SURREAL"
	puzzle.setup(bp.theme_id,bp.seed_hash,bp.floor_number,bp.generator_version)
	_ledger_key = "%d/%d/%s" % [bp.global_seed, bp.floor_number, bp.theme_id]
	complete = GameState.resolved_vignettes.has(_ledger_key)
	puzzle.done = complete
	_state=LAB_LILAC if lab else (Color("#95bfb2") if bp.theme_id=="MAINTENANCE" else LOG_AMBER)
	var viable := _find_places(bp,rooms)
	if viable.is_empty():
		queue_free()
		return
	for i in mini(3,viable.size()):
		var wall: Dictionary=viable[i]
		_station(bp,wall,i,player)
	var first: Dictionary=viable[0]
	var at: Vector3=first["at"]
	var yaw: float=first["yaw"]
	var n:=Vector3(sin(yaw),0,cos(yaw))
	var plate := Node3D.new()
	plate.position = at + Vector3.UP*1.658 + n*.077
	plate.rotation.y = yaw
	add_child(plate)
	_box(plate, Vector3.ZERO,Vector3(.84,.138,.041),_paint(Color("#242729"),.78))
	_status=_mark(plate,"",Vector3(0,0,.023),.0031,24,_state)
	_add_bed(at+Vector3.UP*1.43+n*.27)
	_refresh()

## Prefer a fully clear wall bay within the spawn room, then any other
## accessible room. Actual floor, existing furniture and interactables are
## read from the same blueprint that the builder consumes.
static func _find_places(bp: FloorBlueprint, rooms: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary]=[]
	var reserve: Array[Dictionary]=[]
	for room in rooms:
		for wall: Dictionary in room["walls"]:
			var at: Vector3=wall["at"]
			var yaw:float=wall["yaw"]
			var n:=Vector3(sin(yaw),0,cos(yaw))
			var eye:=at+n*.93
			var tile:=bp.world_to_cell(eye)
			var cell_type:=bp.get_cell(tile.x,tile.y)
			if cell_type!=FloorBlueprint.CellType.FLOOR and cell_type!=FloorBlueprint.CellType.ANOMALY: continue
			if bp.get_room_at(tile.x,tile.y)!=room["id"]: continue
			var clear:=true
			for dr in bp.doors:
				if bp.cell_to_world(dr["cell"]).distance_to(eye)<1.44: clear=false; break
			if not clear: continue
			for f in bp.furniture:
				var p:Vector3=f["pos"]
				var size:Vector2=f["size"]
				var local:Vector3=(eye-p).rotated(Vector3.UP,-float(f["rot_y"]))
				var probe:Vector3=(at+n*.35-p).rotated(Vector3.UP,-float(f["rot_y"]))
				if (absf(local.x)<size.x*.5+.38 and absf(local.z)<size.y*.5+.38) or (absf(probe.x)<size.x*.5+.24 and absf(probe.z)<size.y*.5+.24):
					clear=false; break
			if not clear: continue
			for fixture in bp.interactables:
				var p:Vector3=fixture["pos"]
				if Vector2(eye.x-p.x,eye.z-p.z).length()<1.47: clear=false; break
			if not clear: continue
			reserve.append(wall)
			for existing in out:
				if Vector3(existing["at"]).distance_to(at)<2.12: clear=false; break
			if not clear: continue
			out.append(wall)
			if out.size()==3: return out
	return out if not out.is_empty() else reserve

func _station(bp: FloorBlueprint, wall: Dictionary, i: int, actor_ref: Node3D) -> void:
	var mount := Node3D.new()
	mount.name="PhaseConsole" if lab else "DispatchKiosk"
	mount.position=Vector3(wall["at"])+Vector3.UP*1.22
	mount.rotation.y=wall["yaw"]
	add_child(mount)
	var frame:=_paint(Color("#4d4c47") if lab else Color("#4d5148"),.76)
	var cavity:=_paint(Color("#242429"),.84)
	var rim:=_paint(_state,.65)
	var glow:=_paint(_state,.59,0.0 if lab else .32)
	# A recessed glass readout, stacked metal faceplates and the ribbed
	# grille stay behind the existing physical keys. No light in blackout.
	var steel := _paint(Color("#656862"),.47)
	steel.metallic = .54
	var gasket := _paint(Color("#161d1d"),.7)
	var glass := _paint(Color("#1e2829") if not lab else Color("#22222a"),.48,.0 if lab else .19)
	_box(mount,Vector3(0,.103,.149),Vector3(.882,.316,.008),gasket)
	_box(mount,Vector3(0,.103,.155),Vector3(.855,.284,.007),glass)
	_box(mount,Vector3(0,.116,.160),Vector3(.773,.002,.002),steel)
	_box(mount,Vector3(0,-.158,.149),Vector3(.559,.187,.007),gasket)
	for side in [-1.0,1.0]:
		for y in [-.263,.256]:
			_box(mount,Vector3(side*.489,y,.109),Vector3(.019,.017,.015),steel)
		for slot in 4:
			_box(mount,Vector3(side*.365,-.204-float(slot)*.011,.148),Vector3(.112,.005,.004),gasket)
		_box(mount,Vector3(side*.368,-.16,.152),Vector3(.097,.079,.013),steel)
	_box(mount,Vector3(0,0,.052),Vector3(1.04,.66,.11),frame)
	_box(mount,Vector3(0,.024,.123),Vector3(.93,.54,.044),cavity)
	_box(mount,Vector3(0,-.31,.119),Vector3(1.00,.042,.08),rim)
	_box(mount,Vector3(-.368,-.16,.157),Vector3(.075,.06,.025),glow)
	_box(mount,Vector3(.368,-.16,.157),Vector3(.075,.06,.025),glow)
	var codes: Array = LAB_CODES if lab else (AIR_CODES if puzzle.theme=="MAINTENANCE" else LOG_CODES)
	_mark(mount,codes[i],Vector3(0,.191,.162),.0027,23,_state.lightened(.3))
	meters.append(_mark(mount,"",Vector3(0,.035,.162),.0030,22,Color("#e4e8da")))
	pins.append(glow)
	var control:=PROPS.instantiate("control_switches",Vector2(.53,.13),.17)
	if control:
		control.position=Vector3(0,-.26,.153)
		mount.add_child(control)
	var selector:=NearConsole.new()
	selector.name="SetpieceSwitch%d"%i
	selector.kind="dream_phase" if lab else "dream_dispatch"
	selector.data={"station":i}
	selector.actor=weakref(actor_ref)
	selector.position=Vector3(0,-.10,.235)
	mount.add_child(selector)
	selector.data["touch_world"]=selector.to_global(Vector3(0, -.039584, -.032523))
	selector.triggered.connect(_activate.bind(i))
	stations.append(selector)

	# Three suspended rings read as a lab instrument; clip close to the wall
	# without entering the aisle, never casts a collider. Logistics guide tubes
	# instead route visible amber/green pulses above head height.
	var beam:=OmniLight3D.new()
	beam.name="InstrumentBounce"
	beam.position=Vector3(0,.32,.25)
	beam.omni_range=2.22
	beam.omni_attenuation=1.7
	beam.light_color=_state
	beam.light_energy=0.0 if lab else .36
	beam.shadow_enabled=false
	mount.add_child(beam)
	lights.append(beam)
	var height:=minf(bp.ceiling_height-1.52,1.46)
	var mechanism:=Node3D.new()
	mechanism.name="OpticalRotor" if lab else "TransitGauge"
	mechanism.position=Vector3(0,height,.14)
	mount.add_child(mechanism)
	blades.append(mechanism)
	if lab:
		for ring in 3:
			var rotor:=TorusMesh.new()
			rotor.inner_radius=.26+.064*float(ring)
			rotor.outer_radius=rotor.inner_radius+.015
			rotor.rings=36
			rotor.ring_segments=8
			var mesh:=MeshInstance3D.new()
			mesh.mesh=rotor
			mesh.material_override=rim if ring==1 else glow
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.rotation=Vector3(PI*.5,float(ring-1)*.24,float(ring)*.10)
			mechanism.add_child(mesh)
		_box(mechanism,Vector3.ZERO,Vector3(.12,.12,.12),glow)
	else:
		_box(mechanism,Vector3.ZERO,Vector3(1.24,.20,.25),frame)
		_box(mechanism,Vector3(0,0,.137),Vector3(1.15,.088,.026),cavity)
		for rail in 6:
			_box(mechanism,Vector3(-.42+float(rail)*.17,0,.160),Vector3(.10,.050,.015),glow)

func _activate(inter: Interactable, _player: Node, _i: int) -> void:
	if complete or is_instance_valid(console) or is_instance_valid(_pending):
		return
	_pending = inter as NearConsole
	_touch_time = .27 # Let the short wrist reach finish before freezing the world.

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_pending = null

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_pending):
		return
	var player := _pending.actor.get_ref() as Node3D
	if not is_instance_valid(player) or player.get("is_dead") or not _pending.can_interact():
		_pending = null
		return
	if _touch_time > .135 and _touch_time - delta <= .135:
		if DisplayServer.get_name() != "headless":
			AudioManager.play_sfx_3d("ui_click", _pending.global_position, -15.0, .83)
	_touch_time -= delta
	if _touch_time > 0.0:
		return
	var station: int = _pending.data.station
	_pending = null
	_paper = CanvasLayer.new()
	_paper.name = "OvertimeRecords"
	_paper.layer = 42
	add_child(_paper)
	console = Console.new()
	console.name = "NightShiftConsole"
	console.setup(puzzle,station)
	console.submitted.connect(_on_solved)
	console.dismissed.connect(_on_closed)
	_paper.add_child(console)

func _on_solved() -> void:
	if complete or not puzzle.done or GameState.resolved_vignettes.has(_ledger_key):
		return
	complete = true
	GameState.resolved_vignettes.append(_ledger_key)
	GameState.modify_composure(15.0)
	_refresh()

func _on_closed() -> void:
	if is_instance_valid(_paper):
		_paper.queue_free()
	console = null
	_paper = null
	_refresh()
	if complete:
		GameState.message_logged.emit(Puzzle.STAMPS[puzzle.theme])
	elif not _noted:
		_noted = true
		GameState.message_logged.emit("夜班记录 · " + str(Puzzle.HEADINGS[puzzle.theme]) + "：本层任一同类终端可续办。")

func _refresh() -> void:
	_status.text = "已核验   /   FILED" if complete else Puzzle.HEADINGS[puzzle.theme]
	for i in stations.size():
		var text := "已归档"
		if not complete:
			match puzzle.theme:
				"ARCHIVE":
					text = puzzle.clue_text(i % puzzle.clues.size()).replace(" ", "")
				"MAINTENANCE":
					text = ["送风  /  左上", "回风  /  右下", "12 间  /  全通"][i]
				"SURREAL":
					text = ["A 带动 B", "B 带动 C", "C 带动 A"][i] + " ×%d" % puzzle.coupling
		meters[i].text = text
		stations[i].enabled = not complete
		stations[i].prompt_text = "[E] " + str(Puzzle.HEADINGS[puzzle.theme]) + " · 选做"
		var tint := Color("#b7d1b8") if complete else _state
		pins[i].emission_energy_multiplier = 0.0 if lab else (.47 if complete else .18)
		pins[i].albedo_color = tint
		pins[i].emission = tint
		lights[i].light_color = tint

func _process(delta: float) -> void:
	_clock += delta
	for i in blades.size():
		if lab:
			var angle := 0.0
			if not complete:
				angle = float(puzzle.values[i]-2)*.27 + sin(_clock*.58+float(i))*.18
			blades[i].rotation.y = lerp_angle(blades[i].rotation.y, angle, minf(1.0,delta*3.7))
		else:
			lights[i].light_energy = .46 if complete else .33+.10*sin(_clock*2.2+float(i)*1.8)

func _add_bed(at:Vector3) -> void:
	# Two quiet local signatures, generated offline; no imported or network
	# audio, and the emitter leaves together with its floor.
	var wav:=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=11025
	wav.loop_mode=AudioStreamWAV.LOOP_FORWARD
	var frames:=wav.mix_rate*3
	var samples:=PackedByteArray()
	samples.resize(frames*2)
	for i in frames:
		var a:=float(i)*TAU/float(frames)
		var partial:= sin(a*(147.0 if lab else 168.0))*.39 + sin(a*(198.0 if lab else 174.0))*.19
		var pulse:=.50+.50*sin(a*(1.0 if lab else 3.0))
		var drift:=sin(a*276.0+sin(2.0*a)*.08)*.14
		samples.encode_s16(i*2,roundi((partial+drift)*pulse*1900.0))
	wav.data=samples
	wav.loop_end=frames
	_bed=AudioStreamPlayer3D.new()
	_bed.name="InstrumentDrone"
	_bed.position=at
	_bed.stream=wav
	_bed.volume_db=-13.0
	_bed.max_distance=8.0
	add_child(_bed)
	if DisplayServer.get_name()!="headless" and AudioServer.get_driver_name()!="Dummy": _bed.play()


func _exit_tree() -> void:
	if is_instance_valid(_bed):
		_bed.stop()
		_bed.stream=null

func _paint(c:Color,r:float,emission:=0.0)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=r
	if emission>0:
		m.emission_enabled=true
		m.emission=c
		m.emission_energy_multiplier=emission
	return m

func _box(parent:Node3D,p:Vector3,dim:Vector3,mat:Material)->void:
	var model:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=dim
	model.mesh=mesh
	model.position=p
	model.material_override=mat
	model.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)

func _mark(parent:Node3D,value:String,at:Vector3,px:float,size:int,c:Color)->Label3D:
	var l:=Label3D.new()
	l.font = _face
	l.text=value
	l.position=at
	l.pixel_size=px
	l.font_size=size
	l.modulate=c
	l.outline_size=3
	l.shaded=lab
	parent.add_child(l)
	return l
