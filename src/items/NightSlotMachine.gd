class_name NightSlotMachine
extends StaticBody3D
## In-world, single-player novelty cabinet. No external currencies or services.
## The game owns the run's coins and prizes; this object owns three-spin credit.
signal spin_finished(symbols: Array[int], reward: String)

const CABINET_SIZE := Vector3(.94, 1.72, .58)
const SYMBOL_COUNT := 6
const SLICE := TAU / SYMBOL_COUNT
const REWARD_KEYS := ["swarm", "ammo", "laser"]
const REEL_Y := 1.265
const REEL_Z := .208

var kind := "arcade_cabinet"
var data: Dictionary = {}
var remaining_spins := 0
var spinning := false
var last_result: Array[int] = []
var _winner := ""
var _rolled: Array[int] = []
var _rng := RandomNumberGenerator.new()
var _debit: Callable
var _award: Callable
var _record: Dictionary = {}
var _reels: Array[Node3D] = []
var _lever: Node3D
var _chute_flap: Node3D
var _coin: Node3D
var _status: Label3D
var _nearby: Label3D
var _lamps: Array[MeshInstance3D] = []
var _lamp_mats: Array[StandardMaterial3D] = []
var _tray := Vector3(0, .43, .60)
var _since_message := 0.0
var _fx: AudioStreamPlayer3D
var _pop := AudioStreamWAV.new()
var _ding := AudioStreamWAV.new()
var _pull := AudioStreamWAV.new()
var _palette: Dictionary = {}
var _batches: Dictionary = {}
var _closer: Node3D
var _symbols: Array[StandardMaterial3D] = []
var _spin_stamp := 0

func configure(seed_value: int, debit_coin: Callable, grant_reward: Callable, state_record: Dictionary = {}) -> void:
	_rng.seed = seed_value
	_debit = debit_coin
	_award = grant_reward
	_record = state_record
	remaining_spins = clampi(int(_record.get("remaining_spins", 0)),0,3)
	if _record.has("rng_state"):
		_rng.state = int(str(_record["rng_state"]))
	if is_node_ready():
		_refresh_status()
		_resume_pending()

func _ready() -> void:
	add_to_group("interactables")
	var shape := BoxShape3D.new()
	shape.size = CABINET_SIZE
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0, CABINET_SIZE.y * .5, 0)
	add_child(collision)
	_build_art()
	_make_sound()
	_refresh_status()
	_resume_pending()

func can_interact() -> bool:
	return true

func get_prompt() -> String:
	return ""

func interaction_hint() -> String:
	if spinning:
		return "检票中"
	if remaining_spins > 0:
		return "E  拉杆  ·  余 %d 次" % remaining_spins
	return "E  投一枚代币  /  三次"

func accepts_interaction_from(actor: Node) -> bool:
	if not actor is Node3D:
		return false
	var at := to_local((actor as Node3D).global_position)
	return at.z >= .10 and absf(at.x) < 1.36 and absf(at.y) < .95 and Vector2(at.x,at.z).length_squared() <= 2.72*2.72

func interact(player: Node = null) -> bool:
	if spinning or not is_node_ready() or (player != null and not accepts_interaction_from(player)):
		return false
	if remaining_spins == 0:
		if not _debit.is_valid() or not _debit.call():
			_flash_status("代  币  不  足",Color("#f7a084"))
			_play_sound(_pop, .66)
			return false
		remaining_spins = 3
		_animate_coin()
	remaining_spins -= 1
	_rolled = _roll_symbols()
	_record["remaining_spins"] = remaining_spins
	_record["rng_state"] = str(_rng.state)
	_record["pending_symbols"] = _rolled.duplicate()
	_start_spin()
	return true

func _resume_pending() -> void:
	var data: Variant = _record.get("pending_symbols", [])
	if spinning or not data is Array or data.size() != 3:
		return
	_rolled.clear()
	for value in data:
		_rolled.append(clampi(int(value),0,SYMBOL_COUNT-1))
	_start_spin()

