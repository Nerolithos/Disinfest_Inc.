extends Control
## Local, keyboard/mouse-operable night-shift terminal. Game input and time
## stay isolated until dismissal, including while the assignment is complete.
signal submitted
signal dismissed
const Typography := preload("res://src/ui/ShiftTypography.gd")
const Board := preload("res://src/rendering/NightShiftPuzzle.gd")
const PAGE := Vector2(1080, 664)
const FG := Color("#e1e1d4")
const DIM := Color("#a5ada8")
const INK := Color("#151d20")
const PAPER := Color("#ccbea1")
const VOID := Color("#101619")
const ERROR := Color("#ed9e75")
const GRID := Color("#485351")
const TRACK := Color("#233032")
const PAPER_SHADE := Color("#3f463f")
const TINTS := {"ARCHIVE":Color("#dfbe85"), "MAINTENANCE":Color("#9fcfc2"), "SURREAL":Color("#bdbae2")}
const LABELS := ["Z  撤销", "R  复原", "H  提示", "Enter  核验", "Esc  收起"]
const FOOT := [Rect2(40,579,151,50), Rect2(203,579,151,50), Rect2(366,579,151,50), Rect2(686,579,190,50), Rect2(888,579,152,50)]
var board: Board
var cursor := 0
var accent: Color
var _mouse_mode: Input.MouseMode
var _over := -1
var _closed := false
var _sfx: AudioStreamPlayer
var _face := Typography.ui_font()
var _previous: Array = []
var _turn := 0
var _moving := 0
var _phase := 0.0
var _sweep := 0.0
var _tap := preload("res://assets/audio/sfx/ui_click.wav")
var _bell := preload("res://assets/audio/sfx/intercom_chime.wav")

func setup(model: Board, station: int) -> void:
	board = model
	accent = TINTS[board.theme]
	cursor = clampi(station,0,board.values.size()-1)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_to_group("night_shift_console")
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	AudioManager.set_music_ducked(true)
	_sfx = AudioStreamPlayer.new()
	add_child(_sfx)
	_tone(1.18)

func _tone(pitch: float, solved := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_sfx.stream = _bell if solved else _tap
	_sfx.volume_db = -14.5 if solved else -18.5
	_sfx.pitch_scale = pitch
	_sfx.play()

func _exit_tree() -> void:
	_restore_world()

func _restore_world() -> void:
	if _closed:
		return
	_closed = true
	set_process_input(false)
	remove_from_group("night_shift_console")
	Input.mouse_mode = _mouse_mode
	_sfx.stop()
	_sfx.stream = null
	var main := get_tree().current_scene
	if is_instance_valid(main) and main.has_method("_sync_pause_state"):
		main.call("_sync_pause_state")
	else:
		get_tree().paused = false
		AudioManager.set_music_ducked(false)

func close() -> void:
	_restore_world()
	dismissed.emit()

func _origin() -> Vector2:
	return ((size - PAGE) * 0.5).round()

func _cell(i: int) -> Rect2:
	match board.theme:
		"ARCHIVE": return Rect2(401 + i * 128,212,111,196)
		"MAINTENANCE": return Rect2(498 + (i % 4) * 110,142 + floori(i/4.0) * 110,106,106)
		_: return Rect2(410 + i * 214,191,196,238)

func _input(event: InputEvent) -> void:
	if _closed:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode if event.keycode else event.physical_keycode
		if key == KEY_ESCAPE or key == KEY_E:
			close()
			return
		if board.done:
			if key in [KEY_ENTER,KEY_KP_ENTER]:
				close()
			return
		match key:
			KEY_R: _action(1)
			KEY_H: _action(2)
			KEY_Z, KEY_BACKSPACE: _action(0)
			KEY_ENTER, KEY_KP_ENTER: _action(3)
			KEY_LEFT, KEY_A: _move(-1)
			KEY_RIGHT, KEY_D: _move(1)
			KEY_UP, KEY_W: _move(-4 if board.theme == "MAINTENANCE" else -1)
			KEY_DOWN, KEY_S: _move(4 if board.theme == "MAINTENANCE" else 1)
			KEY_SPACE: _change(-1 if event.shift_pressed else 1)
			KEY_Q: _change(-1)
		queue_redraw()
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		var at := make_canvas_position_local(event.position) - _origin()
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]
		var previous := _over
		_over = -1
		for i in FOOT.size():
			if FOOT[i].has_point(at):
				_over = i
				if click:
					_action(i)
				break
		if not board.done:
			for i in board.values.size():
				if _cell(i).has_point(at):
					if i != cursor:
						cursor = i
						queue_redraw()
					if click:
						_change(-1 if event.button_index == MOUSE_BUTTON_RIGHT else 1)
					break
		if previous != _over and not _closed:
			queue_redraw()

func _move(step: int) -> void:
	cursor = posmod(cursor + step, board.values.size())
	_over = -1

