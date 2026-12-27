class_name GameUI
extends CanvasLayer
## Restrained corporate access-control & employee-badge UI system.
## Clean typography, matte architectural panels, zero neon/glassmorphism clutter.
## Includes Title/Seed menu, minimal HUD, Inventory, Dialogue, Boss bar,
## Extraction choice modal, Pause/Save menu, and F3 Developer Debug Schematic!

signal start_new_game(seed_val: int, start_floor: int)
signal continue_saved_game()
signal resume_game()
signal camera_shake_changed(level: int)
signal save_requested()
signal return_to_title_requested()
signal boss_extract_chosen()
signal boss_continue_chosen(next_floor: int)
signal retry_floor_requested()

var _title_panel: Control
var _seed_input: LineEdit
var _continue_btn: Button

var _hud_root: Control
var _badge_label: Label
var _cam_label: Label
var _camera_name: String = "第三人称"
var _last_battery_percent: int = -1
var _objective_label: Label
var _hp_bar: ProgressBar
var _stam_bar: ProgressBar
var _comp_bar: ProgressBar
var _flash_label: Label
var _hotbar_labels: Array[Label] = []
var _hotbar_panel: PanelContainer
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _prompt_key: Label
var _prompt_age := 0.0
var _active_slot: StyleBoxFlat
var _empty_slot := StyleBoxEmpty.new()
var _dialogue_panel: PanelContainer
var _dialogue_speaker: Label
var _dialogue_text: Label
var _dialogue_timer: float = 0.0
var _log_label: Label
var _receipt_time := 0.0
var _hint_time := 0.0
var _was_lit := false
var _crosshair: ColorRect

var _boss_panel: PanelContainer
var _boss_title: Label
var _boss_bar: ProgressBar

const Typography := preload("res://src/ui/ShiftTypography.gd")
const ShiftBoard := preload("res://src/rendering/NightShiftPuzzle.gd")
const ShiftConsole := preload("res://src/ui/NightShiftConsole.gd")
const Notebook := preload("res://src/ui/FieldNotebook.gd")
var _inv_panel: Notebook

var presentation_camera: CameraRig
var _illustration_button: Button
var _save_button: Button
var _pause_panel: PanelContainer
var _shake_option: OptionButton
var _controls_hint: Label
const DRY_HINT := "WASD 移动 | Shift 跑 | C 蹲 | Space 滑铲·翻越·招手\n左键 攻击/投掷 | 狙击长按 | 右键 手枪\nE 交互 | V 视角 | F 手电 | 滚轮 / 1–8 装备 | B 引爆\n= / - 镜头远近 | I 调查簿 | F3 调试 | Esc 菜单"
const WET_HINT := "进入积水：WASD 划水 | Space 上浮 | C / Ctrl 下潜\nE 交互 | F 手电 | V 视角 | I 调查簿 | Esc 菜单"
var _death_panel: PanelContainer
var _boss_choice_panel: PanelContainer
var _boss_next_floor: int = 11

# Developer Debug Overlay (F3)
var _debug_panel: PanelContainer
var _debug_text: Label
var _debug_map: Control
var _debug_bp: FloorBlueprint = null
var _debug_player_ref: Node3D = null


func _ready() -> void:
	layer = 10
	_build_hud()
	_build_title_menu()
	_build_inventory_panel()
	_build_pause_and_modals()
	_build_debug_overlay()
	var typeface := Theme.new()
	typeface.default_font = Typography.ui_font()
	for layer_root in get_children():
		if layer_root is Control:
			layer_root.theme = typeface

	GameState.stats_changed.connect(_refresh_stats)
	GameState.inventory_changed.connect(_refresh_hotbar_and_inventory)
	GameState.dialogue_requested.connect(show_dialogue)
	GameState.message_logged.connect(push_log)

	_refresh_stats()
	_refresh_hotbar_and_inventory()


