extends SceneTree
const Puzzle := preload("res://src/rendering/NightShiftPuzzle.gd")
var checked := 0
var failed := 0
var orderings: Array = []

func expect(ok: bool, reason: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		if failed < 12:
			push_error(reason)

func enumerate_orders(path: Array) -> void:
	if path.size() == 5:
		orderings.append(path.duplicate())
		return
	for k in 5:
		if not path.has(k):
			path.append(k)
			enumerate_orders(path)
			path.pop_back()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# No audio needed in this pure property sweep; release the autoloaded
	# music stream so --fixed-fps shutdown doesn't report a live mixer.
	for player in root.get_node("AudioManager").find_children("*","AudioStreamPlayer",true,false):
		player.stop()
		player.stream = null
	enumerate_orders([])
	for rules in Puzzle.RULE_BOOK:
		var required := []
		required.resize(rules.size())
		required.fill(false)
		var valid := 0
		var file := Puzzle.new()
		file.theme = "ARCHIVE"
		file.clues = rules
		for order in orderings:
			var mistakes: Array = file.broken_rules(order)
			if mistakes.is_empty():
				valid += 1
			elif mistakes.size() == 1:
				required[mistakes[0]] = true
		expect(valid == 1 and not required.has(false), "Each packet is unique and every clue is necessary")
	var variants := {}
	var minimum_taps := 100
	var fewest_links := 100
	for code in ["ARCHIVE", "MAINTENANCE", "SURREAL"]:
		var different := {}
		for i in 256:
			var puzzle := Puzzle.new()
			var replica := Puzzle.new()
			for p in [puzzle, replica]:
				p.setup(code, SeedRNG.compute_floor_seed(50721 + i, i % 23 + 1), i % 23 + 1, "1.0.0")
			different[str([puzzle.clues,puzzle.initial,puzzle.marks])] = true
			expect(puzzle.initial == replica.initial and puzzle.clues == replica.clues and puzzle.marks == replica.marks and puzzle.coupling == replica.coupling, "Fixed seed replays exactly")
			expect(not puzzle.check_submission() and not puzzle.done, "No free solved board")
			var solutions := 0
			match code:
				"ARCHIVE":
					for option in orderings:
						if puzzle.broken_rules(option).is_empty():
							solutions += 1
				"MAINTENANCE":
					solutions = Puzzle.ducts_count(puzzle.values, [])
					fewest_links = mini(fewest_links, Puzzle.broken_ports(puzzle.initial).size())
				"SURREAL":
					for a in range(-2, 3):
						for b in range(-2, 3):
							for c in range(-2, 3):
								var panes := puzzle.initial.duplicate()
								for j in 3:
									Puzzle.rotate_mirrors(panes, j, [a,b,c][j], puzzle.coupling)
								if panes == puzzle.marks:
									solutions += 1
									minimum_taps = mini(minimum_taps, absi(a)+absi(b)+absi(c))
			puzzle.hints = 1
			var first := puzzle.hint()
			puzzle.hints = 2
			expect(not first.is_empty() and first != puzzle.hint() and puzzle.values == puzzle.initial and puzzle.edits == 0, "Hints teach without editing the puzzle")
			expect(solutions == 1, "%s seed %d gives exactly one valid final configuration" % [code,i])
			puzzle.change(0)
			if code == "ARCHIVE":
				puzzle.change(1)
			puzzle.undo()
			expect(puzzle.initial == puzzle.values, "Undo is safe")
			for k in 8:
				puzzle.change(k%puzzle.values.size())
			puzzle.reset()
			expect(puzzle.values == puzzle.initial and puzzle.selected == -1 and not puzzle.done, "Reset is reversible")
		expect(different.size() > 30, "Templates vary")
		variants[code] = different.size()
	expect(minimum_taps >= 5, "Mirror board not trivial in either direction")
	expect(fewest_links >= 3, "Air board not solved by a lucky corner adjustment")
	for i in 8:
		if DisplayServer.get_name() == "headless":
			OS.delay_msec(8)
		await process_frame
	print("NIGHT SHIFT LOGIC %d/%d; packet counts %s, shortest mirror path %d, least unmatched ducts %d" % [checked - failed,checked,variants,minimum_taps,fewest_links])
	quit(1 if failed else 0)
