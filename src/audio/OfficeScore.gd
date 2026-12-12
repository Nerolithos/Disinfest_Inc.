extends Node
## One soundtrack outlives scene/floor changes; only its ducking volume varies.

const TRACK_PATH := "res://assets/audio/music/bgm1.mp3"
const FALLBACK_TRACK_PATH := "res://assets/audio/music/night_service.ogg"
const MUSIC_BUS := &"Music"
const MUSIC_VOLUME_DB := -13.5
const WEB_MUSIC_VOLUME_DB := -8.0
var _player: AudioStreamPlayer
var _duck := 1.0
var _target_duck := 1.0

static func default_music_db() -> float:
	return WEB_MUSIC_VOLUME_DB if OS.has_feature("web") else MUSIC_VOLUME_DB

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index(MUSIC_BUS) < 0:
		AudioServer.add_bus()
		var b := AudioServer.bus_count - 1
		AudioServer.set_bus_name(b, MUSIC_BUS)
		AudioServer.set_bus_send(b, &"Master")
		AudioServer.set_bus_volume_db(b, default_music_db())
	_player = AudioStreamPlayer.new()
	_player.name = "UnifiedBGM"
	_player.bus = MUSIC_BUS
	if OS.has_feature("web"):
		# Keep the dedicated Music bus and its gain, mute and ducking effective.
		_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	# The developer's local override is not part of the source checkout.
	var score_path := TRACK_PATH if ResourceLoader.exists(TRACK_PATH) else FALLBACK_TRACK_PATH
	var source := load(score_path) as AudioStream
	if source != null:
		var stream := source.duplicate() as AudioStream
		if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
			stream.loop = true
		_player.stream = stream
	add_child(_player)
	set_process_input(OS.has_feature("web"))

func start() -> void:
	if _player.stream != null and not _player.playing:
		_player.play()

func _input(event: InputEvent) -> void:
	# Wait for a gesture even if the title desk pauses the rest of the tree.
	var accepted: bool = (
		(event is InputEventKey and event.pressed and not event.echo)
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
		or (event is InputEventScreenTouch and event.pressed)
	)
	if accepted:
		start()
		set_process_input(false)

func set_ducked(value: bool) -> void:
	_target_duck = 0.43 if value else 1.0

func _process(dt: float) -> void:
	_duck = move_toward(_duck, _target_duck, dt * 2.7)
	_player.volume_db = linear_to_db(_duck)
