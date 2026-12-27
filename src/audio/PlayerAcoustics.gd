extends Node3D
## One-player foley: licensed recordings, separate breath/hurt lanes, and
## non-repeating takes. Surface transmission also drives enemy hearing.
signal cue_started(bank: String, take: int, level: float, phase: float)
const ROOT := "res://assets/audio/player/"
const RECOVERY_BEATS := [0.070, 0.386, 0.703]
const GREETING_TAKES := 3
const SURFACES := ["asphalt","carpet","concrete","tile","grass","dirt","wood","metal","water"]
const ALIASES := {"marble":"tile","ceramic":"tile","linoleum":"tile","soil":"dirt","mud":"dirt","turf":"grass","plank":"wood"}
var owner_body: CharacterBody3D
var _breath: AudioStreamPlayer
var _hurt: AudioStreamPlayer
var _greeting: AudioStreamPlayer
var _greeting_gap := 0.0
var _last_run_gain := -22.0
var _steps: Array[AudioStreamPlayer3D] = []
var _swishes: Array[AudioStreamPlayer3D] = []
var _step_at := 0
var _swing_at := 0
var _run_load := 0.0
var _run_next := 0.46
var _pose_beat := -1
var _breathing_mode := ""
var _voice_gap := 0.0
var _previous: Dictionary = {}
var _stream_cache: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func bind(body: CharacterBody3D) -> void:
	owner_body = body


func _ready() -> void:
	_rng.randomize()
	_breath = _add_voice("AirAndEffort")
	_hurt = _add_voice("PainVoice")
	_greeting = _add_voice("WaveVoice")
	for i in 2:
		_steps.append(_add_spatial("Shoe%d" % i, 31.0, 2.8))
		_swishes.append(_add_spatial("Swing%d" % i, 31.0, 3.1))
	# Prime near-player streams after the scene is queued, before title
	# input. The one-shot cache is kept across floor swaps.
	call_deferred("_prime")


func _sfx_bus() -> StringName:
	# Existing game SE uses Master today; honor a named global SFX bus if
	# installed by later presentation settings, without touching the mixer.
	return &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"


func _prime() -> void:
	for kind: String in SURFACES:
		for i in 4:
			_resource("step_%s_%d" % [kind,i])
	for bank: String in ["breath_run","breath_recovery","hurt","hurt_heavy","swing_light","swing_heavy"]:
		var takes := 2 if bank == "hurt_heavy" else (5 if bank in ["hurt","breath_recovery"] else 4)
		for i in takes:
			_resource("%s_%d" % [bank,i])
	for i in GREETING_TAKES:
		_resource("greeting_%d" % i)


func _add_voice(voice_name: String) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.name = voice_name
	voice.bus = _sfx_bus()
	add_child(voice)
	return voice


func _add_spatial(voice_name: String, reach: float, natural: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.name = voice_name
	voice.bus = _sfx_bus()
	voice.max_distance = reach
	voice.unit_size = natural
	voice.top_level = true
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(voice)
	return voice


func _exit_tree() -> void:
	var lanes: Array = [_breath, _hurt, _greeting]
	lanes.append_array(_steps)
	lanes.append_array(_swishes)
	for lane in lanes:
		if is_instance_valid(lane):
			lane.stop()
			lane.stream = null
	_stream_cache.clear()


func reset() -> void:
	_breath.stop()
	_hurt.stop()
	_greeting.stop()
	_greeting_gap = 0.0
	_last_run_gain = -22.0
	for voice in _steps:
		voice.stop()
	for voice in _swishes:
		voice.stop()
	_voice_gap = 0.0
	_run_load = 0.0
	_run_next = 0.46
	_pose_beat = -1
	_breathing_mode = ""


static func canonical(surface: String) -> String:
	var result: String = ALIASES.get(surface, surface)
	return result if result in SURFACES else "concrete"


func surface_at(at: Vector3, layout_hint: String) -> String:
	var dry := canonical(layout_hint)
	if dry == "water" or not is_instance_valid(owner_body) or not owner_body.is_inside_tree():
		return dry
	var trace := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.19, at - Vector3.UP * 0.38, 1, [owner_body.get_rid()])
	var touched := owner_body.get_world_3d().direct_space_state.intersect_ray(trace)
	var collider := touched.get("collider") as Node
	if collider != null and (touched.get("normal", Vector3.ZERO) as Vector3).y > 0.6:
		if collider.has_meta("audio_surface"):
			return canonical(str(collider.get_meta("audio_surface")))
		var name_hint := String(collider.name)
		if name_hint.begins_with("Tread_") or name_hint.begins_with("FlightLanding"):
			return "concrete"
		# Procedural floor tiles are batched in one collision body. Resolve
		# its finish at the actual world contact, not last frame's layout hint.
		var reader := collider
		while reader != null:
			if reader.has_method("get_surface_at"):
				var contact: Vector3 = touched.get("position", at)
				return canonical(str(reader.call("get_surface_at", contact)))
			reader = reader.get_parent()
	return dry


func distance_trim(at: Vector3) -> float:
	# Only own local foley gets a monitor-level correction for the farther
	# third person and tactical camera. World sound perspective is untouched.
	if not is_instance_valid(owner_body) or not owner_body.is_inside_tree():
		return 0.0
	var camera := owner_body.get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var range_m := camera.global_position.distance_to(at)
	return clampf(linear_to_db(maxf(1.0, range_m / 3.2)) * 0.79, 0.0, 11.0)