func _make_matte_style(bg: Color, border: Color, border_w: int = 1, radius: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Captured pointer events land at the crosshair before _unhandled_input.
	_hud_root.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	add_child(_hud_root)

	# --- Top-Left: Corporate Employee Badge Status Card ---
	var card := PanelContainer.new()
	card.position = Vector2(20, 18)
	card.custom_minimum_size = Vector2(292, 110)
	var badge := _make_matte_style(Color("#161c1ce0"), Color("#b2a283"), 0)
	badge.border_width_left = 3
	card.add_theme_stylebox_override("panel", badge)
	_hud_root.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	_badge_label = Label.new()
	_badge_label.text = "ID: INV-0419  |  00F 街边与大堂"
	_badge_label.add_theme_font_size_override("font_size", 14)
	_badge_label.add_theme_color_override("font_color", Color(0.92, 0.89, 0.82))
	vb.add_child(_badge_label)

	_cam_label = Label.new()
	_cam_label.text = "[V] 第三人称  |  [F] 手电 100%"
	_cam_label.add_theme_font_size_override("font_size", 12)
	_cam_label.add_theme_color_override("font_color", Color(0.68, 0.69, 0.67))
	vb.add_child(_cam_label)

	_hp_bar = _make_vital_row(vb, "生命 HP", Color(0.76, 0.30, 0.27))
	_stam_bar = _make_vital_row(vb, "耐力 ST", Color(0.68, 0.62, 0.42))
	_comp_bar = _make_vital_row(vb, "镇定 CM", Color(0.45, 0.58, 0.64))

	_objective_label = Label.new()
	_objective_label.add_theme_font_size_override("font_size", 13)
	_objective_label.add_theme_color_override("font_color", Color(0.86, 0.79, 0.60))
	vb.add_child(_objective_label)

	# Subtle center reticle (minimal dot)
	_crosshair = ColorRect.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.size = Vector2(4, 4)
	_crosshair.color = Color(0.94, 0.92, 0.86, 0.72)
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -2
	_crosshair.offset_top = -2
	_crosshair.offset_right = 2
	_crosshair.offset_bottom = 2
	_hud_root.add_child(_crosshair)

	# --- Top-Center: Boss Bar (hidden unless on Boss floor) ---
	_boss_panel = PanelContainer.new()
	_boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_panel.offset_left = -240
	_boss_panel.offset_right = 240
	_boss_panel.offset_top = 18
	_boss_panel.offset_bottom = 78
	_boss_panel.add_theme_stylebox_override("panel", _make_matte_style(Color(0.11, 0.09, 0.10, 0.90), Color(0.76, 0.46, 0.32, 0.85), 1))
	_boss_panel.visible = false
	_hud_root.add_child(_boss_panel)
	var bvb := VBoxContainer.new()
	_boss_panel.add_child(bvb)
	_boss_title = Label.new()
	_boss_title.text = "第十层审计官 — EXECUTIVE AUDITOR"
	_boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_title.add_theme_font_size_override("font_size", 14)
	_boss_title.add_theme_color_override("font_color", Color(0.94, 0.84, 0.74))
	bvb.add_child(_boss_title)
	_boss_bar = ProgressBar.new()
	_boss_bar.custom_minimum_size = Vector2(440, 12)
	_boss_bar.show_percentage = false
	_boss_bar.add_theme_stylebox_override("fill", _make_matte_style(Color(0.76, 0.28, 0.24), Color.TRANSPARENT, 0, 1))
	_boss_bar.add_theme_stylebox_override("background", _make_matte_style(Color(0.18, 0.16, 0.17), Color(0.4, 0.35, 0.35), 1, 1))
	bvb.add_child(_boss_bar)

	# --- Bottom-Center: Interaction Prompt ---
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_top = -126
	_prompt_panel.offset_bottom = -86
	var prompt_style := _make_matte_style(Color("#141a19ed"), Color("#a8997f"), 0)
	prompt_style.content_margin_top = 6
	prompt_style.content_margin_bottom = 6
	prompt_style.border_width_bottom = 1
	_prompt_panel.add_theme_stylebox_override("panel", prompt_style)
	_prompt_panel.visible = false
	_hud_root.add_child(_prompt_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt_panel.add_child(row)
	_prompt_key = Label.new()
	_prompt_key.text = "E"
	_prompt_key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_key.custom_minimum_size = Vector2(26,24)
	_prompt_key.add_theme_font_size_override("font_size", 15)
	_prompt_key.add_theme_color_override("font_color", Color("#19221d"))
	var keycap := StyleBoxFlat.new()
	keycap.bg_color = Color("#dfd3b7")
	keycap.set_corner_radius_all(3)
	_prompt_key.add_theme_stylebox_override("normal", keycap)
	row.add_child(_prompt_key)
	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_font_size_override("font_size", 16)
	_prompt_label.add_theme_color_override("font_color", Color("#f1efe4"))
	row.add_child(_prompt_label)

	# --- Bottom-Center: Expandable Hotbar ---
	var hb_panel := PanelContainer.new()
	_hotbar_panel = hb_panel
	hb_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb_panel.offset_left = -310
	hb_panel.offset_right = 310
	hb_panel.offset_top = -68
	hb_panel.offset_bottom = -16
	hb_panel.add_theme_stylebox_override("panel", _make_matte_style(Color(0.09, 0.10, 0.11, 0.84), Color(0.45, 0.44, 0.41, 0.7), 1))
	_hud_root.add_child(hb_panel)
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 7)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_active_slot = StyleBoxFlat.new()
	_active_slot.bg_color = Color("#3c3d33")
	_active_slot.border_color = Color("#dbc28d")
	_active_slot.border_width_bottom = 2
	hb_panel.add_child(hbox)
	for i in range(9):
		var lb := Label.new()
		lb.custom_minimum_size = Vector2(90, 32)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lb.add_theme_font_size_override("font_size", 13)
		hbox.add_child(lb)
		_hotbar_labels.append(lb)

	# --- Bottom-Center-Upper: Dialogue / Environmental Broadcast Strip ---
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dialogue_panel.offset_left = -360
	_dialogue_panel.offset_right = 360
	_dialogue_panel.offset_top = -230
	_dialogue_panel.offset_bottom = -140
	_dialogue_panel.add_theme_stylebox_override("panel", _make_matte_style(Color(0.08, 0.09, 0.10, 0.92), Color(0.72, 0.68, 0.58, 0.85), 1))
	_dialogue_panel.visible = false
	_hud_root.add_child(_dialogue_panel)
	var dvb := VBoxContainer.new()
	_dialogue_panel.add_child(dvb)
	var byline := HBoxContainer.new()
	dvb.add_child(byline)
	_dialogue_speaker = Label.new()
	_dialogue_speaker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialogue_speaker.add_theme_font_size_override("font_size", 13)
	_dialogue_speaker.add_theme_color_override("font_color", Color("#dec694"))
	byline.add_child(_dialogue_speaker)
	var recall := Label.new()
	recall.text = "I   调查簿回看"
	recall.add_theme_font_size_override("font_size", 12)
	recall.add_theme_color_override("font_color", Color("#b4c7ba"))
	byline.add_child(recall)
	_dialogue_text = Label.new()
	_dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_text.add_theme_font_size_override("font_size", 15)
	_dialogue_text.add_theme_color_override("font_color", Color(0.95, 0.94, 0.90))
	dvb.add_child(_dialogue_text)

	# One transient receipt below the badge. Full text remains in the notebook.
	_log_label = Label.new()
	_log_label.position = Vector2(20, 175)
	_log_label.size = Vector2(316, 58)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.max_lines_visible = 3
	_log_label.add_theme_font_size_override("font_size", 14)
	_log_label.add_theme_color_override("font_color", Color("#e7e7d6"))
	_log_label.add_theme_color_override("font_outline_color", Color("#121817"))
	_log_label.add_theme_constant_override("outline_size", 4)
	_log_label.hide()
	_hud_root.add_child(_log_label)

	# Controls reminder strip (top-right, ultra-subtle)
	var hint := Label.new()
	hint.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hint.offset_left = -330
	hint.offset_right = -18
	hint.offset_top = 18
	hint.offset_bottom = 85
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_controls_hint = hint
	hint.text = DRY_HINT
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_constant_override("outline_size", 3)
	hint.add_theme_color_override("font_outline_color", Color("#151c1c"))
	hint.add_theme_color_override("font_color", Color(0.88, 0.88, 0.82, 0.95))
	_hud_root.add_child(hint)


func _make_vital_row(parent: VBoxContainer, label_txt: String, fill_col: Color) -> ProgressBar:
	var hb := HBoxContainer.new()
	parent.add_child(hb)
	var lb := Label.new()
	lb.text = label_txt
	lb.custom_minimum_size = Vector2(58, 14)
	lb.add_theme_font_size_override("font_size", 11)
	lb.add_theme_color_override("font_color", Color(0.78, 0.77, 0.74))
	hb.add_child(lb)
	var pb := ProgressBar.new()
	pb.custom_minimum_size = Vector2(198, 10)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.show_percentage = false
	pb.max_value = 100.0
	pb.value = 100.0
	# The generic panel style has 16 px of padding. Use unpadded meter ink.
	var ink := StyleBoxFlat.new()
	ink.bg_color = fill_col
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#323b3b")
	pb.add_theme_stylebox_override("fill", ink)
	pb.add_theme_stylebox_override("background", track)
	hb.add_child(pb)
	return pb


func _menu_text(parent: Control, text: String, pts: int, ink: Color) -> Label:
	var line := Label.new()
	line.text = text
	line.add_theme_font_size_override("font_size", pts)
	line.add_theme_color_override("font_color", ink)
	parent.add_child(line)
	return line


func _desk_button(parent: Control, text: String, handler: Callable, accent := Color("#c1c6bc"), primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 40 if primary else 34
	button.add_theme_font_size_override("font_size", 16 if primary else 14)
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var hover: bool = state == "hover" or state == "focus"
		var bg := Color("#222d2d").lightened(.10 if hover else 0.0)
		if primary:
			bg = accent.lightened(.095 if hover else 0.0)
		if state.ends_with("pressed"):
			bg = bg.darkened(.14)
		var style := _make_matte_style(bg, accent, 1 if state == "focus" else 0, 1)
		style.content_margin_left = 7
		style.content_margin_right = 7
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		if text.contains("\n"):
			style.border_width_top = 2
		button.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color("#18231f") if primary else accent)
	button.pressed.connect(handler)
	parent.add_child(button)
	return button


func _build_title_menu() -> void:
	if OS.has_feature("nightdesk"):
		_title_panel = preload("res://release/ReleaseDesk.gd").new()
		add_child(_title_panel)
		return
	_title_panel = Control.new()
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title_panel)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.06, 0.07, 0.08, 0.44)
	_title_panel.add_child(dim)

	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.offset_left = 52
	box.offset_right = 504
	box.offset_top = -230
	box.offset_bottom = 230
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	var cover := _make_matte_style(Color("#151c1cf5"), Color("#bfae87"), 0)
	cover.border_width_top = 3
	cover.content_margin_left = 22
	cover.content_margin_right = 22
	cover.content_margin_top = 18
	cover.content_margin_bottom = 18
	box.add_theme_stylebox_override("panel", cover)
	_title_panel.add_child(box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	box.add_child(vb)
	_menu_text(vb, "ARCHITECTURAL ANOMALY INVESTIGATION BUREAU     /     0419", 11, Color("#caba95"))
	_menu_text(vb, "THE BUILDING NEVER ENDS", 27, Color("#f2efe2"))
	_menu_text(vb, "登记楼层  10 层      /      实测高度  不明", 14, Color("#abb5af"))

	var seed_row := HBoxContainer.new()
	vb.add_child(seed_row)
	var slb := _menu_text(seed_row, "调查种子   SEED", 13, Color("#d6d7c8"))
	slb.custom_minimum_size = Vector2(130,30)
	slb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_seed_input = LineEdit.new()
	_seed_input.text = str(GameState.global_seed)
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.add_theme_font_size_override("font_size", 15)
	seed_row.add_child(_seed_input)

	_desk_button(vb, "开始调查    /    00F 街边与大堂", func(): start_new_game.emit(_parse_seed(), 0), Color("#e1d1ac"), true)
	_continue_btn = _desk_button(vb, "继续上次调查存档", func(): continue_saved_game.emit())
	_continue_btn.visible = GameState.has_save_file()

	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 6)
	vb.add_child(q_row)
	for item in [["直达 01F", 1], ["直达 02F", 2], ["05F 补给屋", 5], ["10F Boss", 10]]:
		var destination: int = item[1]
		_desk_button(q_row, item[0], func(): start_new_game.emit(_parse_seed(), destination))

	var demo_row := HBoxContainer.new()
	demo_row.add_theme_constant_override("separation", 6)
	vb.add_child(demo_row)
	_desk_button(demo_row, "09F 淹水层试玩", func(): start_new_game.emit(77620, 9)).tooltip_text = "固定种子 77620"
	_desk_button(demo_row, "06F 装备室试玩", func(): start_new_game.emit(62307, 6)).tooltip_text = "固定种子 62307"
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(space)
	_menu_text(vb, "夜班委托    /    固定种子试玩", 14, Color("#d6d7c8"))
	var tasks := HBoxContainer.new()
	tasks.add_theme_constant_override("separation", 8)
	vb.add_child(tasks)
	for entry in [["后勤层", "ARCHIVE", 77602], ["维护层", "MAINTENANCE", 77605], ["异空间实验室", "SURREAL", 77613]]:
		var demo_seed: int = entry[2]
		var theme_code: String = entry[1]
		var text := "%s\n%s" % [entry[0], ShiftBoard.HEADINGS[theme_code]]
		var jump := _desk_button(tasks, text, func(): start_new_game.emit(demo_seed, 3), ShiftConsole.TINTS[theme_code])
		jump.name = "Shift_" + theme_code
		jump.custom_minimum_size.y = 68
		jump.accessibility_name = text
		jump.text = ""
		var caption := VBoxContainer.new()
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.alignment = BoxContainer.ALIGNMENT_CENTER
		caption.add_theme_constant_override("separation", 4)
		jump.add_child(caption)
		var floor_name := _menu_text(caption, entry[0], 12, Color("#b0bcb5"))
		var title := _menu_text(caption, ShiftBoard.HEADINGS[theme_code], 15, ShiftConsole.TINTS[theme_code])
		for line in [floor_name, title]:
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		jump.tooltip_text = "固定种子 %d · 靠近墙上终端按 E" % demo_seed


