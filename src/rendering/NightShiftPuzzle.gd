extends RefCounted
## A small, deterministic, optional investigation. No geometry or game state here.
## An opened case is a permutation, a set of pipe masks, or three residues.
## Checks run against what is printed on the instrument, not a secret passcode.

const CASES := ["白鸽", "薄荷", "灯塔", "蝉鸣", "潮汐"]
const WEST := 8
const EAST := 2
const PORTS := [1, 2, 4, 8] # up, right, down, left
const WIDTH := 4
const CELL_COUNT := 12
# Each descriptor is [predicate, first position, second position]. The five
# letter tabs are shuffled into those positions using a dedicated seed. The
# test exhausts all 120 arrangements, including each clue removed in turn.
const RULE_BOOK := [
	[[0,2,4], [4,0,1], [5,3,3], [2,1,2]],
	[[4,1,2], [2,2,3], [0,0,4], [7,0,3]],
	[[4,2,3], [0,0,3], [7,1,4], [2,3,4]],
	[[1,0,2], [4,3,4], [0,1,4], [5,2,2]],
	[[7,0,3], [2,3,4], [4,0,1], [1,0,2]],
	[[3,1,4], [0,3,4], [1,0,2], [5,3,3], [4,0,1]],
	[[0,1,4], [0,0,2], [4,2,3], [1,0,2], [3,2,4]],
	[[0,1,2], [1,2,4], [2,0,1], [0,3,4], [6,0,0]],
	[[6,0,0], [6,4,4], [0,1,2], [1,2,4], [2,3,4]],
	[[0,1,2], [3,1,3], [5,2,2], [7,1,4], [0,0,1]],
]
const HEADINGS := {"ARCHIVE": "寄往昨天", "MAINTENANCE": "第十三间通风口", "SURREAL": "迟到的影子"}
const SUBTITLES := {"ARCHIVE": "DISPATCH  /  CARBON COPY", "MAINTENANCE": "NIGHT DUCT  /  RETURN AIR", "SURREAL": "OPTICAL  /  DOUBLE IMAGE"}
const STAMPS := {"ARCHIVE": "投递完成。签收时间比寄出早了一天。", "MAINTENANCE": "风从第十三间吹回来。图纸上只有十二间。", "SURREAL": "虚像收束。镜中有人比你慢了一秒。"}
var theme: String
var serial: String
var clues: Array = []
var initial: Array = []
var values: Array = []
var marks: Array = []
var coupling := 1
var selected := -1
var edits := 0
var hints := 0
var attempts := 0
var done := false
var history: Array = []
var feedback := ""
var problem := -1

func setup(code: String, floor_seed: int, floor_number: int, version: String) -> void:
	theme = code
	var rng := SeedRNG.new(floor_seed, floor_number, version, 160997)
	# Do not disclose the true floor when a plaque is lying to the player.
	serial = "CASE    /    %04d" % rng.randi_range(1, 9999)
	match theme:
		"ARCHIVE": _file_order(rng)
		"MAINTENANCE": _vent_layout(rng)
		"SURREAL": _optical_array(rng)
	initial = values.duplicate()

func _file_order(rng: SeedRNG) -> void:
	var arrival := [0, 1, 2, 3, 4]
	rng.shuffle(arrival)
	var rules: Array = rng.pick(RULE_BOOK)
	for rule in rules:
		clues.append([rule[0], arrival[rule[1]], arrival[rule[2]]])
	rng.shuffle(clues)
	# A single obvious transposition should never solve the initial filing.
	values = arrival.duplicate()
	for i in 64:
		rng.shuffle(values)
		var misplaced := 0
		for k in 5:
			if arrival[k] != values[k]:
				misplaced += 1
		if misplaced >= 4 and broken_rules(values).size() >= 2:
			return
	values = arrival.slice(1) + arrival.slice(0, 1)

func clue_text(i: int) -> String:
	var rule: Array = clues[i]
	var a: String = CASES[rule[1]]
	var b: String = CASES[rule[2]]
	match rule[0]:
		0: return "%s 比 %s 先到" % [a, b]
		1: return "%s 与 %s 隔一份" % [a, b]
		2: return "%s 和 %s 相邻" % [a, b]
		3: return "%s 和 %s 不相邻" % [a, b]
		4: return "%s 紧跟在 %s 后" % [b, a]
		5: return "%s 不在首尾" % a
		6: return "%s 在首位或末位" % a
		_: return "%s 与 %s 隔两份" % [a, b]

