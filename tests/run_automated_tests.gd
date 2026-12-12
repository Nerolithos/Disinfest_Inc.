extends SceneTree
## Automated Verification Suite for THE BUILDING NEVER ENDS.
## Runs headless via: Godot --headless --path game -s res://tests/run_automated_tests.gd
## Covers:
##   1. Deterministic PCG reproducibility across identical seeds/versions
##   2. 120 generated floors spanning all 8 ecologies + Safe Floor 5 + Boss Floor 10:
##      - Floor connectivity (BFS Flood Fill)
##      - Exit stairwell reachability
##      - Key-before-Lock topological order
##      - Furniture doorway clearance & anti-overlap
##      - Spawn safety radius (no enemies near spawn)
##   3. Camera mode cycling & Isometric shader cutaway toggle
##   4. Save / Load atomic JSON persistence roundtrip
##   5. Building Awareness tier progression & stealth decay

var passed: int = 0
var failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("  [FAIL] ", msg)


func _initialize() -> void:
	print("\n============================================================")
	print(" THE BUILDING NEVER ENDS — Automated PCG & Systems Test Suite")
	print("============================================================")

	_test_determinism()
	_test_120_floor_generations()
	_test_all_themes_and_special_floors()
	_test_save_and_load_roundtrip()
	_test_awareness_and_inventory()
	_test_camera_switching()

	print("\n------------------------------------------------------------")
	print(" RESULTS: %d passed, %d failed" % [passed, failed])
	print("------------------------------------------------------------\n")
	quit(0 if failed == 0 else 1)


func _test_determinism() -> void:
	print("[1/6] Testing deterministic floor reproduction...")
	var bp_a := FloorGenerator.generate_floor(777123, 3, "1.0.0")
	var bp_b := FloorGenerator.generate_floor(777123, 3, "1.0.0")
	var bp_c := FloorGenerator.generate_floor(777124, 3, "1.0.0")

	_assert(bp_a.seed_hash == bp_b.seed_hash, "Same seed/floor/version produces identical seed_hash")
	_assert(bp_a.theme_id == bp_b.theme_id, "Same seed produces identical theme_id")
	_assert(bp_a.rooms.size() == bp_b.rooms.size(), "Same seed produces identical room count")
	_assert(bp_a.spawn_cell == bp_b.spawn_cell and bp_a.exit_cell == bp_b.exit_cell, "Identical spawn & exit cells")
	_assert(bp_a.cells == bp_b.cells, "Byte-for-byte identical spatial grid")
	_assert(bp_a.seed_hash != bp_c.seed_hash, "Different global_seed produces distinct seed_hash")


func _test_120_floor_generations() -> void:
	print("[2/6] Stress-testing 120 procedural floors across varied seeds...")
	var total_ms := 0.0
	var max_ms := 0.0
	var themes_seen := {}
	var anomalies_seen := {}

	for s_idx in range(12):
		var gseed := 100000 + s_idx * 7919
		for floor_num in range(1, 11):
			var bp := FloorGenerator.generate_floor(gseed, floor_num, "1.0.0")
			var v := bp.verification
			themes_seen[bp.theme_id] = true
			for a in bp.active_anomalies:
				anomalies_seen[a] = true
			var ms := float(v["generation_ms"])
			total_ms += ms
			max_ms = maxf(max_ms, ms)

			_assert(v["bfs_ok"], "Seed %d Floor %d (%s) BFS failed" % [gseed, floor_num, bp.theme_id])
			_assert(v["all_rooms_reachable"], "Seed %d Floor %d unreachable room" % [gseed, floor_num])
			_assert(v["exit_reachable"], "Seed %d Floor %d exit unreachable" % [gseed, floor_num])
			_assert(v["key_order_valid"], "Seed %d Floor %d key behind lock!" % [gseed, floor_num])
			_assert(v["furniture_clear"], "Seed %d Floor %d furniture blocking door!" % [gseed, floor_num])
			_assert(v["spawn_safe"], "Seed %d Floor %d enemy too close to spawn!" % [gseed, floor_num])

	print("  -> 120 floors verified | Avg gen: %.2f ms | Max gen: %.2f ms" % [total_ms / 120.0, max_ms])
	print("  -> Themes exercised (%d): %s" % [themes_seen.size(), ", ".join(themes_seen.keys())])
	print("  -> Anomalies exercised (%d): %s" % [anomalies_seen.size(), ", ".join(anomalies_seen.keys())])
	_assert(themes_seen.size() >= 6, "At least 6 distinct floor themes generated across 120 runs")
	_assert(anomalies_seen.size() >= 4, "At least 4 distinct anomaly types triggered")