func _build_inventory_panel() -> void:
	_inv_panel = Notebook.new()
	_inv_panel.name = "FieldNotebook"
	_inv_panel.hide()
	add_child(_inv_panel)


func _build_pause_and_modals() -> void:
	# Pause menu
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -180
	_pause_panel.offset_right = 180
	_pause_panel.offset_top = -120
	_pause_panel.offset_bottom = 120
	_pause_panel.add_theme_stylebox_override("panel", _make_matte_style(Color(0.09, 0.10, 0.11, 0.95), Color(0.65, 0.62, 0.54), 1))
	_pause_panel.visible = false
	add_child(_pause_panel)
	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(pvb)
	var plb := Label.new()
	plb.text = "调查暂停  |  PAUSED"
	plb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plb.add_theme_font_size_override("font_size", 16)
	pvb.add_child(plb)
	for spec in [["继续游戏", func(): emit_signal("resume_game")], ["保存当前进度", func(): emit_signal("save_requested")], ["返回主菜单", func(): emit_signal("return_to_title_requested")]]:
		var b := Button.new()
		b.text = spec[0]
		if b.text == "保存当前进度": _save_button = b
		b.pressed.connect(spec[1])
		pvb.add_child(b)
	var shake_row := HBoxContainer.new()
	shake_row.add_theme_constant_override("separation", 9)
	pvb.add_child(shake_row)
	var shake_caption := Label.new()
	shake_caption.text = "镜头震动"
	shake_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shake_row.add_child(shake_caption)
	_shake_option = OptionButton.new()
	_shake_option.add_item("标准")
	_shake_option.add_item("减弱")
	_shake_option.add_item("关闭")
	_shake_option.tooltip_text = "只调整受击和动作反馈的镜头抖动；角色动作、声音及物理不变。"
	_shake_option.item_selected.connect(func(level: int): camera_shake_changed.emit(level))
	shake_row.add_child(_shake_option)

	_illustration_button = Button.new()
	_illustration_button.name = "Illustration"
	_illustration_button.pressed.connect(_toggle_paint)
	pvb.add_child(_illustration_button)

	# Death overlay
	_death_panel = PanelContainer.new()
	_death_panel.set_anchors_preset(Control.PRESET_CENTER)
	_death_panel.offset_left = -210
	_death_panel.offset_right = 210
	_death_panel.offset_top = -95
	_death_panel.offset_bottom = 95
	_death_panel.add_theme_stylebox_override("panel", _make_matte_style(Color(0.14, 0.07, 0.07, 0.95), Color(0.78, 0.34, 0.30), 1))
	_death_panel.visible = false
	add_child(_death_panel)
	var dvb := VBoxContainer.new()
	dvb.add_theme_constant_override("separation", 12)
	_death_panel.add_child(dvb)
	var dlb := Label.new()
	dlb.text = "调查中断 — 生命体征消失\n大楼已重置本层空间索引。"
	dlb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dlb.add_theme_font_size_override("font_size", 15)
	dvb.add_child(dlb)
	var rb := Button.new()
	rb.text = "重新部署当前楼层"
	rb.pressed.connect(func():
		_death_panel.visible = false
		emit_signal("retry_floor_requested")
	)
	dvb.add_child(rb)

	# Boss Defeated: Extraction vs Ascend Deeper
	_boss_choice_panel = PanelContainer.new()
	_boss_choice_panel.set_anchors_preset(Control.PRESET_CENTER)
	_boss_choice_panel.offset_left = -250
	_boss_choice_panel.offset_right = 250
	_boss_choice_panel.offset_top = -125
	_boss_choice_panel.offset_bottom = 125
	_boss_choice_panel.add_theme_stylebox_override("panel", _make_matte_style(Color(0.09, 0.10, 0.11, 0.96), Color(0.84, 0.72, 0.44), 2))
	_boss_choice_panel.visible = false
	add_child(_boss_choice_panel)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 12)
	_boss_choice_panel.add_child(cvb)
	var clb := Label.new()
	clb.text = "阶段性异常清除完成\n\n审计官已被击败。应急撤离电梯已临时恢复，\n同时上方第 11 层及更深处的楼梯门禁也已开启。"
	clb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cvb.add_child(clb)
	var b_ext := Button.new()
	b_ext.text = "阶段性撤离 — 返回大堂并归档战利品"
	b_ext.pressed.connect(func():
		_boss_choice_panel.visible = false
		emit_signal("boss_extract_chosen")
	)
	cvb.add_child(b_ext)
	var b_cont := Button.new()
	b_cont.text = "继续向上深入无限楼层 (11F+)"
	b_cont.pressed.connect(func():
		_boss_choice_panel.visible = false
		emit_signal("boss_continue_chosen", _boss_next_floor)
	)
	cvb.add_child(b_cont)