# These short visual gestures never gate input; even rapid edits are applied
# to the model immediately and never queue behind a tween or a world pause.
func _process(delta: float) -> void:
	_phase = maxf(0.0,_phase - delta / (.21 if board.theme == "ARCHIVE" else .16))
	_sweep = smoothstep(0.0, 1.0, _phase)
	if _phase <= 0.0:
		set_process(false)
	queue_redraw()

func _change(delta: int) -> void:
	var before := board.values.duplicate()
	board.change(cursor,delta)
	if before != board.values:
		_previous = before
		_moving = cursor
		_turn = delta
		_phase = 1.0
		_sweep = 1.0
		set_process(true)
	_tone(.93 + .045 * (cursor % 4))
	queue_redraw()

func _action(i: int) -> void:
	if i == 4 or (board.done and i == 3):
		close()
		return
	if board.done:
		return
	if i != 2:
		_sweep = 0.0
		set_process(false)
	match i:
		0: board.undo()
		1: board.reset()
		2: board.hints = (board.hints + 1) % 3
		3:
			if board.check_submission():
				submitted.emit()
	_tone(.82 if i == 3 else 1.03,board.done)
	queue_redraw()

func _text(at: Vector2, txt: String, px := 19, color := FG, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_face,at,txt,align,width,px,color)

func _mid(at: Vector2, txt: String, px := 19, color := FG) -> void:
	var ext := _face.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,px)
	_text((at - Vector2(ext.x*.5, -px*.33)).round(),txt,px,color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.018,0.026,0.033,.78))
	draw_set_transform(_origin())
	draw_rect(Rect2(-7,-7,1094,678), Color(0.01,0.014,0.016,.66))
	draw_rect(Rect2(Vector2.ZERO,PAGE),INK)
	draw_rect(Rect2(Vector2.ZERO,PAGE),GRID,false,1.0)
	draw_rect(Rect2(0,0,8,664),accent)
	_text(Vector2(40,43),Board.SUBTITLES[board.theme],16,accent)
	_text(Vector2(40,88),Board.HEADINGS[board.theme],32)
	_text(Vector2(718,47),board.serial,18,DIM,322,HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(560,86),"已核验  /  镇定恢复" if board.done else "附加委托   /   收起后可在本层继续",17,accent,480,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(40,112),Vector2(1040,112),GRID)
	draw_line(Vector2(370,138),Vector2(370,471),GRID)
	match board.theme:
		"ARCHIVE": _files()
		"MAINTENANCE": _airflow()
		"SURREAL": _optics()
	draw_line(Vector2(40,493),Vector2(1040,493),GRID)
	if board.done:
		_text(Vector2(40,536),board.feedback,23,accent)
	else:
		_text(Vector2(40,523),board.feedback if not board.feedback.is_empty() else "已调整  %02d    /    方向键选择，空格操作" % board.edits,18,ERROR if board.problem >= 0 else FG)
		_text(Vector2(40,555),board.hint() if board.hints != 0 else "需要线索时按 H。提示不影响奖励。",17,accent if board.hints != 0 else DIM)
	for k in FOOT.size():
		if board.done and k < 3:
			continue
		var box: Rect2 = FOOT[k]
		var lit := _over == k or k == 3
		draw_rect(box,accent if lit else TRACK)
		draw_rect(box,accent if lit else GRID,false,1.0)
		var word: String = LABELS[k]
		if k == 2 and board.hints > 0:
			word = "H  提示 %d/2" % board.hints
		if k == 3 and board.done:
			word = "Enter  离开"
		_mid(box.get_center(),word,18,INK if lit else FG)

func _files() -> void:
	_text(Vector2(40,157),"交接簿  /  从早到晚",19,accent)
	for i in board.clues.size():
		var y := 211.0+float(i)*51.0
		var marked := board.hints == 2 and board.problem == i
		if marked:
			draw_rect(Rect2(33,y-29,318,41),ERROR,false,1.4)
		_text(Vector2(40,y),"%02d" % (i+1),15,DIM)
		_text(Vector2(83,y),board.clue_text(i),19,ERROR if marked else FG)
	_text(Vector2(401,158),"滞留件   /   选择两份相互交换",18,DIM)
	for i in 5:
		var r := _cell(i)
		var pos_x := r.get_center().x
		var chosen := i == board.selected
		var active := i == cursor and not board.done
		if chosen:
			r.position.y -= 12.0
		var case_id: int = board.values[i]
		if _sweep > 0.0:
			var old := _previous.find(case_id)
			if old != i:
				r.position.x = lerpf(r.position.x,_cell(old).position.x,_sweep)
				r.position.y += (26.0 if old < i else -26.0) * sin(_sweep*PI)
		var sheet := PAPER.lightened(.10) if chosen else PAPER.darkened(.028*float(case_id))
		var c := r.get_center()
		draw_rect(Rect2(r.position+Vector2(4,5),r.size),VOID)
		draw_rect(r,sheet)
		draw_rect(Rect2(r.position+Vector2(0,-12),Vector2(55,13)),sheet)
		draw_circle(r.position+Vector2(13,4),3.7,PAPER_SHADE)
		draw_circle(r.position+Vector2(26,4),3.7,PAPER_SHADE)
		_mid(c-Vector2(0,53),"B / %02d" % (12+case_id*7),17,PAPER_SHADE)
		_mid(c-Vector2(0,6),Board.CASES[case_id],24,INK)
		for bar in 10:
			draw_rect(Rect2(c.x-36+bar*7,c.y+47,2+posmod((case_id+1)*bar,4),17),PAPER_SHADE)
		if active or chosen:
			draw_rect(r.grow(5),FG if active else accent,false,2.0)
		_mid(Vector2(pos_x,448),"已选" if chosen else "%02d" % (i+1),18,accent if active or chosen else DIM)

