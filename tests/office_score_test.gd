extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func ck(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func tick(n: int) -> void:
	for _i in n:
		await process_frame

func wait_audio(seconds: float) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await process_frame
		# Dummy mixer runs on wall time even with the QA runner's --fixed-fps.
		if DisplayServer.get_name() == "headless":
			OS.delay_msec(4)

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var app := current_scene
	var audio := root.get_node("AudioManager")
	var score := audio.get_node("OfficeScore")
	await tick(20)
	var music: AudioStreamPlayer = score.get("_player")
	var stream := music.stream
	var playback := music.get_stream_playback()
	ck(paused and music.playing, "title music plays while world is paused")
	var has_override := ResourceLoader.exists("res://assets/audio/music/bgm1.mp3")
	var expected_path := "res://assets/audio/music/bgm1.mp3" if has_override else "res://assets/audio/music/night_service.ogg"
	var authored := load(expected_path) as AudioStream
	ck(stream != null and authored != null and bool(stream.get("loop"))
		and absf(stream.get_length() - authored.get_length()) < 0.10
		and (stream is AudioStreamMP3 if has_override else stream is AudioStreamOggVorbis),
		"the local override or repository fallback is loaded and looping")
	ck(score.get_child_count() == 1,
		"only one player decodes music")
	ck(music.bus == &"Music" and AudioServer.get_bus_index(&"Music") >= 0
		and AudioServer.get_bus_index(&"SFX") >= 0
		and audio.get("_ambient_player").bus == &"SFX", "music and ambience use separate volume buses")
	var pos := music.get_playback_position()
	app.call("_on_start_new_game", 771199, 5)
	await tick(24)
	ck(music.playing and music.get_stream_playback() == playback and music.stream == stream
		and music.get_playback_position() >= pos, "supply floor retains the exact active playback")
	pos = music.get_playback_position()
	app.call("_load_floor", 3, "OFFICE")
	await tick(24)
	ck(music.playing and music.get_stream_playback() == playback and music.get_playback_position() >= pos,
		"hostile floor keeps the same playback without seeking to the start")
	app.call("_toggle_pause")
	await tick(30)
	ck(paused and music.playing and float(score.get("_duck")) < 0.49, "pause ducks but does not stop music")
	app.call("_toggle_pause")
	await tick(30)
	ck(not paused and music.get_stream_playback() == playback and float(score.get("_duck")) > 0.94,
		"resume restores music without a new stream")
	app.call("_load_floor", 10, "BOSS_FLOOR")
	await tick(16)
	ck(music.playing and music.get_stream_playback() == playback, "boss keeps the unified music")
	app.call("_return_to_title")
	await tick(20)
	ck(paused and music.playing and music.get_stream_playback() == playback,
		"return to title keeps the unified music")
	music.seek(stream.get_length() - 1.2)
	await wait_audio(0.25)
	ck(music.get_playback_position() > stream.get_length() - 2.0, "test reaches the actual end of the stream")
	var after_seek := music.get_stream_playback()
	await wait_audio(1.7)
	ck(music.playing and music.get_stream_playback() == after_seek and music.get_playback_position() < 5.0,
		"the music track wraps at the end within the same playback")
	print("OFFICE SCORE %d/%d" % [checks - failures, checks])
	music.stop()
	music.stream = null
	for voice in audio.get_children():
		if voice.has_method("stop"):
			voice.stop()
	app.queue_free()
	await process_frame
	await create_timer(0.15, true).timeout
	quit(0 if failures == 0 else 1)
