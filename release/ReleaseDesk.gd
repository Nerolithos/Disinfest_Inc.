extends Control
## Release front end. It only requests a start/load through the main game's own signals.
const GOLD := Color("#f3c69b")
const PARCHMENT := Color("#eee9d9")
const QUIET := Color("#abb9bd")
const CORAL := Color("#e28260")
const CONFIG := "user://sound.cfg"
const Score := preload("res://src/audio/OfficeScore.gd")
const TY := preload("res://src/ui/ShiftTypography.gd")
const TRIAL := [
	["F01","第一层", -1, 1], ["F02","第二层", -1, 2],
	["F03","寄往昨天", 77602, 3], ["F03","第十三间通风口", 77605, 3], ["F03","迟到的影子",77613,3],
	["F05","补给仓", -1, 5], ["F06","装备室", 62307, 6], ["F09","淹水层",77620,9], ["F10","审计官", -1, 10]
]

var panel: Control
var row_box: VBoxContainer
var paper: TextureRect
var branding: TextureRect
var seed_box: LineEdit
var menu := "home"
var elapsed := 0.0
var _seed := ""
var _face: Font
var _mono: Font
var _record_choice := 0
var _levels := [100.0, 100.0, 100.0]
var _buses := [&"Master", &"Music", &"SFX"]
var _sound_hint: Label
var _closing := false
var _stamp: Label

func _ready() -> void:
	name = "ReleaseDesk"
	get_tree().auto_accept_quit = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_face = TY.ui_font()
	_mono = _face
	_read_sound()
	paper = TextureRect.new()
	paper.texture = preload("res://release/NightDesk.png")
	paper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paper.stretch_mode = TextureRect.STRETCH_SCALE
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://release/NightDesk.gdshader")
	paper.material = sm
	add_child(paper)
	panel = Control.new()
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.offset_left = 106
	panel.offset_right = 571
	panel.offset_top = -373
	panel.offset_bottom = 373
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	branding = TextureRect.new()
	branding.texture = preload("res://release/Wordmark.svg")
	branding.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	branding.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	branding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	branding.position = Vector2(0, 75)
	branding.size = Vector2(426, 133)
	panel.add_child(branding)
	row_box = VBoxContainer.new()
	row_box.name = "ReleaseActions"
	row_box.add_theme_constant_override("separation", 4)
	row_box.position = Vector2(0, 250)
	row_box.size = Vector2(410, 0)
	panel.add_child(row_box)
	_stamp = _label(self, str(ProjectSettings.get_setting("application/config/version")) + ("   /   WEB" if OS.has_feature("web") else ""), 14, QUIET, _mono)
	_sound_hint = _label(self, "点击或按键开启声音", 15, QUIET)
	_sound_hint.name = "AudioPrompt"
	_sound_hint.visible = OS.has_feature("web")
	set_process_input(_sound_hint.visible)
	resized.connect(_fit_page)
	_fit_page()
	home()


func _fit_page() -> void:
	# The original desk is composed for 1440 × 900. Scale only its contents:
	# in the shorter Web viewport the nine destinations and Back still fit.
	var scale_factor := minf(1.0, minf(size.y/852.0, size.x/1250.0))
	panel.scale = Vector2.ONE*scale_factor
	panel.offset_left = roundf(106.0*scale_factor)
	panel.offset_right = panel.offset_left+465
	panel.offset_top = -roundf(373.0*scale_factor)
	panel.offset_bottom = panel.offset_top+746
	_stamp.position = Vector2(panel.offset_left, size.y-43)
	_sound_hint.position = Vector2(_stamp.position.x+139, _stamp.position.y)


func _input(event: InputEvent) -> void:
	if ((event is InputEventKey and event.pressed and not event.echo)
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
			or (event is InputEventScreenTouch and event.pressed)):
		# Do not consume the gesture: it must also reach audio and the button.
		_sound_hint.hide()
		set_process_input(false)