func step(layout_hint: String, at: Vector3, level: float) -> void:
	step_on_surface(surface_at(at, layout_hint), at, level)


static func transmission(surface: String) -> float:
	match surface:
		"carpet": return .69
		"grass", "dirt": return .86
		"metal", "water": return 1.19
	return 1.0


func step_on_surface(surface: String, at: Vector3, level: float) -> void:
	var channel := _steps[_step_at]
	_step_at = (_step_at + 1) % _steps.size()
	channel.global_position = at + Vector3.UP * 0.055
	var volume := level + distance_trim(at) + linear_to_db(transmission(surface))
	if not _play(channel, "step_" + surface, 4, volume, 0.055):
		var shared := get_node_or_null("/root/AudioManager")
		if shared != null:
			shared.call("play_footstep", surface, at, level)


func swing(at: Vector3, family: String, level: float = -9.5) -> void:
	var channel := _swishes[_swing_at]
	_swing_at = (_swing_at + 1) % _swishes.size()
	channel.global_position = at + Vector3.UP * 0.87
	if not _play(channel, "swing_light" if family == "light" else "swing_heavy", 4, level + distance_trim(at), 0.042):
		var shared := get_node_or_null("/root/AudioManager")
		if shared != null:
			shared.call("play_sfx_3d", "melee_swing", at, level, 1.0)


func hurt(applied: float) -> void:
	if applied <= 0.0:
		return
	_breath.stop()
	_greeting.stop()
	_voice_gap = 0.28
	var heavy := applied >= 27.0
	if _hurt.playing and not heavy:
		return
	_play(_hurt, "hurt_heavy" if heavy else "hurt", 2 if heavy else 5, -7.0 if heavy else -9.7, 0.021)


func greet() -> bool:
	# Called only when the manual Space gesture was accepted, never the passive wave.
	if _greeting_gap > 0.0 or _hurt.playing or _voice_gap > 0.0:
		return false
	_breath.stop()
	var started := _play(_greeting, "greeting", GREETING_TAKES, -12.5, 0.01)
	if started:
		_greeting_gap = 1.75
	return started


func update_breath(delta: float, sprinting: bool, recovery_phase: float) -> void:
	_greeting_gap = maxf(0.0, _greeting_gap - delta)
	_voice_gap = maxf(0.0, _voice_gap - delta)
	if recovery_phase >= 0.0:
		if _breathing_mode != "recovery":
			_breath.stop()
			_pose_beat = -1
			_breathing_mode = "recovery"
		var latest := _pose_beat
		for i in RECOVERY_BEATS.size():
			if recovery_phase >= float(RECOVERY_BEATS[i]):
				latest = maxi(latest, i)
		if latest > _pose_beat:
			_pose_beat = latest
			if _voice_gap <= 0.0 and not _hurt.playing and not _greeting.playing:
				_play(_breath, "breath_recovery", 5, _last_run_gain, 0.022, recovery_phase)
		return

	if _breathing_mode == "recovery":
		_breath.stop()
		_breathing_mode = ""
	if not sprinting:
		_run_load = maxf(0.0, _run_load - delta * 2.6)
		_run_next = 0.46
		if _breathing_mode == "run":
			# Let the small puff finish naturally unless the pose switches to recovery.
			_breathing_mode = ""
		return

	_run_load = minf(1.0,_run_load + delta)
	_run_next -= delta
	if _run_load > 0.28 and _run_next <= 0.0 and _voice_gap <= 0.0 and not _hurt.playing and not _greeting.playing:
		_run_next = _rng.randf_range(0.71, 1.06)
		_breathing_mode = "run"
		_last_run_gain = -23.0 + _run_load * 1.6
		_play(_breath, "breath_run", 4, _last_run_gain, 0.030)


func mute_breath() -> void:
	if _breath.playing:
		_breath.stop()
	_breathing_mode = ""
	_run_load = 0.0
	_run_next = 0.46
	_pose_beat = -1


func _play(lane: Node, bank: String, variants: int, level: float, pitch_variance: float, phase: float = -1.0) -> bool:
	var prior := int(_previous.get(bank, -1))
	var next := _rng.randi_range(0, variants - 1)
	if prior >= 0 and variants > 1:
		next = _rng.randi_range(0, variants - 2)
		if next >= prior:
			next += 1
	var clip := _resource("%s_%d" % [bank, next])
	if clip == null:
		return false
	lane.stream = clip
	lane.bus = _sfx_bus()
	lane.pitch_scale = _rng.randf_range(1.0 - pitch_variance, 1.0 + pitch_variance)
	# Both breath banks are matched at import. Jitter the other foley only.
	lane.volume_db = level if bank.begins_with("breath_") else level + _rng.randf_range(-0.7, 0.7)
	lane.play()
	_previous[bank] = next
	cue_started.emit(bank, next, level, phase)
	return true


func _resource(id: String) -> AudioStream:
	if not _stream_cache.has(id):
		var file := ROOT + id + ".ogg"
		if not ResourceLoader.exists(file):
			return null
		_stream_cache[id] = load(file) as AudioStream
	return _stream_cache[id]
