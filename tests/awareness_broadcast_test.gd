extends SceneTree
## Forces every original PA wording through the production _process branch.
## No base scene, input simulation, or access to the player's save slot.
const INVESTIGATOR := "K. Lin %s"
const BADGE := "INV-%02d"
const CASES := [
	[25.0, 28.0, [
		"大楼广播：请各位员工保持办公区域安静。",
		"大楼广播：检测到未登记的走廊活动，安保系统已记录。",
	]],
	[50.0, 20.0, [
		"大楼广播：员工 K. Lin %s (INV-%02d)，请立即返回您的工位。",
		"大楼广播：提醒 K. Lin %s — 您偏离了核准的通勤路径。",
	]],
	[80.0, 15.0, [
		"大楼广播：审计程序已启动。K. Lin %s，您无须再使用楼梯。",
		"大楼广播：本层门禁已重新索引。K. Lin %s，请留在摄像头视野内。",
	]],
]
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
	# Suppress only the audio cue for this headless signal/text test.
	var audio := root.get_node("AudioManager")
	audio._sfx_cache["res://assets/audio/sfx/intercom_chime.wav"] = null
	var awareness = load("res://src/awareness/BuildingAwareness.gd").new()
	var player := Node3D.new()
	root.add_child(player)
	root.add_child(awareness)
	var cameras: Array[Node3D] = []
	var lights: Array[Light3D] = []
	awareness.register_floor_hooks(cameras, lights, player)
	awareness.set_process(false)
	state.investigator_name = INVESTIGATOR
	state.badge_id = BADGE
	state.dialogue_requested.connect(_record)

	var selection_seeds: Dictionary = {}
	for seed_value in range(1, 100):
		seed(seed_value)
		selection_seeds[randi() % 2] = seed_value
		if selection_seeds.size() == 2:
			break
	_verify(selection_seeds.size() == 2, "both random variants have a deterministic seed")
	for sample: Array in CASES:
		var expected: Array = sample[2]
		state.building_awareness = sample[0]
		for index in expected.size():
			received.clear()
			awareness._broadcast_cooldown = 0.0
			seed(selection_seeds[index])
			awareness._process(0.0)
			_verify(received.size() == 1 and received[0] == expected[index],
				"tier %d, variant %d emits exact text" % [state.get_awareness_tier(), index])
			_verify(is_equal_approx(awareness._broadcast_cooldown, sample[1]),
				"tier %d retains its cooldown" % state.get_awareness_tier())
			awareness._process(0.1)
			_verify(received.size() == 1, "cooldown prevents a repeat")

	state.building_awareness = 0.0
	awareness._broadcast_cooldown = 0.0
	received.clear()
	awareness._process(0.0)
	_verify(received.is_empty(), "quiet tier remains silent")
	awareness.free()
	player.free()
	print("PA BROADCAST: %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)

func _record(speaker: String, text: String, duration: float) -> void:
	if speaker == "大楼广播系统" and is_equal_approx(duration, 5.2):
		received.append(text)