func _label(parent: Node, txt: String, pts: int, col: Color, face: Font = null) -> Label:
	var line := Label.new()
	line.text = txt
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_override("font", _face if face == null else face)
	line.add_theme_font_size_override("font_size", pts)
	line.add_theme_color_override("font_color", col)
	parent.add_child(line)
	return line

func _process(dt: float) -> void:
	if not visible:
		return
	elapsed += minf(.08, dt)
	paper.material.set_shader_parameter("drift", elapsed)

func _sheet(id: String, heading: String = "", subtitle: String = "") -> void:
	menu = id
	if is_instance_valid(seed_box):
		_seed = seed_box.text
	seed_box = null
	for item in row_box.get_children():
		row_box.remove_child(item)
		item.queue_free()
	paper.material.set_shader_parameter("page", 0.0 if id=="home" else 1.0)
	row_box.position.y = 248 if id=="home" else 223
	row_box.size = Vector2(302 if id=="home" else 478, 0)
	if not heading.is_empty():
		_label(row_box, heading, 23, PARCHMENT)
	if not subtitle.is_empty():
		var note := _label(row_box, subtitle, 15, QUIET)
		note.custom_minimum_size.y = 36
		note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _style(bg: Color, left: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var out := StyleBoxFlat.new()
	out.bg_color = bg
	out.border_color = left
	out.border_width_left = 3
	out.border_blend = false
	out.content_margin_left = 16
	out.content_margin_right = 16
	out.content_margin_top = 3
	out.content_margin_bottom = 3
	return out

func _row(id: String, caption: String, side: String, fn: Callable, enabled := true, dense := false) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.text = caption
	btn.accessibility_name = caption + " " + side
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 39 if dense else 57)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	btn.add_theme_font_override("font",_face)
	btn.add_theme_font_size_override("font_size", 18 if dense else 22)
	var blank := _style(Color.TRANSPARENT)
	var active := _style(Color.TRANSPARENT, CORAL)
	btn.add_theme_stylebox_override("normal", blank)
	btn.add_theme_stylebox_override("disabled", blank)
	for state in ["hover", "focus", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, active)
	btn.add_theme_stylebox_override("pressed",_style(Color("#eddaa531"), GOLD))
	btn.add_theme_color_override("font_color", Color("#d1dadc"))
	btn.add_theme_color_override("font_hover_color", GOLD)
	btn.add_theme_color_override("font_focus_color", GOLD)
	btn.add_theme_color_override("font_pressed_color", GOLD)
	btn.add_theme_color_override("font_disabled_color", Color("#8c9aa0"))
	btn.disabled = not enabled
	row_box.add_child(btn)
	var code := _label(btn, side, 14 if dense else 15, QUIET if enabled else Color("#92a0a4"), _face if not side.is_empty() and side.unicode_at(0) > 127 else _mono)
	code.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	code.offset_right = -16
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if enabled:
		btn.pressed.connect(func():
			if _closing: return
			AudioManager.play_sfx("ui_click", -14.0, 1.08)
			fn.call())
		btn.mouse_entered.connect(func():
			if btn.is_visible_in_tree(): btn.grab_focus())
		btn.focus_entered.connect(func(): code.add_theme_color_override("font_color",GOLD))
		btn.focus_exited.connect(func(): code.add_theme_color_override("font_color",QUIET))
	return btn

func _focus_initial(btn: Button) -> void:
	if is_visible_in_tree() and not btn.disabled:
		btn.grab_focus()

func _back() -> void:
	_row("Back", "返回", "ESC", home, true, true)

func home() -> void:
	_sheet("home")
	var latest := GameState.latest_release_slot()
	var continuation := GameState.release_summary(latest) if latest > 0 else {}
	var first := _row("Continue", "继续调查", "" if latest == 0 else "%02dF" % continuation.current_floor, func(): _load_slot(latest), latest != 0)
	var fresh := _row("New", "开始调查", "", _new)
	_row("Records", "调查存档", "", _records)
	_row("Trial", "试玩楼层", "", _trials)
	_row("Sound", "声音设置", "", _sound)
	var camera: CameraRig = get_parent().presentation_camera
	var mode := "插画" if is_instance_valid(camera) and camera.is_illustrated() else "原画"
	var toggle := _row("Style", "画面风格", mode, _toggle_style)
	toggle.tooltip_text = "游戏中按 F6 或在暂停菜单切换"
	if not OS.has_feature("web"):
		_row("Quit", "退出游戏", "", _leave)
	_focus_initial(first if latest != 0 else fresh)