func broken_rules(order: Array) -> Array:
	var errors := []
	for k in clues.size():
		var c: Array = clues[k]
		var a := order.find(c[1])
		var b := order.find(c[2])
		var gap := absi(a - b)
		var passes := [a < b, gap == 2, gap == 1, gap > 1, b == a + 1,
			a > 0 and a < 4, a == 0 or a == 4, gap == 3]
		if not passes[c[0]]:
			errors.append(k)
	return errors

static func neighbor(cell: int, edge: int) -> int:
	match edge:
		0: return cell - WIDTH if cell >= WIDTH else -1
		1: return cell + 1 if cell % WIDTH < WIDTH - 1 else -1
		2: return cell + WIDTH if cell < CELL_COUNT - WIDTH else -1
		_: return cell - 1 if cell % WIDTH > 0 else -1

static func spin(tile: int, delta: int) -> int:
	var turn := posmod(delta, 4)
	return ((tile << turn) | (tile >> (4 - turn))) & 15

static func external(cell: int, edge: int) -> bool:
	return (cell == 0 and edge == 3) or (cell == CELL_COUNT - 1 and edge == 1)

static func air_map(tiles: Array) -> Dictionary:
	# Board and validator both follow the physical inlet and matching edges.
	var reached := {}
	var queue := []
	if int(tiles[0]) & WEST:
		reached[0] = true
		queue.append(0)
	var head := 0
	while head < queue.size():
		var here: int = queue[head]
		head += 1
		for edge in 4:
			var next := neighbor(here, edge)
			if next < 0 or reached.has(next):
				continue
			if (int(tiles[here]) & PORTS[edge]) and (int(tiles[next]) & PORTS[(edge+2)%4]):
				queue.append(next)
				reached[next] = true
	return reached

static func broken_ports(tiles: Array) -> Array:
	var errors := []
	for index in tiles.size():
		for edge in 4:
			var next := neighbor(index, edge)
			var open := bool(int(tiles[index]) & PORTS[edge])
			var needed := external(index, edge) if next < 0 else bool(int(tiles[next]) & PORTS[(edge+2)%4])
			if open != needed and (next < 0 or open):
				errors.append([index, edge])
	return errors

# Independent of the game controls; stop after finding a second solution.
static func ducts_count(tiles: Array, prefix: Array, limit: int = 2) -> int:
	var index := prefix.size()
	if index == CELL_COUNT:
		return int(air_map(prefix).size() == CELL_COUNT)
	var count := 0
	var candidates := {}
	for angle in 4:
		var tile := spin(tiles[index], angle)
		if candidates.has(tile):
			continue
		candidates[tile] = true
		var allowed := true
		for edge in 4:
			var next := neighbor(index, edge)
			if next >= index:
				continue
			var needed := external(index, edge) if next < 0 else bool(int(prefix[next]) & PORTS[(edge+2)%4])
			if bool(tile & PORTS[edge]) != needed:
				allowed = false
				break
		if not allowed:
			continue
		prefix.append(tile)
		count += ducts_count(tiles, prefix, limit - count)
		prefix.pop_back()
		if count >= limit:
			return count
	return count

func _vent_layout(rng: SeedRNG) -> void:
	# Spanning tree plus one inlet/outlet, independent of PCG and encounter RNG.
	for attempt in 12:
		values = []
		values.resize(CELL_COUNT)
		values.fill(0)
		values[0] = WEST
		values[CELL_COUNT - 1] = EAST
		var connected := [0]
		while connected.size() < CELL_COUNT:
			var perimeter := []
			for cell in connected:
				for edge in 4:
					var other := neighbor(cell, edge)
					if other >= 0 and not connected.has(other):
						perimeter.append([cell, edge, other])
			var pair: Array = rng.pick(perimeter)
			values[pair[0]] |= PORTS[pair[1]]
			values[pair[2]] |= PORTS[(pair[1]+2)%4]
			connected.append(pair[2])
		if ducts_count(values, []) == 1:
			break
		# A snake is unique by induction from the only permitted western port.
		if attempt == 11:
			values = [10,10,10,12, 6,10,10,9, 3,10,10,10]
	for k in values.size():
		# Turn the majority of active tiles away from their solved orientation.
		values[k] = spin(values[k], rng.randi_range(1, 3)) if values[k] != 15 else 15
	if broken_ports(values).is_empty():
		values[0] = spin(values[0], 1)

