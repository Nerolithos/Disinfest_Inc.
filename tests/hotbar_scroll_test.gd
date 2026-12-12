extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func ck(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func ticks(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func wheel(which: MouseButton, pressed: bool = true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = which
	event.pressed = pressed
	event.position = root.get_visible_rect().size * Vector2(0.38, 0.47)
	event.global_position = event.position
	root.push_unhandled_input(event, true)

func pan(x: float, y: float) -> void:
	var event := InputEventPanGesture.new()
	event.delta = Vector2(x, y)
	event.position = root.get_visible_rect().size * Vector2(0.38, 0.47)
	root.push_unhandled_input(event, true)

func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var main := current_scene
	main.call("_on_start_new_game", 4029, 0)
	var player := main.get_node("Player")
	var state := root.get_node("GameState")
	await ticks(19)
	ck(not paused and int(state.get("equipped_slot")) == 0, "actual start enters the game with crowbar")
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	ck(int(state.get("equipped_slot")) == 1, "scroll down switches actual game hotbar")
	for _step in 8:
		wheel(MOUSE_BUTTON_WHEEL_DOWN)
	ck(int(state.get("equipped_slot")) == 1, "rapid same-direction scroll pulses are suppressed")
	wheel(MOUSE_BUTTON_WHEEL_DOWN, false)
	ck(int(state.get("equipped_slot")) == 1, "wheel release does not switch")
	state.set("hp", 55.0)
	var stock: int = state.call("get_item_count", "bandage")
	player.set("_hotbar_last_switch_ms", Time.get_ticks_msec() - 220)
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	ck(int(state.get("equipped_slot")) == 2 and int(state.call("get_item_count", "bandage")) == stock
		and is_equal_approx(float(state.get("hp")), 55.0), "scroll to supplies without consuming")
	wheel(MOUSE_BUTTON_LEFT)
	wheel(MOUSE_BUTTON_LEFT, false)
	ck(int(state.call("get_item_count", "bandage")) == stock - 1 and float(state.get("hp")) > 55.0,
		"left click intentionally uses a selected consumable")
	player.set("_hotbar_last_switch_ms", Time.get_ticks_msec() - 100)
	wheel(MOUSE_BUTTON_WHEEL_UP)
	ck(int(state.get("equipped_slot")) == 1, "scroll up switches backwards")
	pan(0.0, 1.2)
	ck(int(state.get("equipped_slot")) == 1, "a paired pan event does not double-scroll")
	player.set("_hotbar_last_scroll_ms", -1000)
	player.set("_hotbar_last_switch_ms", Time.get_ticks_msec() - 220)
	var mac := OS.get_name() == "macOS"
	pan(40.0, 1.0)
	pan(0.0, 10.0 if mac else 0.65)
	ck(int(state.get("equipped_slot")) == 1, "ignore horizontal pan; accumulate vertical pan")
	player.set("_hotbar_last_switch_ms", Time.get_ticks_msec() - 220)
	pan(0.0, 7.0 if mac else 1.30)
	ck(int(state.get("equipped_slot")) == 2, "two-finger vertical pan steps when the threshold is crossed")
	for _momentum in 8:
		pan(0.0, 22.0)
	player.set("_hotbar_last_switch_ms", Time.get_ticks_msec() - 220)
	pan(0.0, 1.0)
	ck(int(state.get("equipped_slot")) == 2, "gated pan does not queue a switch into the tail")
	player.set("_hotbar_last_scroll_ms", -1000)
	player.call("select_hotbar_slot", 0, false)
	player.set("_hotbar_last_switch_ms", Time.get_ticks_msec() - 220)
	wheel(MOUSE_BUTTON_WHEEL_UP)
	ck(int(state.get("equipped_slot")) == 4, "scroll wraps from first eligible slot to last")
	main.set("_inv_open", true)
	wheel(MOUSE_BUTTON_WHEEL_UP)
	ck(int(state.get("equipped_slot")) == 4, "inventory modal prevents equipped slot changes")
	main.set("_inv_open", false)
	print("HOTBAR SCROLL %d/%d" % [checks - failures, checks])
	for voice in root.get_node("AudioManager").get_children():
		if voice.has_method("stop"):
			voice.stop()
	main.queue_free()
	await process_frame
	await create_timer(0.18, true).timeout
	quit(0 if failures == 0 else 1)