func _start_spin() -> void:
	spinning = true
	_since_message = 0.0
	_spin_stamp += 1
	_winner = reward_for(_rolled)
	_refresh_status()
	_animate_spin()

func _roll_symbols() -> Array[int]:
	# The cabinet pays often enough to matter in a short roguelite run.
	# Non-winning faces are otherwise independent; no fabricated near misses.
	var result: Array[int] = []
	if _rng.randf() < .24:
		var die := _rng.randf()
		var jackpot := 2 if die < .10 else (0 if die < .44 else 1)
		result = [jackpot, jackpot, jackpot]
	else:
		for i in 3:
			result.append(_rng.randi_range(0,SYMBOL_COUNT-1))
		if result[0] == result[1] and result[1] == result[2]:
			result[2] = (result[2] + _rng.randi_range(1,SYMBOL_COUNT-1)) % SYMBOL_COUNT
	return result

static func reward_for(symbols: Array[int]) -> String:
	if symbols.size() == 3 and symbols[0] == symbols[1] and symbols[0] == symbols[2] and symbols[0] >= 0 and symbols[0] < REWARD_KEYS.size():
		return REWARD_KEYS[symbols[0]]
	return ""

func _animate_spin() -> void:
	_play_sound(_pull,.90)
	var lever_tween := create_tween()
	lever_tween.tween_property(_lever,"rotation:x",.19,.075).set_trans(Tween.TRANS_SINE)
	lever_tween.tween_property(_lever,"rotation:x",1.04,.145).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	lever_tween.tween_interval(.06)
	lever_tween.tween_property(_lever,"rotation:x",-.055,.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	lever_tween.tween_property(_lever,"rotation:x",0.0,.11).set_trans(Tween.TRANS_SINE)
	var tw := create_tween().set_parallel()
	for i in 3:
		var reel := _reels[i]
		var from := fposmod(reel.rotation.x,TAU)
		reel.rotation.x = from
		var finish := -float(_rolled[i])*SLICE
		var target := from + fposmod(finish - from, TAU) + TAU * (3 + i)
		var duration := 1.00 + .25 * i
		var delay := .14 + .065 * i
		tw.tween_method(_turn_reel.bind(reel,from,target),0.0,1.0,duration).set_delay(delay)
		tw.tween_callback(_stop_reel.bind(i, _spin_stamp)).set_delay(delay + duration * .87)
	if _winner in ["ammo", "laser"]:
		tw.tween_callback(_open_chute).set_delay(1.58)
	tw.chain().tween_callback(_finish_spin.bind(_spin_stamp))

func _turn_reel(t: float, reel: Node3D, from: float, target: float) -> void:
	reel.rotation.x = reel_angle(t, from, target)

static func reel_angle(t: float, from: float, target: float) -> float:
	# Integrated cosine speed ramp: zero to full speed, coast, then brake.
	# The last thirteen percent is the pawl overshoot spring, not another face.
	const LATCH := .87
	if t >= LATCH:
		var u := clampf((t - LATCH) / (1.0 - LATCH),0,1)
		return target + .090 * sin(u * TAU) * pow(1.0 - u, 1.75)
	var x := clampf(t / LATCH,0,1)
	const RAMP := .22
	var area: float
	if x < RAMP:
		area = .5 * (x - RAMP / PI * sin(PI*x/RAMP))
	elif x <= 1.0-RAMP:
		area = x - .5*RAMP
	else:
		var tail := 1.0-x
		area = 1.0-RAMP-.5*(tail-RAMP/PI*sin(PI*tail/RAMP))
	return lerpf(from,target,area/(1.0-RAMP))

func _animate_coin() -> void:
	_coin.position = Vector3(.347,.94,.392)
	_coin.visible = true
	var tween := create_tween()
	tween.tween_property(_coin,"position:z",.282,.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_coin.hide)

func _open_chute() -> void:
	var tween := create_tween()
	tween.tween_property(_chute_flap,"rotation:x",-1.13,.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(.55)
	tween.tween_property(_chute_flap,"rotation:x",.11,.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_chute_flap,"rotation:x",0,.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _stop_reel(index: int, stamp: int) -> void:
	if not spinning or stamp != _spin_stamp:
		return
	_play_sound(_pop, .88 + .12 * index)

func _finish_spin(stamp: int) -> void:
	if not spinning or stamp != _spin_stamp:
		return
	for i in 3:
		_reels[i].rotation.x = -float(_rolled[i])*SLICE
	last_result = _rolled.duplicate()
	var award_id := _winner
	_record.erase("pending_symbols")
	spinning = false
	match award_id:
		"swarm": _flash_status("警报  /  下一层增援",Color("#ff8b70"))
		"ammo": _flash_status("补给  /  检查奖品口",Color("#dbeaab"))
		"laser": _flash_status("未知信号  /  奖品口",Color("#8af2de"))
		_: _flash_status("本  次  未  中",Color("#efd193"))
	if not award_id.is_empty():
		_play_sound(_ding,1.0 if award_id != "swarm" else .66)
		if _award.is_valid():
			_award.call(award_id,to_global(_tray))
	spin_finished.emit(last_result,award_id)

func _process(delta: float) -> void:
	if not is_instance_valid(_closer):
		_closer = get_tree().get_first_node_in_group("player") as Node3D
	if is_instance_valid(_closer):
		_nearby.visible = accepts_interaction_from(_closer)
	else:
		_nearby.visible = false
	if _since_message > 0:
		_since_message -= delta
		if _since_message <= 0:
			_refresh_status()
	var t := float(Time.get_ticks_msec()) * .001
	for i in _lamp_mats.size():
		var lit := spinning or i < remaining_spins or (_since_message > 0 and not _winner.is_empty())
		var pulse := (.66 + .32*sin(12.0*t + float(i)*1.65)) if spinning else 1.0
		_lamp_mats[i].emission_energy_multiplier = (.92 * pulse) if lit else .07

func _refresh_status() -> void:
	_status.modulate = Color("#e9d4a1")
	_status.text = "—    —    —" if spinning else ("票余  %02d" % remaining_spins if remaining_spins > 0 else "01 枚 / 03 次")
	_nearby.text = interaction_hint()

func _flash_status(text: String,color: Color) -> void:
	_status.text = text
	_status.modulate = color
	_nearby.text = interaction_hint()
	_since_message = 2.8

func _build_art() -> void:
	_palette["black"] = _mat("#222c2b",.73)
	_palette["ink"] = _mat("#151c1b",.83)
	_palette["wood"] = _mat("#594332",.79)
	_palette["grain"] = _mat("#6d5440",.86)
	_palette["worn"] = _mat("#8b7354",.73)
	_palette["jade"] = _mat("#364d47",.72)
	_palette["light_jade"] = _mat("#537068",.81)
	_palette["dark_jade"] = _mat("#283a34",.78)
	_palette["edge"] = _mat("#a58a55",.52,.45)
	_palette["dark_edge"] = _mat("#645237",.58,.35)
	_palette["tray"] = _mat("#6b705f",.55,.63)
	_palette["marquee"] = _mat("#342620",.66,.04,.35)
	_palette["reel"] = _mat("#d4c597",.71,.04,.35)
	_palette["pull_knob"] = _mat("#9e5643",.47,.17)
	_palette["rubber"] = _mat("#1c2421",.91)
	_palette["edge_glint"] = _mat("#b49761",.43,.36)
	# One continuous formed cabinet, with a sloped control deck and sweep at
	# shoulder height. Matched inset side panels keep the profile visible at 3/4.
	var silhouette := PackedVector2Array([
		Vector2(-.274,.11), Vector2(.189,.11), Vector2(.218,.153),
		Vector2(.225,.90), Vector2(.323,1.015), Vector2(.334,1.080),
		Vector2(.248,1.173), Vector2(.227,1.565), Vector2(.191,1.671),
		Vector2(.127,1.705), Vector2(-.210,1.705), Vector2(-.270,1.636),
	])
	_shell_profile(silhouette,.425,.032,"jade")
	_block(Vector3(0,.075,-.003),Vector3(.94,.13,.56),"rubber")
	_block(Vector3(0,.143,-.008),Vector3(.865,.022,.534),"dark_edge")
	for side in [-1.0,1.0]:
		var x: float = side * .431
		var panel := PackedVector2Array([
			Vector2(-.232,.205),Vector2(.197,.205),Vector2(.183,.869),
			Vector2(.226,1.035),Vector2(.175,1.16),Vector2(.156,1.517),
			Vector2(.102,1.613),Vector2(-.189,1.613),Vector2(-.232,1.55),
		])
		_side_plate(panel,x,.011,"dark_jade")
		for i in panel.size():
			var aa := panel[i]
			var bb := panel[(i+1)%panel.size()]
			_trim_link(Vector3(x+side*.010,aa.y,aa.x),Vector3(x+side*.010,bb.y,bb.x),.004,"dark_edge")
		# Recessed louvre bank and die-stamped enamel side badge.
		_block(Vector3(x+side*.010,.435,-.046),Vector3(.010,.184,.282),"ink")
		for i in 7:
			_block(Vector3(x+side*.017,.374+.021*i,-.046),Vector3(.016,.009,.248),"tray")
		var plate := _title(self,"07   /   工务",Vector3(x+side*.015,1.270,-.039),.036,Color("#ccbe90"),true)
		plate.rotation.y = side*PI*.5
		for i in 32:
			var y := .23 + .66 * (.5+.5*sin(8.347*i))
			var z := -.222 + .34*(.5+.5*cos(7.31*i))
			if y > .33 and y < .53:
				continue
			_block(Vector3(x+side*.006,y,z),Vector3(.0016,.0028,.007+.019*absf(sin(i))),"light_jade" if i%4==0 else "jade")
	# Raised slotted marquee over a recessed inset, with no exposed corners.
	_block(Vector3(0,1.565,.190),Vector3(.87,.25,.170),"edge")
	_block(Vector3(0,1.570,.278),Vector3(.824,.212,.018),"dark_edge")
	_block(Vector3(0,1.57,.290),Vector3(.796,.182,.013),"marquee")
	_block(Vector3(0,1.636,.300),Vector3(.65,.006,.008),"edge_glint")
	_block(Vector3(0,1.492,.300),Vector3(.65,.006,.008),"edge_glint")
	for x in [-.36,.36]:
		_block(Vector3(x,1.565,.306),Vector3(.014,.129,.006),"dark_edge")
	_title(self,"夜  班  兑  换",Vector3(0,1.590,.306),.042,Color("#f0ce8b"), true)
	_title(self,"INTERNAL  AMUSEMENTS   •   UNIT 07",Vector3(0,1.518,.306),.015,Color("#efd5a5"), true)
	# Recessed individual reel windows: top and bottom metal lips crop the
	# actual spinning drummesh without a mock numeric counter in its place.
	_block(Vector3(0,REEL_Y,.132),Vector3(.8,.334,.045),"ink")
	for x in [-.398,-.13,.13,.398]:
		_block(Vector3(x,REEL_Y,.268),Vector3(.028,.304,.098),"dark_edge")
		_block(Vector3(x,REEL_Y,.321),Vector3(.014,.302,.011),"edge")
	for side in [-1.0,1.0]:
		_block(Vector3(0,REEL_Y+side*.112,.256),Vector3(.799,.082,.151),"black")
		_block(Vector3(0,REEL_Y+side*.100,.330),Vector3(.798,.014,.012),"edge")
	# Angled counter, old coin plate, recessed landing chute with raised lip.
	_block(Vector3(0,1.081,.171),Vector3(.87,.108,.284),"jade")
	_block(Vector3(0,1.035,.306),Vector3(.87,.012,.014),"edge")
	_block(Vector3(0,.909,.196),Vector3(.84,.23,.129),"light_jade")
	_block(Vector3(0,.918,.269),Vector3(.54,.103,.025),"dark_jade")
	_block(Vector3(0,.918,.284),Vector3(.509,.082,.009),"ink")
	_status = _title(self,"",Vector3(0,.918,.292),.026,Color("#e9d4a1"),true)
	for i in 3:
		var x := -.066 + i * .066
		_block(Vector3(x,.994,.317),Vector3(.042,.022,.012),"dark_edge")
		var lit := _mat("#c89d5c",.48,.0,.10)
		_lamp_mats.append(lit)
		_lamps.append(_dynamic_box(self,Vector3(x,.994,.326),Vector3(.028,.012,.006),lit))
	_block(Vector3(.347,.92,.268),Vector3(.118,.154,.022),"dark_edge")
	_block(Vector3(.347,.92,.284),Vector3(.090,.129,.011),"edge")
	_block(Vector3(.347,.94,.294),Vector3(.052,.010,.007),"ink")
	_block(Vector3(.347,.894,.301),Vector3(.035,.022,.013),"pull_knob")
	_title(self,"投币",Vector3(.347,.973,.294),.014,Color("#e5d4a7"),true)
	_block(Vector3(0,.505,.182),Vector3(.79,.565,.117),"dark_jade")
	# Split the service door around the outlet instead of drawing a black decal.
	_block(Vector3(0,.635,.244),Vector3(.68,.230,.018),"jade")
	_block(Vector3(0,.300,.244),Vector3(.68,.116,.018),"jade")
	for x in [-.281,.281]:
		_block(Vector3(x,.440,.244),Vector3(.118,.164,.018),"jade")
	for x in [-.334,.334]:
		_block(Vector3(x,.525,.255),Vector3(.007,.443,.007),"edge")
	for n in 5:
		var x := -.10+.05*n
		for k in 2:
			_block(Vector3(x,.678-.023*k,.259),Vector3(.036,.007,.006),"ink")
	_block(Vector3(0,.439,.233),Vector3(.447,.151,.024),"ink")
	_chute_flap = Node3D.new()
	_chute_flap.name = "PrizeGate"
	_chute_flap.position = Vector3(0,.519,.267)
	add_child(_chute_flap)
	_dynamic_box(_chute_flap,Vector3(0,-.057,0),Vector3(.423,.109,.018),_palette["rubber"])
	_dynamic_box(_chute_flap,Vector3(0,-.104,.011),Vector3(.405,.013,.010),_palette["tray"])
	for i in 10:
		_dynamic_box(_chute_flap,Vector3(-.182+.04*i,-.052,.011),Vector3(.003,.060,.006),_palette["dark_jade"])
	_block(Vector3(0,.421,.267),Vector3(.529,.025,.162),"tray")
	_block(Vector3(0,.449,.353),Vector3(.518,.029,.014),"edge")
	for x in [-.255,.255]:
		_block(Vector3(x,.457,.290),Vector3(.018,.090,.13),"dark_edge")
	_title(self,"奖  品  落  口",Vector3(0,.573,.266),.023,Color("#e2cfa0"),true)
	_title(self,"值班室专用    /    ASSET 07–39",Vector3(0,.268,.269),.015,Color("#d6c29c"),false)
	for x in [-.36,.36]:
		for y in [.25,.75,1.07,1.67]:
			var z := .263 if y < 1.1 else .315
			_screw(Vector3(x,y,z))
	# Dry lacquer scratches, mostly at the knob-side and below the tray.
	for i in 37:
		var x := cos(14.43*i)*.36
		var y := .27 + .38 * (.5 + .5*sin(17.0*i))
		if absf(x)<.24 and y>.39 and y<.59:
			continue
		_block(Vector3(x,y,.264),Vector3(.009+.011*absf(sin(float(i))),.0013,.0017),"light_jade")
	# Press lever assembly rotates about its actual cylindrical pivot.
	_pivot_cap(Vector3(.46,.964,.057),.071,.095,_palette["dark_edge"])
	_lever = Node3D.new()
	_lever.name = "Lever"
	_lever.position = Vector3(.518,.966,.057)
	add_child(_lever)
	_dynamic_box(_lever,Vector3(0,.097,0),Vector3(.024,.199,.027),_palette["tray"])
	_dynamic_box(_lever,Vector3(0,.179,0),Vector3(.027,.122,.029),_palette["tray"])
	_dynamic_box(_lever,Vector3(0,.046,0),Vector3(.034,.069,.038),_palette["dark_edge"])
	_dynamic_box(_lever,Vector3(0,.211,0),Vector3(.032,.021,.032),_palette["edge_glint"])
	var knob := SphereMesh.new()
	knob.radius=.050
	knob.height=.087
	knob.radial_segments=16
	knob.rings=8
	_add_mesh(_lever,knob,Vector3(0,.247,0),_palette["pull_knob"])
	_coin = Node3D.new()
	_coin.name = "CoinFeed"
	add_child(_coin)
	_coin.visible = false
	var coin := CylinderMesh.new()
	coin.top_radius = .020
	coin.bottom_radius = .020
	coin.height = .0035
	coin.radial_segments = 24
	_add_mesh(_coin,coin,Vector3.ZERO,_palette["edge_glint"])
	_setup_reels()
	_flush_meshes()
	_nearby = _title(self,"",Vector3(0,.799,.276),.024,Color("#f8df9b"),true)
	_nearby.visible=false

func _setup_reels() -> void:
	for symbol in SYMBOL_COUNT:
		var m := _mat("#ffffff",.68,.0,.12)
		var texture := _symbol_texture(symbol)
		m.albedo_texture = texture
		m.emission_texture = texture
		m.emission = Color("#fff1c6")
		_symbols.append(m)
	var drum := CylinderMesh.new()
	drum.top_radius = .109
	drum.bottom_radius = .109
	drum.height = .213
	drum.radial_segments = SYMBOL_COUNT
	drum.rings = 0
	for i in 3:
		var carrier := Node3D.new()
		carrier.name = "Reel%d" % (i + 1)
		carrier.position = Vector3(-.26+.26*i, REEL_Y, REEL_Z)
		add_child(carrier)
		var core := _add_mesh(carrier,drum,Vector3.ZERO,_palette["reel"])
		core.rotation.z = PI * .5
		_reels.append(carrier)
		for symbol in SYMBOL_COUNT:
			var spin := Basis(Vector3.RIGHT,SLICE * float(symbol))
			var face := QuadMesh.new()
			face.size = Vector2(.217,.126)
			var piece := _add_mesh(carrier,face,spin * Vector3(0,0,.111),_symbols[symbol])
			piece.basis = spin
		carrier.rotation.x = -float(3+i)*SLICE

func _symbol_texture(symbol: int) -> ImageTexture:
	# Original lithographic stamps inspired by the building's wayfinding
	# pictograms. Each crest is made of vector curves, not emoji or copied art.
	var out := ""
	match symbol:
		0: # Triple-eye hazard stamp.
			out='<path d="M48 13c7-7 12 0 14 5l24 44c4 8-3 15-10 15H20c-7 0-13-7-10-15l24-44c2-5 9-10 14-5Z" fill="#a25241"/><path d="M24 53q24-27 48 0-24 22-48 0z" fill="#e9d7aa"/><circle cx="48" cy="53" r="10" fill="#704336"/><circle cx="49" cy="51" r="4" fill="#f6e5b7"/><circle cx="48" cy="33" r="4" fill="#e9d7aa"/><path d="M22 67h52" stroke="#e9d7aa" stroke-width="3"/>'
		1: # Three inventory rounds; reading as capacities, not branded weapons.
			out='<path d="M9 66q39 14 78 0l-7 14H16z" fill="#8d743f"/><g fill="#566951" stroke="#365244" stroke-width="3"><path d="M22 63V33l8-13 8 13v30z"/><path d="M40 63V24l8-13 8 13v39z"/><path d="M58 63V33l8-13 8 13v30z"/></g><path d="M22 53h16m2-1h16m2 1h16" stroke="#d4bf89" stroke-width="4"/>'
		2: # Impossible star / beam emitter.
			out='<path d="M48 7l9 22 20-5-10 21 20 12-22 3-2 22-15-17-15 17-2-22-22-3 20-12-10-21 20 5z" fill="#476c65"/><path d="M48 29l4 13 14 3-12 7 1 13-7-9-7 9 1-13-12-7 14-3z" fill="#e0efd0"/><circle cx="48" cy="48" r="4" fill="#87b8ac"/>'
		3:
			out='<path d="M22 25h52l-5 47a5 5 0 0 1-5 5H32a5 5 0 0 1-5-5z" fill="#46625b"/><path d="M73 33c24-2 19 30-4 30" fill="none" stroke="#46625b" stroke-width="7"/><path d="M36 19q-8-7 2-13m11 13q-8-9 0-13m11 13q-8-9 2-13" fill="none" stroke="#a17048" stroke-width="3"/><path d="M33 62h32" fill="none" stroke="#d8c49a" stroke-width="4"/>'
		4:
			out='<path d="M45 19q-21-17-36 2l29 38-3 22 24-22 1-24L74 9z" fill="#687359"/><path d="M16 26l29 19 18-30M45 45l4 17" fill="none" stroke="#ded0a8" stroke-width="3"/><circle cx="60" cy="24" r="4" fill="#e8ce92"/>'
		_:
			out='<path d="M17 36l15-21h40l12 21v44H17z" fill="#a87743"/><path d="M17 37h33v42m0-42 34-1M32 15l18 22 22-22" fill="none" stroke="#eddaaa" stroke-width="3"/><path d="M30 49h13v13H30z" fill="#d9c591"/><path d="M61 51h14m-14 8h8" fill="none" stroke="#eddaaa" stroke-width="3"/>'
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="192" height="112" viewBox="0 0 192 112"><rect width="192" height="112" fill="#c5b68c"/><rect x="6" y="7" width="180" height="98" rx="4" fill="#e2d4ad" stroke="#8f8664" stroke-width="2"/><path d="M16 16h39m82 0h39M16 95h39m82 0h39" stroke="#a89c77" stroke-width="2"/><g transform="translate(48 11)">'+out+'</g><circle cx="20" cy="56" r="3" fill="#b6a781"/><circle cx="172" cy="56" r="3" fill="#b6a781"/></svg>'
	var raster := Image.new()
	raster.load_svg_from_string(svg)
	return ImageTexture.create_from_image(raster)

func _mat(color: String, roughness: float, metallic: float = 0.0, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = .27
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = glow
	return m

func _shell_profile(profile: PackedVector2Array, half_width: float, bevel: float,key: String) -> void:
	var center := Vector2(-.02,.91)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var layers := [-half_width,-half_width+bevel,half_width-bevel,half_width]
	for j in range(3):
		for i in profile.size():
			var a := profile[i]
			var b := profile[(i+1)%profile.size()]
			var ap := a.move_toward(center,.022) if j==0 else a
			var bp := b.move_toward(center,.022) if j==0 else b
			var aq := a.move_toward(center,.022) if j==2 else a
			var bq := b.move_toward(center,.022) if j==2 else b
			_quad(tool,Vector3(layers[j],ap.y,ap.x),Vector3(layers[j],bp.y,bp.x),Vector3(layers[j+1],bq.y,bq.x),Vector3(layers[j+1],aq.y,aq.x))
	for side in [-1.0,1.0]:
		var inset := PackedVector2Array()
		for point in profile:
			inset.append(point.move_toward(center,.022))
		_profile_cap(tool,inset,side*half_width,side > 0)
	tool.generate_normals()
	tool.index()
	_batch(key,tool.commit(),Transform3D.IDENTITY)

func _side_plate(profile: PackedVector2Array,x: float,depth: float,key: String) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_profile_cap(tool,profile,x+signf(x)*depth*.45,x>0)
	tool.generate_normals()
	tool.index()
	_batch(key,tool.commit(),Transform3D.IDENTITY)

func _profile_cap(tool: SurfaceTool, profile: PackedVector2Array,x: float,right: bool) -> void:
	var tris := Geometry2D.triangulate_polygon(profile)
	for i in range(0,tris.size(),3):
		var a := profile[tris[i]]
		var b := profile[tris[i+1 if right else i+2]]
		var c := profile[tris[i+2 if right else i+1]]
		for v in [a,b,c]:
			tool.add_vertex(Vector3(x,v.y,v.x))

func _quad(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	for v in [a,b,c,a,c,d]:
		tool.add_vertex(v)

func _trim_link(a: Vector3,b: Vector3,radius: float,key: String) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 6
	mesh.height = a.distance_to(b)
	var basis := Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	_batch(key,mesh,Transform3D(basis,(a+b)*.5))

func _block(at: Vector3,size: Vector3,key: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_batch(key,mesh,Transform3D(Basis.IDENTITY,at))

func _screw(at: Vector3) -> void:
	var head := CylinderMesh.new()
	head.top_radius=.012
	head.bottom_radius=.011
	head.height=.005
	head.radial_segments=8
	head.rings=0
	_batch("edge",head,Transform3D(Basis(Vector3.RIGHT,PI*.5),at))
	_block(at+Vector3(0,0,.003),Vector3(.013,.002,.001),"ink")

func _batch(key: String,mesh: Mesh,pose: Transform3D) -> void:
	if not _batches.has(key):
		_batches[key]=[]
	(_batches[key] as Array).append([mesh,pose])

func _flush_meshes() -> void:
	for key in _batches:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(_palette[key])
		for record in _batches[key]:
			st.append_from(record[0],0,record[1])
		_add_mesh(self,st.commit(),Vector3.ZERO,_palette[key])
	_batches.clear()

func _add_mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.position = at
	parent.add_child(m)
	return m

func _dynamic_box(parent: Node3D,at: Vector3,size: Vector3,material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size=size
	return _add_mesh(parent,mesh,at,material)

func _pivot_cap(at: Vector3,radius: float,thick: float,material: Material) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius=radius
	cyl.bottom_radius=radius
	cyl.height=thick
	cyl.radial_segments=16
	cyl.rings=0
	var part := _add_mesh(self,cyl,at,material)
	part.rotation.z=PI*.5

func _title(parent: Node3D,title: String,at: Vector3,size: float,color: Color,lit: bool) -> Label3D:
	var l := Label3D.new()
	l.text=title
	l.font_size=48
	l.pixel_size=size / 48.0
	l.outline_size=1
	l.outline_modulate=Color("#282621")
	l.modulate=color
	l.shaded=not lit
	l.double_sided=false
	l.position=at
	parent.add_child(l)
	return l

func _make_sound() -> void:
	_fx = AudioStreamPlayer3D.new()
	_fx.max_polyphony=4
	_fx.unit_size=1.7
	_fx.max_distance=9
	_fx.volume_db=-12
	_fx.position=Vector3(0,1.12,.22)
	add_child(_fx)
	_pop = _make_voice(0,.12)
	_ding = _make_voice(1,.64)
	_pull = _make_voice(2,.28)

func _make_voice(kind: int,length: float) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	const HZ := 22050
	s.mix_rate=HZ
	s.format=AudioStreamWAV.FORMAT_16_BITS
	var count := int(length*HZ)
	var data := PackedByteArray()
	data.resize(count*2)
	var rng := RandomNumberGenerator.new()
	rng.seed=1271+kind*13
	var previous := 0.0
	for i in count:
		var t := float(i) / HZ
		var n := rng.randf_range(-1,1)
		previous=lerpf(previous,n,.12)
		var wave := 0.0
		match kind:
			0: wave=.25*n*exp(-99.0*t)+sin(TAU*194.0*t)*.42*exp(-41.0*t)
			1: wave=(sin(TAU*660.0*t)+.49*sin(TAU*884.0*t)+.15*sin(TAU*1324.0*t))*.20*exp(-5.0*t)
			_: wave=.34*previous*exp(-13.0*t)+.24*sin(TAU*(112.0*t-43.0*t*t))*exp(-23.0*t)
		data.encode_s16(i*2,int(clampf(wave*minf(1.0,t*750.0),-1,1)*26000.0))
	s.data=data
	return s

func _play_sound(stream: AudioStreamWAV, pitch: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_fx.stream=stream
	_fx.pitch_scale=pitch
	_fx.play()