func _toggle_style() -> void:
	get_parent()._toggle_paint()
	home()
	_focus_initial(row_box.get_node("Style") as Button)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and not _closing:
		_leave()

func _leave() -> void:
	if _closing: return
	_closing = true
	# Drain streaming playback and active click tails before disposing the window.
	var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_property(self,"modulate",Color.BLACK,0.16)
	await fade.finished
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for player in get_tree().root.find_children("*", kind, true, false):
			player.stop()
	await get_tree().create_timer(0.09, true).timeout
	get_tree().quit()

func _seed_entry() -> void:
	var line := HBoxContainer.new()
	row_box.add_child(line)
	var desc := _label(line, "楼层种子", 17, QUIET)
	desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc.custom_minimum_size = Vector2(117, 47)
	seed_box = LineEdit.new()
	seed_box.name = "Seed"
	seed_box.text = _seed
	seed_box.placeholder_text = "留空随机"
	seed_box.max_length = 14
	seed_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_box.add_theme_stylebox_override("normal", _style(Color("#14241ff0"),Color("#65786c")))
	seed_box.add_theme_stylebox_override("focus", _style(Color("#20362e"),GOLD))
	seed_box.add_theme_font_size_override("font_size",18)
	line.add_child(seed_box)
	seed_box.text_submitted.connect(func(_value:String):
		var first := row_box.get_node_or_null("NewSlot1") as Button
		if first: first.grab_focus())

func _parse_seed() -> int:
	var txt := _seed.strip_edges()
	if is_instance_valid(seed_box):
		txt = seed_box.text.strip_edges()
	if txt.is_empty():
		return int(Time.get_ticks_usec()%899999)+100000
	return int(txt) if txt.is_valid_int() and int(txt) >= 0 else txt.hash()

func _new() -> void:
	_sheet("new", "开始调查", "每次换层都会自动保存。")
	_seed_entry()
	for i in range(1,4):
		var slot := i
		var record := GameState.release_summary(slot)
		var protected := record.is_empty() and FileAccess.file_exists(GameState.slot_path(slot))
		var side := "不兼容" if protected else "空白"
		if not record.is_empty():
			side = "%02dF   /   %d" % [record.current_floor, record.global_seed]
		var b := _row("NewSlot%d" % i, "存档  %02d" % i, side, func(): _choose(slot), not protected)
		if i==1:
			_focus_initial(b)
	_back()

func _choose(slot: int) -> void:
	if not FileAccess.file_exists(GameState.slot_path(slot)):
		_begin(slot)
		return
	if GameState.release_summary(slot).is_empty():
		_records()
		return
	_record_choice = slot
	_sheet("confirm", "覆盖存档 %02d？" % slot, "该存档的原有进度会被替换。")
	_focus_initial(_row("Cancel", "保留原存档", "", _new))
	_row("ConfirmOverwrite", "确认覆盖并开始", "", func(): _begin(_record_choice))

func _begin(slot: int) -> void:
	var seed_val := _parse_seed()
	GameState.release_slot = slot
	get_parent().start_new_game.emit(seed_val, 0)
	if not GameState.save_game():
		GameState.message_logged.emit("未能写入进度，请检查存储空间。")

func _records() -> void:
	_sheet("records", "调查存档", "试玩进度单独保存。")
	var first: Button
	for i in range(1,5):
		var slot := i
		var record := GameState.release_summary(i)
		var side := "空白" if not FileAccess.file_exists(GameState.slot_path(i)) else "不兼容"
		if not record.is_empty():
			side = "%02dF   /   %d" % [record.current_floor, record.global_seed]
		var cap := "存档  %02d" % slot if slot < 4 else "试玩记录"
		var b := _row("LoadSlot%d" % i, cap, side, func(): _load_slot(slot), not record.is_empty())
		if first == null and not b.disabled:
			first = b
	_back()
	_focus_initial(first if first != null else row_box.get_node("Back") as Button)

