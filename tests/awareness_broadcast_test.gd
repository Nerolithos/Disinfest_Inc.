extends SceneTree
## Integration assertions through the same dialogue signal monitors used by the HUD.
## No MainGame or save-slot access.
var pa: Script
const INVESTIGATOR := "K. Lin %s"
const BADGE := "INV-%02d"

var received: Array[String] = []
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _verify(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func _run() -> void:
	var state := root.get_node("GameState")
	var audio := root.get_node("AudioManager")
	# Stop the soundtrack before a tightly timed headless exit.
	var music := audio.get_node("OfficeScore/UnifiedBGM") as AudioStreamPlayer
	music.stop()
	music.stream = null
	audio._sfx_cache["res://assets/audio/sfx/intercom_chime.wav"] = null
	pa = load("res://src/awareness/BuildingAwareness.gd")
	var awareness = pa.new()
	var player := Node3D.new()
	root.add_child(player)
	root.add_child(awareness)
	awareness.set_process(false)
	var cameras: Array[Node3D] = []
	var lights: Array[Light3D] = []
	state.investigator_name = INVESTIGATOR
	state.badge_id = BADGE
	state.dialogue_requested.connect(_record)

	awareness.register_floor_hooks(cameras, lights, player, "OFFICE")
	awareness._tick_pa(33.9, 0)
	_verify(received.is_empty(), "quiet floor opens with 34 seconds of silence")
	state.emit_signal("dialogue_requested", "主线终端", "立即去安全房间。", 7.0)
	awareness._tick_pa(11.9, 0)
	_verify(received.is_empty(), "story dialogue and the following gap have priority")
	awareness._tick_pa(0.2, 0)
	_verify(received.size() == 1 and received[0] in pa.FLOOR_LINES.OFFICE, "quiet cue is office-specific after story")
	awareness._tick_pa(110.0, 0)
	_verify(received.size() == 1, "quiet state does not repeatedly interrupt")

	# Fresh visit of the same theme can select another line, not the already-heard one.
	awareness.register_floor_hooks(cameras, lights, player, "OFFICE")
	awareness._tick_pa(34.0, 0)
	_verify(received.size() == 2 and received[1] in pa.FLOOR_LINES.OFFICE and received[0] != received[1],
		"no cross-floor repeated line")
	for theme in ["COMMERCIAL", "SAFE_FLOOR", "POOL", "SUBMERGED", "RESEARCH", "INTERROGATION"]:
		received.clear()
		awareness.register_floor_hooks(cameras, lights, player, theme)
		awareness._tick_pa(35.0, 0)
		_verify(received.size() == 1 and received[0] in pa.FLOOR_LINES[theme], "theme has its own voice: " + theme)

	received.clear()
	state.building_awareness = 55.0
	awareness.register_floor_hooks(cameras, lights, player, "COMMERCIAL")
	awareness._process(12.1)
	_verify(received.size() == 1 and not (received[0] in pa.FLOOR_LINES.COMMERCIAL), "elevated awareness prioritizes tension")
	awareness._process(8.0)
	_verify(received.size() == 1, "cooldown keeps immediate surroundings quiet")
	for i in range(4):
		awareness._process(31.0)
	_verify(received.size() == 4, "bounded broadcast budget per visit")
	var unique := {}
	for line in received:
		unique[line] = true
	_verify(unique.size() == received.size(), "no repeated lines within a visit")
	_verify(received.any(func(line: String) -> bool: return INVESTIGATOR in line and BADGE in line),
		"percent literals in the player's identity survive interpolation")
	awareness.register_floor_hooks(cameras, lights, player, "OFFICE")
	received.clear()
	awareness._tick_pa(45.0, 2)
	_verify(received.is_empty(), "exhausted tier stays quiet rather than recycling")

	awareness.register_floor_hooks(cameras, lights, player, "BOSS_FLOOR")
	awareness._tick_pa(80.0, 3)
	_verify(received.is_empty(), "ambient PA never competes with boss alerts")
	awareness.register_floor_hooks(cameras, lights, null)
	awareness._process(80.0)
	_verify(received.is_empty(), "unregistered lobby stays quiet")
	awareness.register_floor_hooks(cameras, lights, player, "UNKNOWN")
	state.hp = 0
	awareness._tick_pa(80.0, 3)
	_verify(received.is_empty(), "no broadcast after player defeat")
	state.hp = state.max_hp
	state.global_seed += 1
	awareness.register_floor_hooks(cameras, lights, player, "OFFICE")
	awareness._tick_pa(34.0, 0)
	_verify(received.size() == 1 and awareness._heard_this_run.size() == 1, "new run clears the session dedupe")

	awareness.free()
	player.free()
	state.dialogue_requested.disconnect(_record)
	pa = null
	await process_frame
	print("PA BROADCAST: %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)

func _record(speaker: String, line: String, _duration: float) -> void:
	if speaker == pa.SPEAKER:
		received.append(line)