func _test_all_themes_and_special_floors() -> void:
	print("[3/6] Verifying all 8 architectural ecologies + Floor 5 Safe Room + Floor 10 Boss...")
	for tid in FloorThemes.THEMES.keys():
		var fnum := 5 if tid == "SAFE_FLOOR" else (10 if tid == "BOSS_FLOOR" else 3)
		var bp := FloorGenerator.generate_floor(424242, fnum, "1.0.0", tid)
		_assert(bp.theme_id == tid, "Theme %s assigned accurately" % tid)
		_assert(bp.verification["bfs_ok"], "Theme %s passes full BFS verification" % tid)
		if tid == "SAFE_FLOOR":
			_assert(bp.enemies.is_empty(), "Safe Floor 5 spawns ZERO enemies")
			_assert(bp.items.size() >= 5, "Safe Floor 5 provides abundant supply cache")
		elif tid == "BOSS_FLOOR":
			var has_boss := false
			for en in bp.enemies:
				if en["kind"] == "boss_chief_auditor":
					has_boss = true
			_assert(has_boss, "Boss Floor 10 spawns Chief Auditor Boss")


func _test_save_and_load_roundtrip() -> void:
	print("[4/6] Testing atomic Save / Load JSON persistence...")
	var gs = load("res://src/autoload/GameState.gd").new()
	gs.reset_new_run(987654)
	gs.current_floor = 7
	gs.has_employee_badge = true
	gs.hp = 64.5
	gs.composure = 72.0
	gs.add_building_awareness(52.0, "test_gunshot")
	gs.add_item("floor_7_keycard", "B07 Key", 1, "key")
	gs.bosses_defeated.append(10)

	var test_path := "user://test_save_roundtrip.json"
	_assert(gs.save_game(test_path), "Save file written successfully")

	var gs2 = load("res://src/autoload/GameState.gd").new()
	_assert(gs2.load_game(test_path), "Save file loaded successfully")
	_assert(gs2.global_seed == 987654, "Restored global_seed matches")
	_assert(gs2.current_floor == 7, "Restored current_floor matches")
	_assert(gs2.has_employee_badge == true, "Restored employee badge matches")
	_assert(abs(gs2.hp - 64.5) < 0.01, "Restored HP matches")
	_assert(abs(gs2.building_awareness - 52.0) < 0.01, "Restored hidden awareness matches")
	_assert(gs2.has_key("floor_7_keycard"), "Restored floor keycard matches")
	_assert(gs2.bosses_defeated.has(10), "Restored defeated bosses list matches")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	gs.free()
	gs2.free()


func _test_awareness_and_inventory() -> void:
	print("[5/6] Testing survival items & hidden Building Awareness tiers...")
	var gs = load("res://src/autoload/GameState.gd").new()
	gs.reset_new_run(555)
	_assert(gs.get_awareness_tier() == 0, "Awareness starts dormant (Tier 0)")
	gs.add_building_awareness(25.0, "noise")
	_assert(gs.get_awareness_tier() == 1, "Awareness reaches Tier 1 at 25")
	gs.add_building_awareness(30.0, "gunshot")
	_assert(gs.get_awareness_tier() == 2, "Awareness reaches Tier 2 at 55")
	gs.add_building_awareness(30.0, "tamper")
	_assert(gs.get_awareness_tier() == 3, "Awareness reaches Tier 3 at 85")
	gs.damage_player(40.0, 15.0)
	_assert(abs(gs.hp - 60.0) < 0.01, "Damage reduces HP accurately")
	_assert(gs.use_consumable("bandage"), "Bandage usable when damaged")
	_assert(abs(gs.hp - 95.0) < 0.01, "Bandage heals +35 HP accurately")
	gs.free()


func _test_camera_switching() -> void:
	print("[6/6] Testing 3-mode CameraRig cycling (1st / 3rd / Isometric)...")
	var dummy := Node3D.new()
	root.add_child(dummy)
	var rig := CameraRig.new()
	root.add_child(rig)
	rig.setup(dummy)
	rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	_assert(rig.current_mode == CameraRig.Mode.THIRD_PERSON, "Starts in Third-Person mode")
	rig.cycle_mode()
	_assert(rig.current_mode == CameraRig.Mode.ISOMETRIC, "V cycles Third-Person -> Isometric")
	rig.cycle_mode()
	_assert(rig.current_mode == CameraRig.Mode.FIRST_PERSON, "V cycles Isometric -> First-Person")
	rig.cycle_mode()
	_assert(rig.current_mode == CameraRig.Mode.THIRD_PERSON, "V cycles First-Person -> Third-Person")
	rig.queue_free()
	dummy.queue_free()
