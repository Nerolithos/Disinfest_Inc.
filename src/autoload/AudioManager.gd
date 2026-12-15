extends Node
## Spatial and ambient soundscape manager with distinct surface footsteps,
## biome HVAC/water/server drones, and restrained corporate PA chimes.

const OfficeScore = preload("res://src/audio/OfficeScore.gd")
signal door_cue_started(material: String, opening: bool, take: int)
const DOOR_ROOT := "res://assets/audio/doors/"
var _door_last: Dictionary = {}
var _score: OfficeScore
var _sfx_cache: Dictionary = {}
var _ambient_player: AudioStreamPlayer
var _ui_player: AudioStreamPlayer
var _current_ambient_key: String = ""
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_score = OfficeScore.new()
	_score.name = "OfficeScore"
	add_child(_score)
	_score.start()
	if OS.has_feature("nightdesk"):
		if AudioServer.get_bus_index(&"SFX") < 0:
			AudioServer.add_bus()
			var b := AudioServer.bus_count - 1
			AudioServer.set_bus_name(b, &"SFX")
			AudioServer.set_bus_send(b, &"Master")
		get_tree().node_added.connect(_route_release_effects)
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = "Master"
	_ambient_player.volume_db = -14.0
	add_child(_ambient_player)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = "Master"
	_ui_player.volume_db = -6.0
	add_child(_ui_player)


func set_music_ducked(value: bool) -> void:
	_score.set_ducked(value)


func _load_wav(res_path: String) -> AudioStream:
	if _sfx_cache.has(res_path):
		return _sfx_cache[res_path]
	if not ResourceLoader.exists(res_path):
		return null
	var stream = load(res_path)
	if stream is AudioStream:
		_sfx_cache[res_path] = stream
		return stream
	return null


func set_ambient(ambient_key: String) -> void:
	if ambient_key == _current_ambient_key:
		return
	_current_ambient_key = ambient_key
	var path := "res://assets/audio/ambient/amb_%s.wav" % ambient_key
	var stream := _load_wav(path)
	if stream == null:
		return
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_ambient_player.stream = stream
	_ambient_player.play()


func play_footstep(surface: String, world_pos: Vector3, volume_db: float = -10.0) -> void:
	var valid := ["marble", "carpet", "concrete", "asphalt", "metal", "water"]
	var s := surface if valid.has(surface) else "concrete"
	var idx := _rng.randi_range(0, 2)
	var path := "res://assets/audio/footsteps/step_%s_%d.wav" % [s, idx]
	play_3d(path, world_pos, volume_db, _rng.randf_range(0.92, 1.09))


func play_sfx(sfx_name: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	var path := "res://assets/audio/sfx/%s.wav" % sfx_name
	var stream := _load_wav(path)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func play_3d(res_path: String, world_pos: Vector3, volume_db: float = -4.0, pitch: float = 1.0, max_dist: float = 28.0) -> void:
	var stream := _load_wav(res_path)
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = max_dist
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(p)
	p.global_position = world_pos
	p.play()
	p.finished.connect(p.queue_free)


func play_sfx_3d(sfx_name: String, world_pos: Vector3, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	play_3d("res://assets/audio/sfx/%s.wav" % sfx_name, world_pos, volume_db, pitch)



func play_door(world_pos: Vector3, opening: bool = true, material: String = "wood", volume_db: float = -6.0) -> void:
	var finish := "metal" if material == "metal" else "wood"
	var bank := "%s_%s" % [finish, "open" if opening else "close"]
	var take := _rng.randi_range(0, 2)
	var last := int(_door_last.get(bank, -1))
	if take == last:
		take = (take + _rng.randi_range(1, 2)) % 3
	var path := "%s%s_%d.ogg" % [DOOR_ROOT, bank, take]
	if _load_wav(path) == null:
		return
	_door_last[bank] = take
	play_3d(path, world_pos + Vector3.UP * .94, volume_db, _rng.randf_range(.97, 1.03), 33.0)
	door_cue_started.emit(finish, opening, take)


func _route_release_effects(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D or node is AudioStreamPlayer2D:
		if node.bus == &"Master" and not _score.is_ancestor_of(node):
			node.bus = &"SFX"