func _build_debug_overlay() -> void:
	_debug_panel = PanelContainer.new()
	_debug_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_debug_panel.offset_left = -360
	_debug_panel.offset_right = -16
	_debug_panel.offset_top = 92
	_debug_panel.offset_bottom = 490
	_debug_panel.add_theme_stylebox_override("panel", _make_matte_style(Color(0.05, 0.06, 0.08, 0.90), Color(0.42, 0.76, 0.62, 0.85), 1))
	_debug_panel.visible = false
	add_child(_debug_panel)

	var vb := VBoxContainer.new()
	_debug_panel.add_child(vb)
	_debug_text = Label.new()
	_debug_text.add_theme_font_size_override("font_size", 11)
	_debug_text.add_theme_color_override("font_color", Color(0.76, 0.92, 0.82))
	vb.add_child(_debug_text)

	_debug_map = _DebugGraphDrawer.new()
	_debug_map.custom_minimum_size = Vector2(320, 220)
	vb.add_child(_debug_map)


func _parse_seed() -> int:
	var txt := _seed_input.text.strip_edges()
	if txt.is_valid_int():
		return int(txt)
	return abs(txt.hash())


func show_title_menu() -> void:
	_title_panel.visible = true
	_pause_panel.visible = false
	_inv_panel.visible = false
	_hud_root.visible = false
	if OS.has_feature("nightdesk"):
		_title_panel.home()
		get_viewport().disable_3d = true
		_debug_panel.hide()
	else:
		_continue_btn.visible = GameState.has_save_file()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func hide_title_menu() -> void:
	get_viewport().disable_3d = false
	_title_panel.visible = false
	_hud_root.visible = true