func _load_slot(slot: int) -> void:
	if GameState.release_summary(slot).is_empty():
		_records()
		return
	GameState.release_slot = slot
	get_parent().continue_saved_game.emit()

func _trials() -> void:
	_sheet("trials", "试玩楼层", "按 Esc 可保存试玩进度，不会覆盖正式存档。")
	row_box.position.y = 212
	for i in TRIAL.size():
		var spec: Array = TRIAL[i]
		var index := i
		var caption := "%s    %s" % [spec[0],spec[1]]
		var side := "# %d" % int(spec[2]) if int(spec[2]) > 0 else ""
		var b := _row("Trial%d" % index, caption, side, func(): _preview(index), true, true)
		if i==0: _focus_initial(b)
	_back()

func _preview(index: int) -> void:
	GameState.release_slot = 4
	var spec: Array = TRIAL[index]
	get_parent().start_new_game.emit(_parse_seed() if int(spec[2]) < 0 else int(spec[2]), int(spec[3]))

func _sound() -> void:
	var credit := "BGM: Suno / Non-commercial demo" if OS.has_feature("web") and ResourceLoader.exists(Score.TRACK_PATH) else ""
	_sheet("audio", "声音设置", credit)
	var captions := ["主音量", "背景音乐", "环境与音效"]
	for i in 3:
		var idx := i
		var line := HBoxContainer.new()
		line.custom_minimum_size.y = 68
		line.add_theme_constant_override("separation", 12)
		row_box.add_child(line)
		var name_label := _label(line, captions[i], 18, PARCHMENT)
		name_label.custom_minimum_size.x = 112
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var slider := HSlider.new()
		slider.name = "Level%d" % i
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 1
		slider.value = _levels[i]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var track := StyleBoxFlat.new()
		track.bg_color = Color("#526259")
		track.content_margin_top = 2
		track.content_margin_bottom = 3
		var progress := track.duplicate()
		progress.bg_color = GOLD
		slider.add_theme_stylebox_override("slider", track)
		slider.add_theme_stylebox_override("grabber_area", progress)
		slider.add_theme_stylebox_override("grabber_area_highlight", progress)
		line.add_child(slider)
		var value_label := _label(line, "%3d" % int(_levels[i]), 16, GOLD, _mono)
		value_label.custom_minimum_size.x = 42
		value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		slider.value_changed.connect(func(value: float):
			_levels[idx] = value
			value_label.text = "%3d" % int(value)
			_apply_sound(idx)
			_store_sound())
		if i==0: _focus_slider(slider)
	_row("Defaults", "恢复默认", "", func():
		_levels = [100.0, 100.0, 100.0]
		for j in _buses.size(): _apply_sound(j)
		_store_sound()
		_sound(), true, true)
	_back()

func _focus_slider(s: HSlider) -> void:
	if is_visible_in_tree(): s.grab_focus()

func _read_sound() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG)
	for i in _buses.size():
		_levels[i] = clampf(float(cfg.get_value("mixer",_buses[i],100.0)),0.0,100.0)
		_apply_sound(i)

func _apply_sound(which: int) -> void:
	var bus := AudioServer.get_bus_index(_buses[which])
	if bus < 0: return
	AudioServer.set_bus_mute(bus, _levels[which] <= .0)
	AudioServer.set_bus_volume_db(bus,(Score.default_music_db() if which == 1 else 0.0) + linear_to_db(maxf(0.0001, _levels[which] * 0.01)))

func _store_sound() -> void:
	var cfg := ConfigFile.new()
	for i in _buses.size():
		cfg.set_value("mixer", _buses[i], _levels[i])
	cfg.save(CONFIG)

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo(): return
	if event.is_action_pressed("ui_cancel") and menu != "home":
		if menu == "confirm": _new()
		else: home()
		get_viewport().set_input_as_handled()