func _airflow() -> void:
	_text(Vector2(40,157),"值班记录  /  通风复核",19,accent)
	_text(Vector2(40,209),"风从左上送入，右下排出。")
	_text(Vector2(40,246),"十二间都要通风，不可漏风。")
	_text(Vector2(40,307),"左击顺转，右击或 Q 逆转。",18,DIM)
	_text(Vector2(40,342),"实心圆点表示已有风通过。",18,DIM)
	var reached := Board.air_map(board.values)
	_text(Vector2(40,421),"%02d / 12" % reached.size(),33,accent)
	_text(Vector2(40,453),"通风房间",17,DIM)
	for i in Board.CELL_COUNT:
		var box := _cell(i)
		var c := box.get_center()
		var lit := reached.has(i)
		var tint := accent if lit else DIM
		draw_rect(box,TRACK if lit else VOID)
		draw_rect(box,FG if cursor == i and not board.done else GRID,false,2 if cursor == i else 1)
		for edge in 4:
			if int(board.values[i]) & Board.PORTS[edge]:
				var offset := _turn * _sweep if i == _moving else 0.0
				var d := Vector2.UP.rotated((float(edge)-offset)*PI*.5)
				draw_line(c,c+d*55.0,tint,8.0,true)
		draw_circle(c,13,INK,true,-1,true)
		draw_circle(c,10,tint,lit,-1.0 if lit else 2.0,true)
	_mid(Vector2(447,195),"进风 >",17,accent)
	_mid(Vector2(982,415),"> 排风",17,accent)
	if board.hints == 2 and _sweep == 0.0:
		for fault in Board.broken_ports(board.values):
			var c := _cell(fault[0]).get_center()+Vector2.UP.rotated(float(fault[1])*PI*.5)*40.0
			draw_line(c+Vector2(-6,7),c+Vector2(6,-7),ERROR,3.0,true)

func _optics() -> void:
	_text(Vector2(40,157),"目击记录  /  三重曝光",19,accent)
	_text(Vector2(40,209),"让光点进入各自的空心刻痕。")
	_text(Vector2(40,247),"每面镜子只有五个位置。")
	_text(Vector2(40,309),"转一格，下一面也转 %d 格。" % board.coupling,18,DIM)
	_text(Vector2(40,344),"左击顺转，右击逆转。",18,DIM)
	_text(Vector2(40,422),"A    >    B    >    C    >    A",22,accent)
	_text(Vector2(40,454),"回声方向   /   Q 逆转",17,DIM)
	_text(Vector2(410,159),"五刻镜盘   /   先观察联动，再校准",18,DIM)
	for i in 3:
		var r := _cell(i)
		var c := r.get_center()+Vector2(0,-9)
		var active := i == cursor and not board.done
		draw_rect(r,TRACK if active else VOID)
		if active:
			draw_rect(r,accent,false,2)
		draw_arc(c,72,0,TAU,64,GRID,2,true)
		draw_arc(c,58,0,TAU,64,GRID,1,true)
		for k in 5:
			var normal := Vector2.UP.rotated(float(k)*TAU/5.0)
			var p := c+normal*66.0
			draw_line(c+normal*47.0,p,GRID,1.6,true)
			if k == board.marks[i]:
				draw_circle(p,13,FG,false,2.4,true)
			else:
				draw_circle(p,3,DIM,true,-1,true)
		var offset := 0.0
		if i == _moving:
			offset = _turn * _sweep
		elif i == (_moving + 1) % 3:
			offset = _turn * board.coupling * _sweep
		var ray := Vector2.UP.rotated((float(board.values[i]) - offset)*TAU/5.0)
		draw_line(c,c+ray*66.0,accent,3,true)
		draw_circle(c+ray*66.0,7.5,accent,true,-1,true)
		draw_circle(c,11,accent,true,-1,true)
		draw_circle(c,6,INK,true,-1,true)
		_mid(c+Vector2(0,99),["A","B","C"][i]+("   /   合" if board.marks[i] == board.values[i] else "   /   偏"),17,accent if active else DIM)