func reset_overlays() -> void:
	_pause_panel.hide()
	_inv_panel.hide()
	_death_panel.hide()
	_boss_choice_panel.hide()


func set_camera_shake_level(level: int) -> void:
	if is_instance_valid(_shake_option):
		_shake_option.select(clampi(level, 0, _shake_option.item_count - 1))


func confirm_save(saved: bool, record: int) -> void:
	if not _save_button: return
	var target := "试玩记录" if record == 4 else ("记录夹 %02d" % record)
	_save_button.text = ("已保存 · " + target) if saved else "未能保存，请重试"


func _toggle_paint() -> void:
	if is_instance_valid(presentation_camera):
		presentation_camera.set_illustrated(not presentation_camera.is_illustrated())
		_refresh_paint_button()


func _refresh_paint_button() -> void:
	if is_instance_valid(_illustration_button) and is_instance_valid(presentation_camera):
		_illustration_button.text = "画面风格    " + ("插画" if presentation_camera.is_illustrated() else "原画")


func set_pause_visible(v: bool) -> void:
	if v: _refresh_paint_button()
	if _save_button: _save_button.text = "保存当前进度"
	_pause_panel.visible = v
	_hint_time = 4.0
	_controls_hint.modulate.a = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if v else Input.MOUSE_MODE_CAPTURED


