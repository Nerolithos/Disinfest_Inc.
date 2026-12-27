extends Node
## Global deterministic run state, player vitals, inventory, hidden Building Awareness,
## floor progression, and atomic JSON save/load persistence.

signal stats_changed()
signal inventory_changed()
signal awareness_tier_changed(tier: int, reason: String)
signal floor_changed(floor_num: int, theme_id: String)
signal dialogue_requested(speaker: String, text: String, duration: float)
signal message_logged(text: String)

const GENERATOR_VERSION := "1.0.0"
const SAVE_PATH := "user://save_building_never_ends.json"
const DEMO_LAST_FLOOR := 10
var release_slot: int = 1

func demo_floor_allowed(number: int) -> bool:
	return number >= 0 and (not is_web_demo() or number <= DEMO_LAST_FLOOR)

func is_web_demo() -> bool:
	return OS.has_feature("web") or (OS.is_debug_build() and OS.get_cmdline_user_args().has("--test-web-cap"))

func _valid_floor(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == int(value) and demo_floor_allowed(int(value))


# Run metadata
var global_seed: int = 20261210
var current_floor: int = 0 # 0 = Street & Lobby, 1..inf = Procedural Tower Floors
var highest_floor_reached: int = 0
var has_employee_badge: bool = false
var badge_id: String = "INV-0419"
var investigator_name: String = "K. Lin"
var bosses_defeated: Array[int] = []
var cleared_floors: Array[int] = []
var resolved_vignettes: Array[String] = [] # Seed/floor/theme stamps. No keys or routes depend on them.
var active_camera_mode: int = 1 # 0=FirstPerson, 1=ThirdPerson(default), 2=Isometric

# Survival Vitals (clean, meaningful, non-tedious)
var max_hp: float = 100.0
var hp: float = 100.0
var max_stamina: float = 100.0
var stamina: float = 100.0
var max_composure: float = 100.0
var composure: float = 100.0
var flashlight_on: bool = false
var flashlight_battery: float = 100.0

# Hidden Building Awareness (0.0 to 100.0) — NEVER shown as a raw aggro bar!
var building_awareness: float = 0.0
var _last_awareness_tier: int = 0
var awareness_events_log: Array[String] = []

# Inventory and expandable hotbar
# Each item dict: { "id": String, "name": String, "count": int, "category": String, "desc": String }
var inventory: Array[Dictionary] = []
var hotbar_ids: Array[String] = ["crowbar", "pistol", "bandage", "adrenaline", "battery"]
var equipped_slot: int = 0
var floor_keys: Array[String] = [] # Keys collected on current floor
var ammo_reserve: int = 12
var ammo_in_mag: int = 6
var max_mag: int = 6
const BASE_HOTBAR: Array[String] = ["crowbar", "pistol", "bandage", "adrenaline", "battery"]
const RIFLE_MAX_MAG := 4
const SHOTGUN_MAX_MAG := 4
const MELEE_GEAR := ["crowbar", "katana"]
const SIDEARM_GEAR := ["pistol", "revolver"]
const HEAVY_GEAR := ["scoped_rifle", "shotgun"]
var rifle_in_mag := 0
var rifle_reserve := 0
var shotgun_in_mag := 0
var shotgun_reserve := 0
var arcade_records: Dictionary = {} # Per floor/theme machine credits, prizes and loot.
var arcade_swarm_due := -1
var arcade_swarm_floor := -1
var legacy_rotation_floor := -1 # Existing save finishes its current layout before adopting the new themes.

# Debug flag
var debug_mode: bool = false


func _ready() -> void:
	_init_starting_inventory()


func reset_new_run(seed_value: int = -1) -> void:
	if seed_value >= 0:
		global_seed = seed_value
	else:
		global_seed = int(Time.get_unix_time_from_system()) % 999999 + 100000
	current_floor = 0
	highest_floor_reached = 0
	has_employee_badge = false
	bosses_defeated.clear()
	cleared_floors.clear()
	resolved_vignettes.clear()
	hp = max_hp
	stamina = max_stamina
	composure = max_composure
	flashlight_on = false
	flashlight_battery = 100.0
	building_awareness = 0.0
	_last_awareness_tier = 0
	awareness_events_log.clear()
	floor_keys.clear()
	ammo_reserve = 12
	ammo_in_mag = 6
	rifle_in_mag = 0
	rifle_reserve = 0
	shotgun_in_mag = 0
	shotgun_reserve = 0
	arcade_records.clear()
	arcade_swarm_due = -1
	arcade_swarm_floor = -1
	legacy_rotation_floor = -1
	hotbar_ids.assign(BASE_HOTBAR)
	equipped_slot = 0
	_init_starting_inventory()
	emit_signal("stats_changed")
	emit_signal("inventory_changed")


func _init_starting_inventory() -> void:
	inventory = [
		{"id": "crowbar", "name": "撬棍 (Crowbar)", "count": 1, "category": "melee", "desc": "沉重的工业钢撬棍，用于近战防身或撬开卡死的检修门。"},
		{"id": "pistol", "name": "制式手枪 (Service 9mm)", "count": 1, "category": "ranged", "desc": "调查局制式手枪。开火会大幅提高建筑感知度。"},
		{"id": "bandage", "name": "急救绷带 (Bandage)", "count": 2, "category": "medical", "desc": "止血并恢复 35 点生命值。"},
		{"id": "adrenaline", "name": "肾上腺素 (Adrenaline)", "count": 1, "category": "stim", "desc": "瞬间恢复耐力与镇定，短时间提升移动速度。"},
		{"id": "ration", "name": "压缩口粮 (Ration)", "count": 1, "category": "food", "desc": "恢复 20 点生命值与 25 点镇定程度。"},
		{"id": "battery", "name": "锂电池 (Battery)", "count": 2, "category": "tool", "desc": "为手电筒补充 60% 电量。"},
	]


func get_sidearm_id() -> String:
	return hotbar_ids[1]


func get_heavy_weapon_id() -> String:
	return hotbar_ids[5] if hotbar_ids.size() > 5 and hotbar_ids[5] in HEAVY_GEAR else ""


func is_gear(id: String) -> bool:
	return id in MELEE_GEAR or id in SIDEARM_GEAR or id in HEAVY_GEAR


func _loaded_for(id: String) -> int:
	match id:
		"pistol", "revolver": return ammo_in_mag
		"scoped_rifle": return rifle_in_mag
		"shotgun": return shotgun_in_mag
	return 0


func _swap_gear(id: String, title: String, category: String, desc: String, loaded: int) -> Dictionary:
	var slot := 0 if id in MELEE_GEAR else (1 if id in SIDEARM_GEAR else 5)
	var old_id := get_heavy_weapon_id() if slot == 5 else hotbar_ids[slot]
	if id == old_id:
		return {}
	var displaced: Dictionary = {}
	for i in inventory.size():
		if inventory[i].id == old_id:
			displaced = inventory[i].duplicate(true)
			displaced["item_id"] = old_id
			displaced["loaded"] = _loaded_for(old_id)
			inventory.remove_at(i)
			break
	if slot == 5 and old_id.is_empty():
		if equipped_slot >= slot:
			equipped_slot += 1
		hotbar_ids.insert(slot, id)
	else:
		hotbar_ids[slot] = id
	inventory.append({"id": id, "name": title, "count": 1, "category": category, "desc": desc})
	match id:
		"pistol", "revolver":
			ammo_in_mag = clampi(loaded if loaded >= 0 else max_mag, 0, max_mag)
		"scoped_rifle":
			shotgun_in_mag = 0
			rifle_in_mag = clampi(loaded if loaded >= 0 else RIFLE_MAX_MAG, 0, RIFLE_MAX_MAG)
		"shotgun":
			rifle_in_mag = 0
			shotgun_in_mag = clampi(loaded if loaded >= 0 else SHOTGUN_MAX_MAG, 0, SHOTGUN_MAX_MAG)
	inventory_changed.emit()
	message_logged.emit("拾取 " + title if displaced.is_empty() else "已换上 %s，原装备已放下" % title)
	return displaced


# Returns the displaced gear for the active floor pickup transaction.
func add_item(item_id: String, display_name: String, count: int = 1, category: String = "misc", desc: String = "", loaded: int = -1) -> Dictionary:
	if count <= 0:
		return {}
	if is_gear(item_id):
		return _swap_gear(item_id, display_name, category, desc, loaded)
	match item_id:
		"ammo_9mm": ammo_reserve += count
		"ammo_rifle": rifle_reserve += count
		"ammo_shotgun": shotgun_reserve += count
	if item_id in ["ammo_9mm", "ammo_rifle", "ammo_shotgun"]:
		inventory_changed.emit()
		message_logged.emit("补充 %s +%d" % [display_name, count])
		return {}
	if item_id == "night_laser" and get_item_count(item_id)>0:
		return {}
	if item_id in ["c4", "grenade", "night_laser"] and not hotbar_ids.has(item_id):
		hotbar_ids.append(item_id)
	if category == "key":
		if not floor_keys.has(item_id):
			floor_keys.append(item_id)
		inventory_changed.emit()
		message_logged.emit("获得门禁密钥: %s" % display_name)
		return {}
	for item in inventory:
		if item["id"] == item_id:
			item["count"] = int(item["count"]) + count
			inventory_changed.emit()
			message_logged.emit("拾取 %s x%d" % [display_name, count])
			return {}
	inventory.append({"id": item_id, "name": display_name, "count": count, "category": category, "desc": desc})
	inventory_changed.emit()
	message_logged.emit("拾取 %s x%d" % [display_name, count])
	return {}


func get_item_count(item_id: String) -> int:
	match item_id:
		"ammo_9mm": return ammo_reserve
		"ammo_rifle": return rifle_reserve
		"ammo_shotgun": return shotgun_reserve
	for item in inventory:
		if item["id"] == item_id:
			return int(item["count"])
	return 0


func consume_item(item_id: String, amount: int = 1) -> bool:
	for i in range(inventory.size()):
		if inventory[i]["id"] == item_id and int(inventory[i]["count"]) >= amount:
			inventory[i]["count"] = int(inventory[i]["count"]) - amount
			if int(inventory[i]["count"]) <= 0 and inventory[i]["category"] not in ["melee", "ranged"]:
				inventory.remove_at(i)
			emit_signal("inventory_changed")
			return true
	return false


func has_key(key_id: String) -> bool:
	return floor_keys.has(key_id)


func use_consumable(item_id: String) -> bool:
	match item_id:
		"bandage":
			if hp >= max_hp:
				return false
			if consume_item("bandage", 1):
				heal(35.0)
				emit_signal("message_logged", "使用急救绷带 (+35 HP)")
				return true
		"adrenaline":
			if consume_item("adrenaline", 1):
				stamina = max_stamina
				modify_composure(20.0)
				emit_signal("stats_changed")
				emit_signal("message_logged", "注射肾上腺素 (耐力满值 / +20 镇定)")
				return true
		"ration":
			if consume_item("ration", 1):
				heal(20.0)
				modify_composure(25.0)
				emit_signal("message_logged", "食用压缩口粮 (+20 HP / +25 镇定)")
				return true
		"battery":
			if flashlight_battery >= 99.0:
				return false
			if consume_item("battery", 1):
				flashlight_battery = min(100.0, flashlight_battery + 60.0)
				emit_signal("stats_changed")
				emit_signal("message_logged", "更换锂电池 (+60% 电量)")
				return true
	return false


func damage_player(amount: float, composure_hit: float = 6.0) -> void:
	hp = max(0.0, hp - amount)
	modify_composure(-composure_hit)
	emit_signal("stats_changed")


func heal(amount: float) -> void:
	hp = min(max_hp, hp + amount)
	emit_signal("stats_changed")


func modify_composure(delta: float) -> void:
	composure = clamp(composure + delta, 0.0, max_composure)
	emit_signal("stats_changed")


func add_building_awareness(delta: float, reason: String = "") -> void:
	building_awareness = clamp(building_awareness + delta, 0.0, 100.0)
	if reason != "" and delta > 0.0:
		awareness_events_log.append(reason)
		if awareness_events_log.size() > 12:
			awareness_events_log.pop_front()
	var tier := get_awareness_tier()
	if tier != _last_awareness_tier:
		_last_awareness_tier = tier
		emit_signal("awareness_tier_changed", tier, reason)


func get_awareness_tier() -> int:
	if building_awareness >= 75.0:
		return 3 # High — Building actively tracks & intervenes
	elif building_awareness >= 45.0:
		return 2 # Elevated — Printers, PA broadcasts, patrol tightening
	elif building_awareness >= 20.0:
		return 1 # Suspicious — Cameras track player, subtle flicker
	return 0 # Dormant


func to_save_dict() -> Dictionary:
	return {
		"version": GENERATOR_VERSION,
		"global_seed": global_seed,
		"current_floor": current_floor,
		"highest_floor_reached": highest_floor_reached,
		"has_employee_badge": has_employee_badge,
		"badge_id": badge_id,
		"investigator_name": investigator_name,
		"bosses_defeated": bosses_defeated,
		"cleared_floors": cleared_floors,
		"resolved_vignettes": resolved_vignettes.duplicate(),
		"active_camera_mode": active_camera_mode,
		"hp": hp,
		"stamina": stamina,
		"composure": composure,
		"flashlight_battery": flashlight_battery,
		"building_awareness": building_awareness,
		"inventory": inventory,
		"hotbar_ids": hotbar_ids,
		"equipped_slot": equipped_slot,
		"equipped_item": hotbar_ids[clampi(equipped_slot, 0, hotbar_ids.size() - 1)],
		"floor_keys": floor_keys,
		"ammo_reserve": ammo_reserve,
		"ammo_in_mag": ammo_in_mag,
		"rifle_in_mag": rifle_in_mag,
		"rifle_reserve": rifle_reserve,
		"shotgun_in_mag": shotgun_in_mag,
		"shotgun_reserve": shotgun_reserve,
		"legacy_rotation_floor": legacy_rotation_floor,
		"arcade_records": arcade_records.duplicate(true),
		"arcade_swarm_due": arcade_swarm_due,
		"arcade_swarm_floor": arcade_swarm_floor,
	}


func from_save_dict(data: Dictionary) -> bool:
	if not data.has("global_seed") or not _valid_floor(data.get("current_floor")):
		return false
	global_seed = int(data.get("global_seed", 20261210))
	resolved_vignettes.clear()
	var records: Variant = data.get("resolved_vignettes", [])
	if records is Array:
		for stamp in records:
			if stamp is String and stamp.begins_with("%d/" % global_seed) and not resolved_vignettes.has(stamp):
				resolved_vignettes.append(stamp)
	current_floor = int(data.get("current_floor", 0))
	highest_floor_reached = int(data.get("highest_floor_reached", current_floor))
	has_employee_badge = bool(data.get("has_employee_badge", false))
	badge_id = str(data.get("badge_id", "INV-0419"))
	investigator_name = str(data.get("investigator_name", "K. Lin"))
	bosses_defeated.clear()
	for b in data.get("bosses_defeated", []):
		bosses_defeated.append(int(b))
	cleared_floors.clear()
	for c in data.get("cleared_floors", []):
		cleared_floors.append(int(c))
	active_camera_mode = int(data.get("active_camera_mode", 1))
	hp = float(data.get("hp", max_hp))
	stamina = float(data.get("stamina", max_stamina))
	composure = float(data.get("composure", max_composure))
	flashlight_battery = float(data.get("flashlight_battery", 100.0))
	building_awareness = float(data.get("building_awareness", 0.0))
	_last_awareness_tier = get_awareness_tier()
	inventory.clear()
	for item in data.get("inventory", []):
		if item is Dictionary:
			inventory.append(item.duplicate(true))
	# Restore optional slots by ownership; old saves still use the numeric index.
	hotbar_ids.assign(BASE_HOTBAR)
	for options in [MELEE_GEAR, SIDEARM_GEAR, HEAVY_GEAR]:
		var found := ""
		for gear in options:
			if get_item_count(gear) > 0:
				found = gear
		if not found.is_empty():
			if options == MELEE_GEAR:
				hotbar_ids[0] = found
			elif options == SIDEARM_GEAR:
				hotbar_ids[1] = found
			else:
				hotbar_ids.append(found)
			for i in range(inventory.size()-1, -1, -1):
				if inventory[i].id in options:
					if inventory[i].id != found:
						inventory.remove_at(i)
					else:
						inventory[i].count = 1
	for item_id in ["c4", "grenade", "night_laser"]:
		if get_item_count(item_id) > 0:
			hotbar_ids.append(item_id)
	var saved_item := hotbar_ids.find(str(data.get("equipped_item", "")))
	equipped_slot = saved_item if saved_item >= 0 else clampi(int(data.get("equipped_slot", 0)), 0, hotbar_ids.size() - 1)
	floor_keys.clear()
	for k in data.get("floor_keys", []):
		floor_keys.append(str(k))
	ammo_reserve = int(data.get("ammo_reserve", 12))
	ammo_in_mag = int(data.get("ammo_in_mag", 6))
	rifle_in_mag = clampi(int(data.get("rifle_in_mag", 0)), 0, RIFLE_MAX_MAG)
	rifle_reserve = maxi(0, int(data.get("rifle_reserve", 0)))
	shotgun_in_mag = clampi(int(data.get("shotgun_in_mag", 0)), 0, SHOTGUN_MAX_MAG)
	shotgun_reserve = maxi(0, int(data.get("shotgun_reserve", 0)))
	var arcade:Variant=data.get("arcade_records",{})
	arcade_records=arcade.duplicate(true) if arcade is Dictionary else {}
	arcade_swarm_due=int(data.get("arcade_swarm_due",-1))
	arcade_swarm_floor=int(data.get("arcade_swarm_floor",-1))
	legacy_rotation_floor = int(data.get("legacy_rotation_floor", -1 if data.has("arcade_records") or current_floor < 1 else current_floor))
	emit_signal("stats_changed")
	emit_signal("inventory_changed")
	return true


func slot_path(id: int) -> String:
	if OS.has_feature("nightdesk"):
		return "user://shift_%02d.json" % clampi(id, 1, 4)
	return SAVE_PATH if id == 1 else "user://shift_%02d.json" % clampi(id, 2, 4)


func release_summary(id: int) -> Dictionary:
	return _read_slot(slot_path(id))


func _read_slot(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file: return {}
	var raw: Variant = JSON.parse_string(file.get_as_text())
	if not raw is Dictionary: return {}
	if not raw.get("current_floor") is float and not raw.get("current_floor") is int: return {}
	if not raw.get("global_seed") is float and not raw.get("global_seed") is int: return {}
	if not _valid_floor(raw.current_floor): return {}
	if not raw.get("inventory") is Array: return {}
	for field in ["floor_keys","bosses_defeated","cleared_floors","resolved_vignettes"]:
		if raw.has(field) and not raw[field] is Array: return {}
	for key in ["hp","stamina","composure","active_camera_mode","saved_us","highest_floor_reached","equipped_slot"]:
		if raw.has(key) and not raw[key] is float and not raw[key] is int: return {}
	if int(raw.get("active_camera_mode", 1)) not in [0,1,2]: return {}
	for item in raw.inventory:
		if not item is Dictionary: return {}
		if not item.get("id") is String or not item.get("name") is String or not item.get("category") is String: return {}
		if not item.get("count") is float and not item.get("count") is int: return {}
	return raw


func latest_release_slot() -> int:
	var slot := 0
	var last := -1
	for id in range(1,4):
		var record := release_summary(id)
		if record.is_empty(): continue
		var stamp := int(record.get("saved_us",0))
		if stamp > last:
			last = stamp
			slot = id
	return slot


func save_game(path: String = "") -> bool:
	if path.is_empty(): path = slot_path(release_slot)
	if not demo_floor_allowed(current_floor): return false
	# Never silently overwrite an incompatible, newer or unreadable slot.
	if FileAccess.file_exists(path) and _read_slot(path).is_empty():
		message_logged.emit("原存档不兼容，已保留；请改用其他档位。")
		return false
	var f := FileAccess.open(path + ".part", FileAccess.WRITE)
	if f == null: return false
	var record := to_save_dict()
	record["saved_us"] = int(Time.get_unix_time_from_system() * 1000000.0)
	f.store_string(JSON.stringify(record, "\t"))
	f.flush()
	var status := f.get_error()
	f.close()
	if status != OK: return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".part"), ProjectSettings.globalize_path(path)) != OK: return false
	emit_signal("message_logged", "进度已保存 (Floor %d | Seed %d)" % [current_floor, global_seed])
	return true


func load_game(path: String = "") -> bool:
	if path.is_empty(): path = slot_path(release_slot)
	return from_save_dict(_read_slot(path))


func has_save_file(path: String = "") -> bool:
	return not _read_slot(slot_path(release_slot) if path.is_empty() else path).is_empty()
