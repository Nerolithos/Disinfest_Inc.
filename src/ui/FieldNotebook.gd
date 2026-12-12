extends PanelContainer
## One visit's receipts and spoken clues. Only replay text already displayed by
## the game, never a blueprint, an unseen objective, or a puzzle solution.
const INK := Color("#e8e5d9")
const NOTE := Color("#aab5b0")
const GOLD := Color("#dec694")
const ICE := Color("#afcfbe")
const MAX_ENTRIES := 24
const KEEP_DIALOGUES := 6

var entries: Array[Dictionary] = []
var supplies: RichTextLabel
var journal: RichTextLabel
var _floor_stamp: Label
var _index: Label

func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER)
	offset_left = -426
	offset_right = 426
	offset_top = -259
	offset_bottom = 259
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("161c1cfb")
	paper.border_color = Color("#82796a")
	paper.set_border_width_all(1)
	paper.border_width_top = 3
	paper.content_margin_left = 24
	paper.content_margin_right = 24
	paper.content_margin_top = 20
	paper.content_margin_bottom = 16
	paper.shadow_color = Color(0,0,0,.23)
	paper.shadow_size = 18
	add_theme_stylebox_override("panel", paper)
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 14)
	add_child(block)
	var top := HBoxContainer.new()
	block.add_child(top)
	top.add_child(_caption("夜班调查簿", 21, INK))
	_floor_stamp = _caption("", 14, GOLD)
	_floor_stamp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_floor_stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_floor_stamp)
	block.add_child(_rule())
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 22)
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	block.add_child(spread)
	supplies = _column(spread, "随身物品", GOLD)
	var divider := _rule()
	divider.custom_minimum_size = Vector2(1,0)
	spread.add_child(divider)
	journal = _column(spread, "本层记录", ICE)
	block.add_child(_rule())
	var foot := HBoxContainer.new()
	block.add_child(foot)
	_index = _caption("", 12, NOTE)
	_index.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_index)
	foot.add_child(_caption("滚轮翻阅     I / Tab / Esc  合上", 13, GOLD))

func _column(parent: Control, title: String, accent: Color) -> RichTextLabel:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.custom_minimum_size.x = 344
	parent.add_child(column)
	column.add_child(_caption(title, 16, accent))
	var page := RichTextLabel.new()
	page.scroll_active = true
	page.scroll_following = false
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_theme_color_override("default_color", INK)
	page.add_theme_font_size_override("normal_font_size", 14)
	page.add_theme_constant_override("line_separation", 3)
	page.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	column.add_child(page)
	return page

static func _caption(txt: String, pts: int, ink: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", pts)
	label.add_theme_color_override("font_color", ink)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = txt
	return label

static func _rule() -> ColorRect:
	var rule := ColorRect.new()
	rule.color = Color("#3c4441")
	rule.custom_minimum_size.y = 1
	return rule

func begin_visit(stamp: String) -> void:
	_floor_stamp.text = stamp
	entries.clear()

func record(speaker: String, text: String, receipt: bool = false) -> void:
	if text.strip_edges().is_empty():
		return
	if not entries.is_empty() and entries[0].speaker == speaker and entries[0].text == text:
		return
	entries.push_front({"speaker": speaker, "text": text, "receipt": receipt})
	if entries.size() > MAX_ENTRIES:
		# A string of pickups must not evict the only memo the player read.
		var dialogues := 0
		var remove := entries.size() - 1
		for i in entries.size():
			if not entries[i].receipt:
				dialogues += 1
				if dialogues <= KEEP_DIALOGUES:
					continue
			remove = i
		entries.remove_at(remove)
	if visible:
		_refresh_journal()

func _refresh_journal() -> void:
	journal.clear()
	_index.text = "本次到访   %02d / %02d   ·   离层清空" % [entries.size(), MAX_ENTRIES]
	if entries.is_empty():
		_line(journal, "等待记录", NOTE, 15)
		journal.add_text("读过的终端、听过的广播和操作回执会留在这里。离开本层后清空。")
	var previous_receipt := false
	for entry in entries:
		var grouped: bool = entry.receipt and previous_receipt
		if not grouped:
			if previous_receipt:
				journal.newline()
			_line(journal, entry.speaker, NOTE if entry.receipt else ICE, 13)
		journal.add_text(entry.text + ("\n" if entry.receipt else "\n\n"))
		previous_receipt = entry.receipt
	journal.scroll_to_line(0)

func read_inventory(summary: Array[String], items: Array) -> void:
	if not visible:
		return
	supplies.clear()
	for line in summary:
		_line(supplies, line, NOTE, 13)
	supplies.newline()
	for item in items:
		_line(supplies, "%s  ×%d" % [str(item.name), int(item.count)], GOLD, 14)
		if not str(item.get("desc", "")).is_empty():
			_line(supplies, item.desc, INK, 14)
		supplies.newline()
	supplies.scroll_to_line(0)
	_refresh_journal()

static func _line(page: RichTextLabel, text: String, ink: Color, pts: int) -> void:
	page.push_color(ink)
	page.push_font_size(pts)
	page.add_text(text)
	page.pop()
	page.pop()
	page.newline()