func toggle_inventory() -> bool:
	_inv_panel.visible = not _inv_panel.visible
	_refresh_hotbar_and_inventory()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _inv_panel.visible else Input.MOUSE_MODE_CAPTURED
	return _inv_panel.visible


func show_death() -> void:
	_death_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func show_boss_choice(boss_floor: int) -> void:
	_boss_next_floor = boss_floor + 1
	_boss_choice_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_floor_header(floor_label: String, theme_name: String) -> void:
	var heading := "%s   /   %s" % [floor_label, theme_name]
	_badge_label.text = heading
	_inv_panel.begin_visit("%s   ·   %s" % [GameState.badge_id, heading])
	_log_label.hide()
	_receipt_time = 0.0
	_hint_time = 12.0 if _controls_hint.text == WET_HINT or floor_label == "00F" else 6.0
	_controls_hint.modulate.a = 1.0


func set_camera_header(mode_name: String) -> void:
	_camera_name = mode_name
	_refresh_camera_header(true)
	_crosshair.visible = (GameState.active_camera_mode != CameraRig.Mode.ISOMETRIC)


func _refresh_camera_header(force: bool = false) -> void:
	var battery := int(ceil(GameState.flashlight_battery))
	if force or battery != _last_battery_percent or GameState.flashlight_on != _was_lit:
		_last_battery_percent = battery
		_was_lit = GameState.flashlight_on
		_cam_label.text = "V  %s     /     F  手电 %s   %d%%" % [_camera_name.get_slice(" (",0), "开" if _was_lit else "关", battery]


func set_flood_controls(active: bool) -> void:
	if is_instance_valid(_controls_hint):
		_controls_hint.text = WET_HINT if active else DRY_HINT


func set_objective(text: String) -> void:
	var objective := "目标  /  " + text
	if _objective_label.text != objective:
		_objective_label.text = objective


func set_interact_prompt(txt: String) -> void:
	if txt.is_empty():
		_prompt_panel.hide()
		return
	var first_show := not _prompt_panel.visible
	_prompt_key.visible = txt.begins_with("[E]")
	_prompt_label.text = txt.trim_prefix("[E]").strip_edges()
	var half := ceilf((_prompt_label.get_minimum_size().x + (72.0 if _prompt_key.visible else 32.0)) * 0.5)
	_prompt_panel.offset_left = -half
	_prompt_panel.offset_right = half
	if first_show:
		_prompt_age = 0.0
		_prompt_panel.modulate.a = 0.6
	_prompt_panel.show()


func update_boss_bar(visible_flag: bool, hp: float = 0.0, max_hp: float = 1.0, phase: int = 1, shield: bool = false) -> void:
	_boss_panel.visible = visible_flag
	if visible_flag:
		_boss_bar.max_value = max_hp
		_boss_bar.value = hp
		var sh_txt := " [力场激活 — 拉下断路器]" if shield else ""
		_boss_title.text = "第十层审计官  |  PHASE %d%s" % [phase, sh_txt]


func hide_dialogue() -> void:
	_dialogue_panel.visible = false
	_dialogue_timer = 0.0


func show_dialogue(speaker: String, text: String, duration: float = 5.0) -> void:
	_dialogue_speaker.text = speaker
	_dialogue_text.text = text
	_dialogue_panel.visible = true
	_dialogue_timer = duration
	_inv_panel.record(speaker, text)