func _optical_array(rng: SeedRNG) -> void:
	# Three linked pentagons. The update matrix I + k*cycle has determinant
	# 1+k^3, a unit modulo 5 for both 1 and 2. Thus exactly one net turn
	# vector solves any display; moves commute and every error is reversible.
	coupling = rng.randi_range(1, 2)
	for i in 3:
		marks.append(rng.randi_range(0, 4))
	values = marks.duplicate()
	var offsets := [rng.pick([-2, 2]), rng.pick([-2, 2]), rng.pick([-2, -1, 1, 2])]
	rng.shuffle(offsets)
	for i in 3:
		rotate_mirrors(values, i, offsets[i], coupling)

static func rotate_mirrors(state: Array, i: int, delta: int, factor: int) -> void:
	state[i] = posmod(state[i] + delta, 5)
	var echo := (i + 1) % 3
	state[echo] = posmod(state[echo] + delta * factor, 5)

func change(index: int, delta := 1) -> void:
	if done or index < 0 or index >= values.size():
		return
	problem = -1
	feedback = ""
	if theme == "ARCHIVE":
		if selected == -1:
			selected = index
			return
		if selected == index:
			selected = -1
			return
	var old := values.duplicate()
	match theme:
		"ARCHIVE":
			values[index] = old[selected]
			values[selected] = old[index]
			selected = -1
		"MAINTENANCE":
			values[index] = spin(values[index], delta)
			if old[index] == values[index]:
				feedback = "十字风口固定，无需转动。"
				return
		"SURREAL": rotate_mirrors(values, index, delta, coupling)
	if history.size() >= 64:
		history.pop_front()
	history.append(old)
	edits += 1

func undo() -> void:
	if done:
		return
	if selected >= 0:
		selected = -1
	elif not history.is_empty():
		values = history.pop_back()
		edits = maxi(0, edits - 1)
	problem = -1
	feedback = ""

func reset() -> void:
	if done:
		return
	values = initial.duplicate()
	history.clear()
	edits = 0
	problem = -1
	selected = -1
	feedback = "已还原到接班时的状态。"

func check_submission() -> bool:
	if done:
		return false
	attempts += 1
	problem = -1
	selected = -1
	match theme:
		"ARCHIVE":
			var errors := broken_rules(values)
			if not errors.is_empty():
				problem = errors[0]
				feedback = "退件：还有 %d 条记录不符。" % errors.size()
				return false
		"MAINTENANCE":
			var errors := broken_ports(values)
			if not errors.is_empty():
				problem = errors[0][0]
				feedback = "试风失败：检查接缝和边缘。"
				return false
			if air_map(values).size() != CELL_COUNT:
				feedback = "仍有房间收不到风。"
				return false
		"SURREAL":
			if values != marks:
				problem = 0
				while values[problem] == marks[problem]:
					problem += 1
				feedback = "还有重影，检查刻痕和光点。"
				return false
	done = true
	feedback = STAMPS[theme]
	return true

func hint() -> String:
	if hints == 0:
		return ""
	match theme:
		"ARCHIVE":
			if hints == 2:
				return "退件后会标出一条尚不符合的记录。再按 H 收起。"
			for clause in clues:
				match clause[0]:
					4: return "把写着「紧跟」的两份当成一个整体，顺序不能颠倒。"
					6: return "首尾只有两个位置。先假设放在最早，看看会不会矛盾。"
					1: return "「隔一份」表示相差两格。试着先假设其中一份在正中。"
					7: return "「隔两份」表示相差三格。两份都不能在正中间。"
			return "将相邻的两份放在一起，再检查能否满足先后关系。"
		"MAINTENANCE":
			return "先查四角；封闭边缘不能有开口。" if hints == 1 else "不通的接头会显示斜杠，试着从进风口往回推。"
		_:
			return "怎样只改变一面镜子？先转 A，再逆转 B 抵消它的偏移。" if hints == 1 else "顺转 A 一格、逆转 B %d 格、顺转 C %d 格，只改变 A。换一面起手也一样。" % [coupling, posmod(coupling*coupling,5)]
