extends Node
## One soundtrack outlives scene/floor changes; only its ducking volume varies.

const TRACK_PATH := "res://assets/audio/music/bgm1.mp3"
const FALLBACK_TRACK_PATH := "res://assets/audio/music/night_service.ogg"
const MUSIC_BUS := &"Music"
const MUSIC_VOLUME_DB := -13.5
var _player: AudioStreamPlayer
var _duck := 1.0
var _target_duck := 1.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(MUSIC_BUS) < 0:
		AudioServer.add_bus()
		var b := AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, MUSIC_BUS)
		AudioServer.set_bus_send(b, &"Master")
		AudioServer.set_bus_volume_db(b, MUSIC_VOLUME_DB)
	_player = AudioStreamPlayer.new()
	_player.name = "UnifiedBGM"
	_player.bus = MUSIC_BUS
	# The developer's local override is not part of the source checkout.
	var score_path := TRACK_PATH if ResourceLoader.exists(TRACK_PATH) else FALLBACK_TRACK_PATH
	var source := load(score_path) as AudioStream
	if source != null:
		var stream := source.duplicate() as AudioStream
		if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
			stream.loop = true
		_player.stream = stream
	add_child(_player)

func start() -> void:
	if _player.stream != null and not _player.playing:
		_player.play()

func set_ducked(value: bool) -> void:
	_target_duck = 0.43 if value else 1.0

func _process(dt: float) -> void:
	_duck = move_toward(_duck, _target_duck, dt * 2.7)
	_player.volume_db = linear_to_db(_duck)