func push_log(msg: String) -> void:
	_inv_panel.record("操作回执", msg, true)
	_log_label.text = msg
	_log_label.modulate.a = 1.0
	_log_label.show()
	_receipt_time = 4.8


func _update_notices(delta: float) -> void:
	# The world is paused while reading. Keep context intact when returning.
	var reading := _inv_panel.visible or (get_tree().paused and get_tree().has_group("night_shift_console"))
	_hud_root.modulate.a = 0.0 if reading else 1.0
	if get_tree().paused:
		return
	if _prompt_panel.visible and _prompt_age < 0.12:
		_prompt_age += delta
		_prompt_panel.modulate.a = lerpf(0.6, 1.0, smoothstep(0.0, 0.12, _prompt_age))
	if _receipt_time > 0.0:
		_receipt_time = maxf(0.0, _receipt_time - delta)
		_log_label.modulate.a = smoothstep(0.0, 0.5, _receipt_time)
		if _receipt_time == 0.0:
			_log_label.hide()
	if _hint_time > 0.0:
		_hint_time = maxf(0.0, _hint_time - delta)
		_controls_hint.modulate.a = smoothstep(0.0, 0.8, _hint_time)


func set_debug_context(bp: FloorBlueprint, player_ref: Node3D) -> void:
	_debug_bp = bp
	_debug_player_ref = player_ref
	if _debug_map and _debug_map.has_method("set_data"):
		_debug_map.set_data(bp, player_ref)


func toggle_debug() -> void:
	GameState.debug_mode = not GameState.debug_mode
	_debug_panel.visible = GameState.debug_mode


func _process(delta: float) -> void:
	_refresh_camera_header()
	_update_notices(delta)
	if _dialogue_panel.visible and not get_tree().paused:
		_dialogue_timer -= delta
		if _dialogue_timer <= 0.0:
			_dialogue_panel.visible = false
	if _debug_panel.visible:
		_refresh_debug_overlay()


func _refresh_stats() -> void:
	_hp_bar.value = GameState.hp
	_stam_bar.value = GameState.stamina
	_comp_bar.value = GameState.composure
	_refresh_camera_header()


func _refresh_hotbar_and_inventory() -> void:
	var names := ["[1] 武士刀" if GameState.hotbar_ids[0] == "katana" else "[1] 撬棍",
		"[2] %s %d/%d" % ["左轮" if GameState.get_sidearm_id() == "revolver" else "手枪", GameState.ammo_in_mag, GameState.ammo_reserve],
		"[3] 绷带 x%d" % GameState.get_item_count("bandage"),
		"[4] 肾上腺素 x%d" % GameState.get_item_count("adrenaline"),
		"[5] 电池 x%d" % GameState.get_item_count("battery")]
	var heavy := GameState.get_heavy_weapon_id()
	var rifle_owned := heavy == "scoped_rifle"
	names.append(("[6] 霰弹 %d/%d" % [GameState.shotgun_in_mag, GameState.shotgun_reserve]) if heavy == "shotgun" else ("[6] 狙击 %d/%d" % [GameState.rifle_in_mag, GameState.rifle_reserve]))
	var charge_visible := GameState.hotbar_ids.has("c4")
	names.append("[7] C4 ×%d  [B]" % GameState.get_item_count("c4"))
	var grenade_visible := GameState.hotbar_ids.has("grenade")
	names.append("[8] 手榴弹 ×%d" % GameState.get_item_count("grenade"))
	var laser_visible:=GameState.hotbar_ids.has("night_laser")
	names.append("[9] 星弧 ∞")
	var half_width := 255.0 + (57.0 if grenade_visible else 0.0) + (55.0 if not heavy.is_empty() else 0.0) + (61.0 if charge_visible else 0.0) + (52.0 if laser_visible else 0.0)
	_hotbar_panel.offset_left = -half_width
	_hotbar_panel.offset_right = half_width
	for i in range(_hotbar_labels.size()):
		_hotbar_labels[i].visible = i < 5 or (not heavy.is_empty() if i == 5 else (charge_visible if i == 6 else (grenade_visible if i == 7 else laser_visible)))
		_hotbar_labels[i].text = names[i]
		var active_index := i if i < 5 else GameState.hotbar_ids.find(heavy if i == 5 else ("c4" if i == 6 else ("grenade" if i == 7 else "night_laser")))
		var sel := active_index == GameState.equipped_slot
		_hotbar_labels[i].add_theme_stylebox_override("normal", _active_slot if sel else _empty_slot)
		_hotbar_labels[i].add_theme_color_override("font_color", Color(0.96, 0.88, 0.62) if sel else Color(0.74, 0.74, 0.72))

	var lines: Array[String] = []
	if GameState.get_item_count("ration")>0:
		lines.append("按 [0] 食用口粮，恢复生命与镇定")
	lines.append("门禁工牌: %s" % ("已领取" if GameState.has_employee_badge else "未领取"))
	lines.append("本层门禁卡: %s" % (", ".join(GameState.floor_keys) if not GameState.floor_keys.is_empty() else "无"))
	lines.append("9mm 弹药: %d 装填 / %d 备弹" % [GameState.ammo_in_mag, GameState.ammo_reserve])
	if rifle_owned or GameState.rifle_reserve > 0:
		lines.append("狙击弹药: %d 装填 / %d 备弹" % [GameState.rifle_in_mag, GameState.rifle_reserve])
	if heavy == "shotgun" or GameState.shotgun_reserve > 0:
		lines.append("霰弹: %d 装填 / %d 备弹" % [GameState.shotgun_in_mag, GameState.shotgun_reserve])
	_inv_panel.read_inventory(lines, GameState.inventory)


func _refresh_debug_overlay() -> void:
	var fps := Engine.get_frames_per_second()
	if _debug_bp == null:
		_debug_text.text = "[F3 DEBUG] FPS: %d | Floor 00 (Street & Lobby)\nSeed: %d | Awareness(hidden): %.1f (Tier %d)" % [
			fps, GameState.global_seed, GameState.building_awareness, GameState.get_awareness_tier()
		]
	else:
		var v := _debug_bp.verification
		_debug_text.text = "[F3 DEV DEBUG] FPS: %d | Floor %02dF (%s)\nSeed: %d (Hash: %d | v%s)\nGen: %.2f ms (Retries: %d) | Rooms: %d\nAnomalies: %s\nBFS: %s | Exit: %s | KeyOrder: %s | SafeSpawn: %s\nHidden Awareness: %.1f (Tier %d)" % [
			fps, _debug_bp.floor_number, _debug_bp.theme_id,
			_debug_bp.global_seed, _debug_bp.seed_hash, _debug_bp.generator_version,
			float(v.get("generation_ms", 0.0)), int(v.get("retries", 0)), _debug_bp.rooms.size(),
			", ".join(_debug_bp.active_anomalies) if not _debug_bp.active_anomalies.is_empty() else "None",
			str(v.get("bfs_ok", false)), str(v.get("exit_reachable", false)),
			str(v.get("key_order_valid", false)), str(v.get("spawn_safe", false)),
			GameState.building_awareness, GameState.get_awareness_tier()
		]
	if _debug_map:
		_debug_map.queue_redraw()


class _DebugGraphDrawer extends Control:
	var bp: FloorBlueprint
	var player_ref: Node3D

	func set_data(b: FloorBlueprint, p: Node3D) -> void:
		bp = b
		player_ref = p
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.08, 0.09, 0.9), true)
		if bp == null:
			return
		var sx := size.x / float(bp.grid_w)
		var sy := size.y / float(bp.grid_h)
		var sc := minf(sx, sy)
		var ox := (size.x - bp.grid_w * sc) * 0.5
		var oy := (size.y - bp.grid_h * sc) * 0.5

		# Draw walkable grid cells
		for y in range(bp.grid_h):
			for x in range(bp.grid_w):
				var c := bp.get_cell(x, y)
				if c == FloorBlueprint.CellType.VOID:
					continue
				var col := Color(0.24, 0.27, 0.30)
				if c == FloorBlueprint.CellType.WALL: col = Color(0.14, 0.16, 0.18)
				elif c == FloorBlueprint.CellType.WATER: col = Color(0.20, 0.45, 0.56)
				elif c == FloorBlueprint.CellType.DOOR: col = Color(0.85, 0.65, 0.25)
				elif c == FloorBlueprint.CellType.ANOMALY: col = Color(0.48, 0.28, 0.54)
				draw_rect(Rect2(ox + x * sc, oy + y * sc, sc, sc), col, true)

		# Draw Room Graph (MST in green, loop edges in cyan)
		for e in bp.graph_edges:
			var ca: Vector2i = bp.rooms[e["a"]]["center"]
			var cb: Vector2i = bp.rooms[e["b"]]["center"]
			var p1 := Vector2(ox + (ca.x + 0.5) * sc, oy + (ca.y + 0.5) * sc)
			var p2 := Vector2(ox + (cb.x + 0.5) * sc, oy + (cb.y + 0.5) * sc)
			draw_line(p1, p2, Color(0.35, 0.85, 0.52) if e["is_mst"] else Color(0.35, 0.72, 0.92), 1.5)

		# Spawn (blue) & Exit (gold)
		draw_circle(Vector2(ox + (bp.spawn_cell.x + 0.5) * sc, oy + (bp.spawn_cell.y + 0.5) * sc), 4.0, Color(0.35, 0.72, 1.0))
		draw_circle(Vector2(ox + (bp.exit_cell.x + 0.5) * sc, oy + (bp.exit_cell.y + 0.5) * sc), 4.0, Color(0.95, 0.82, 0.25))

		# Player live dot (red-white)
		if player_ref and is_instance_valid(player_ref):
			var pc := bp.world_to_cell(player_ref.global_position)
			draw_circle(Vector2(ox + (pc.x + 0.5) * sc, oy + (pc.y + 0.5) * sc), 4.5, Color(0.98, 0.35, 0.30))
