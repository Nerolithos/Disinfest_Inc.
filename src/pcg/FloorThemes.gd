class_name FloorThemes
extends RefCounted
## Defines the tower architectural ecologies, plus recurring Safe and Boss floors,
## including distinct materials, cel palettes, lighting, audio, room types, enemies, and anomalies.

const THEMES := {
	"OFFICE": {
		"name_zh": "行政办公区",
		"name_en": "Administrative Office",
		"ambient_audio": "office_hvac",
		"footstep_surface": "carpet",
		"floor_tex": "office_carpet",
		"wall_tex": "plaster_wall",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.71, 0.69, 0.65),
		"wall_tint": Color(0.86, 0.84, 0.79),
		"ceiling_tint": Color(0.78, 0.78, 0.76),
		"shadow_tint": Color(0.32, 0.34, 0.42),
		"light_color": Color(0.96, 0.94, 0.86),
		"light_energy": 1.45,
		"fog_color": Color(0.18, 0.20, 0.23),
		"fog_density": 0.018,
		"cell_size_m": 2.10,
		"ceiling_height": 2.84,
		"room_types": ["cubicle_bullpen", "executive_office", "conference_room", "pantry", "restroom"],
		"enemies": ["auditor", "mimic", "ceiling_stalker"],
		"anomalies": ["WEEPING_OBSERVER", "WRONG_FLOOR_NUMBER", "SHIFTING_CORRIDOR"],
	},
	"ARCHIVE": {
		"name_zh": "档案与后勤区",
		"name_en": "Archives & Storage",
		"ambient_audio": "office_hvac",
		"footstep_surface": "concrete",
		"floor_tex": "concrete_wall",
		"wall_tex": "wood_walnut",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.54, 0.52, 0.48),
		"wall_tint": Color(0.68, 0.58, 0.48),
		"ceiling_tint": Color(0.62, 0.60, 0.57),
		"shadow_tint": Color(0.28, 0.24, 0.26),
		"light_color": Color(0.95, 0.84, 0.68),
		"light_energy": 1.25,
		"fog_color": Color(0.16, 0.14, 0.13),
		"fog_density": 0.022,
		"cell_size_m": 2.14,
		"ceiling_height": 3.02,
		"room_types": ["archive_stacks", "storage_room", "pantry", "restroom", "reading_room"],
		"enemies": ["mimic", "auditor", "observer"],
		"anomalies": ["WEEPING_OBSERVER", "MIRROR_DIVERGENCE", "WRONG_FLOOR_NUMBER"],
	},
	"DATACENTER": {
		"name_zh": "数据中心与配电室",
		"name_en": "Data Center & Substation",
		"ambient_audio": "datacenter",
		"footstep_surface": "metal",
		"floor_tex": "metal_plate",
		"wall_tex": "concrete_wall",
		"ceiling_tex": "metal_plate",
		"floor_tint": Color(0.45, 0.48, 0.52),
		"wall_tint": Color(0.58, 0.61, 0.64),
		"ceiling_tint": Color(0.42, 0.45, 0.49),
		"shadow_tint": Color(0.20, 0.26, 0.34),
		"light_color": Color(0.80, 0.90, 0.96),
		"light_energy": 1.30,
		"fog_color": Color(0.11, 0.15, 0.19),
		"fog_density": 0.024,
		"cell_size_m": 2.22,
		"ceiling_height": 3.15,
		"room_types": ["server_hall", "electrical_room", "control_room", "storage_room"],
		"enemies": ["ceiling_stalker", "auditor", "observer"],
		"anomalies": ["POWER_CONTAINMENT", "POWER_SHIFT_DOORS", "SOUND_HUNTER"],
	},
	"COMMERCIAL": {
		"name_zh": "商业综合区与餐厅",
		"name_en": "Commercial Concourse",
		"ambient_audio": "office_hvac",
		"footstep_surface": "marble",
		"floor_tex": "lobby_marble",
		"wall_tex": "plaster_wall",
		"ceiling_tex": "plaster_wall",
		"floor_tint": Color(0.80, 0.78, 0.73),
		"wall_tint": Color(0.84, 0.78, 0.71),
		"ceiling_tint": Color(0.82, 0.80, 0.78),
		"shadow_tint": Color(0.35, 0.33, 0.38),
		"light_color": Color(0.97, 0.90, 0.78),
		"light_energy": 1.55,
		"fog_color": Color(0.20, 0.19, 0.18),
		"fog_density": 0.015,
		"cell_size_m": 2.28,
		"ceiling_height": 3.62,
		"room_types": ["cafeteria", "retail_gallery", "atrium_lounge", "pantry", "restroom"],
		"enemies": ["auditor", "mimic", "observer"],
		"anomalies": ["MIRROR_DIVERGENCE", "WRONG_FLOOR_NUMBER", "WEEPING_OBSERVER"],
	},
	"POOL": {
		"name_zh": "室内泳池与水处理区",
		"name_en": "Indoor Pool & Hydro-Facility",
		"ambient_audio": "pool",
		"footstep_surface": "water",
		"floor_tex": "pool_tile",
		"wall_tex": "pool_tile",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.72, 0.84, 0.86),
		"wall_tint": Color(0.80, 0.88, 0.89),
		"ceiling_tint": Color(0.70, 0.76, 0.79),
		"shadow_tint": Color(0.20, 0.34, 0.42),
		"light_color": Color(0.84, 0.95, 0.96),
		"light_energy": 1.50,
		"fog_color": Color(0.16, 0.24, 0.27),
		"fog_density": 0.020,
		"cell_size_m": 2.30,
		"ceiling_height": 4.05,
		"room_types": ["pool_basin", "water_treatment", "locker_room", "flooded_hall"],
		"enemies": ["observer", "ceiling_stalker", "auditor"],
		"anomalies": ["WATER_RIPPLES", "SOUND_HUNTER", "MIRROR_DIVERGENCE"],
	},
	"SUBMERGED": {
		"name_zh": "全淹层 · 水下办公区",
		"name_en": "Submerged Offices",
		"ambient_audio": "pool",
		"footstep_surface": "water",
		"floor_tex": "pool_tile",
		"wall_tex": "plaster_wall",
		"ceiling_tex": "metal_plate",
		"floor_tint": Color(0.42, 0.53, 0.53),
		"wall_tint": Color(0.58, 0.64, 0.59),
		"ceiling_tint": Color(0.35, 0.44, 0.46),
		"shadow_tint": Color(0.10, 0.24, 0.30),
		"light_color": Color(0.68, 0.91, 0.87),
		"light_energy": 1.72,
		"fog_color": Color(0.11, 0.22, 0.26),
		"fog_density": 0.033,
		"cell_size_m": 2.30,
		"ceiling_height": 4.18,
		"room_types": ["cubicle_bullpen", "conference_room", "storage_room", "archive_room", "pantry", "restroom"],
		"enemies": [],
		"anomalies": [],
	},
	"GREENHOUSE": {
		"name_zh": "室内温室植物园",
		"name_en": "Botanical Conservatory",
		"ambient_audio": "pool",
		"footstep_surface": "concrete",
		"floor_tex": "concrete_wall",
		"wall_tex": "plaster_wall",
		"ceiling_tex": "metal_plate",
		"floor_tint": Color(0.58, 0.62, 0.55),
		"wall_tint": Color(0.76, 0.80, 0.73),
		"ceiling_tint": Color(0.65, 0.72, 0.68),
		"shadow_tint": Color(0.24, 0.34, 0.28),
		"light_color": Color(0.92, 0.96, 0.84),
		"light_energy": 1.55,
		"fog_color": Color(0.18, 0.23, 0.19),
		"fog_density": 0.019,
		"cell_size_m": 2.32,
		"ceiling_height": 4.25,
		"room_types": ["conservatory_bed", "hydroponics", "botanical_lab", "storage_room"],
		"enemies": ["mimic", "ceiling_stalker", "auditor"],
		"anomalies": ["SOUND_HUNTER", "SHIFTING_CORRIDOR", "WEEPING_OBSERVER"],
	},
	"MAINTENANCE": {
		"name_zh": "维护通道与工业层",
		"name_en": "Industrial Maintenance",
		"ambient_audio": "datacenter",
		"footstep_surface": "metal",
		"floor_tex": "metal_plate",
		"wall_tex": "concrete_wall",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.50, 0.48, 0.45),
		"wall_tint": Color(0.60, 0.57, 0.52),
		"ceiling_tint": Color(0.44, 0.42, 0.40),
		"shadow_tint": Color(0.24, 0.22, 0.22),
		"light_color": Color(0.94, 0.80, 0.58),
		"light_energy": 1.25,
		"fog_color": Color(0.14, 0.13, 0.12),
		"fog_density": 0.025,
		"cell_size_m": 2.12,
		"ceiling_height": 2.98,
		"room_types": ["boiler_bay", "pipe_corridor", "electrical_room", "storage_room"],
		"enemies": ["ceiling_stalker", "auditor", "mimic"],
		"anomalies": ["POWER_SHIFT_DOORS", "POWER_CONTAINMENT", "SOUND_HUNTER"],
	},
	"SURREAL": {
		"name_zh": "超现实异常空间",
		"name_en": "Anomalous Liminal Wing",
		"ambient_audio": "surreal",
		"footstep_surface": "marble",
		"floor_tex": "lobby_marble",
		"wall_tex": "concrete_wall",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.76, 0.72, 0.70),
		"wall_tint": Color(0.70, 0.67, 0.68),
		"ceiling_tint": Color(0.55, 0.53, 0.58),
		"shadow_tint": Color(0.28, 0.22, 0.34),
		"light_color": Color(0.92, 0.86, 0.88),
		"light_energy": 1.35,
		"fog_color": Color(0.16, 0.14, 0.19),
		"fog_density": 0.024,
		"cell_size_m": 2.28,
		"ceiling_height": 4.15,
		"room_types": ["anomaly_chamber", "inverted_office", "endless_colonnade", "mirror_hall"],
		"enemies": ["observer", "auditor", "ceiling_stalker", "mimic"],
		"anomalies": ["SHIFTING_CORRIDOR", "WEEPING_OBSERVER", "WRONG_FLOOR_NUMBER", "MIRROR_DIVERGENCE"],
	},
	"RESEARCH": {
		"name_zh": "科研层 · 异常样本中心",
		"name_en": "Research and Specimen Control",
		"ambient_audio": "datacenter",
		"footstep_surface": "concrete",
		"floor_tex": "pool_tile",
		"wall_tex": "plaster_wall",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.57,0.63,0.60),
		"wall_tint": Color(0.74,0.80,0.74),
		"ceiling_tint": Color(0.61,0.66,0.66),
		"shadow_tint": Color(0.20,0.31,0.33),
		"light_color": Color(0.78,0.94,0.92),
		"light_energy": 1.31,
		"fog_color": Color(0.135,0.21,0.21),
		"fog_density": 0.018,
		"cell_size_m": 2.24,
		"ceiling_height": 3.17,
		"room_types": ["research_lab","isolation_suite","instrument_room","control_room","storage_room","restroom"],
		"enemies": ["mimic","ceiling_stalker","observer"],
		"anomalies": ["POWER_CONTAINMENT","WEEPING_OBSERVER","MIRROR_DIVERGENCE"],
	},
	"INTERROGATION": {
		"name_zh": "审讯层 · 记录与冷藏区",
		"name_en": "Interviews and Cold Storage",
		"ambient_audio": "surreal",
		"footstep_surface": "concrete",
		"floor_tex": "pool_tile",
		"wall_tex": "concrete_wall",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.54,0.54,0.51),
		"wall_tint": Color(0.65,0.64,0.59),
		"ceiling_tint": Color(0.52,0.51,0.47),
		"shadow_tint": Color(0.28,0.22,0.26),
		"light_color": Color(0.91,0.79,0.70),
		"light_energy": 1.04,
		"fog_color": Color(0.153,0.132,0.15),
		"fog_density": 0.021,
		"cell_size_m": 2.19,
		"ceiling_height": 3.05,
		"room_types": ["interrogation_room","morgue","observation_room","evidence_room","storage_room","restroom"],
		"enemies": ["auditor","observer","mimic"],
		"anomalies": ["WEEPING_OBSERVER","SOUND_HUNTER","MIRROR_DIVERGENCE"],
	},
	"SAFE_FLOOR": {
		"name_zh": "物资仓库与安全屋",
		"name_en": "Safe Floor — Supply Depot",
		"ambient_audio": "office_hvac",
		"footstep_surface": "concrete",
		"floor_tex": "concrete_wall",
		"wall_tex": "wood_walnut",
		"ceiling_tex": "plaster_wall",
		"floor_tint": Color(0.64, 0.61, 0.56),
		"wall_tint": Color(0.78, 0.72, 0.64),
		"ceiling_tint": Color(0.78, 0.77, 0.74),
		"shadow_tint": Color(0.36, 0.32, 0.30),
		"light_color": Color(0.98, 0.88, 0.70),
		"light_energy": 1.60,
		"fog_color": Color(0.18, 0.16, 0.14),
		"fog_density": 0.012,
		"cell_size_m": 2.25,
		"ceiling_height": 3.08,
		"room_types": ["safe_lounge", "supply_warehouse", "medical_bay", "armory_locker"],
		"enemies": [],
		"anomalies": [],
	},
	"BOSS_FLOOR": {
		"name_zh": "顶层审计厅 (异常核心)",
		"name_en": "Executive Audit Sanctum — Boss Arena",
		"ambient_audio": "surreal",
		"footstep_surface": "marble",
		"floor_tex": "lobby_marble",
		"wall_tex": "concrete_wall",
		"ceiling_tex": "concrete_wall",
		"floor_tint": Color(0.62, 0.58, 0.56),
		"wall_tint": Color(0.52, 0.50, 0.52),
		"ceiling_tint": Color(0.38, 0.37, 0.40),
		"shadow_tint": Color(0.24, 0.18, 0.24),
		"light_color": Color(0.95, 0.84, 0.76),
		"light_energy": 1.45,
		"fog_color": Color(0.14, 0.11, 0.13),
		"fog_density": 0.018,
		"cell_size_m": 2.50,
		"ceiling_height": 6.00,
		"room_types": ["boss_arena", "breaker_alcove"],
		"enemies": ["boss_chief_auditor"],
		"anomalies": ["POWER_CONTAINMENT"],
	},
}

const ORIGINAL_ROTATION := [
	"OFFICE", "POOL", "DATACENTER", "ARCHIVE",
	"COMMERCIAL", "GREENHOUSE", "MAINTENANCE", "SURREAL"
]
const STANDARD_ROTATION := ORIGINAL_ROTATION + ["RESEARCH","INTERROGATION"]


static func pick_theme_for_floor(floor_number: int, rng: SeedRNG, legacy_rotation := false) -> String:
	if floor_number > 0 and floor_number % 10 == 0:
		return "BOSS_FLOOR"
	if floor_number > 0 and floor_number % 5 == 0:
		return "SAFE_FLOOR"
	if floor_number == 1:
		return "OFFICE"
	if floor_number == 2:
		# Guarantee immediate contrast after Floor 1 Office
		return rng.pick(["POOL", "DATACENTER", "GREENHOUSE"])
	# Separate deterministic rare-event draw; do not advance the legacy theme RNG.
	if floor_number >= 3 and posmod(hash(str(rng.combined_seed) + ":pressure-loss"), 10) == 0:
		return "SUBMERGED"
	# Separate roll keeps the original RNG sequence and selection for every
	# dry floor not allocated to a new ecology.
	var annex := posmod(hash(str(rng.combined_seed) + ":institutional-annex"),10)
	if not legacy_rotation and annex==0: return "RESEARCH"
	if not legacy_rotation and annex==1: return "INTERROGATION"
	# Weighted rotation that brings in Surreal & heavier themes as floor rises.
	var pool: Array[String] = []
	for t in ORIGINAL_ROTATION:
		pool.append(t)
	if floor_number >= 6:
		pool.append("SURREAL")
		pool.append("DATACENTER")
	return rng.pick(pool)


## Seal the natural early lineup before geometry retries. Keep the first native
## water floor, replace any later native water floor with a dry theme, and only
## insert a new water floor by trading a second occurrence of a dry theme.
static func early_expedition_schedule(global_seed: int, version: String, legacy_rotation := false) -> Array[String]:
	var lineup: Array[String] = [""]
	var occurrences := {}
	var repeats: Array[int] = []
	var wet_floors: Array[int] = []
	for floor_number in range(1,11):
		var theme := pick_theme_for_floor(floor_number,SeedRNG.new(global_seed,floor_number,version),legacy_rotation)
		lineup.append(theme)
		if theme in ["POOL","SUBMERGED"]:
			wet_floors.append(floor_number)
		occurrences[theme] = int(occurrences.get(theme,0))+1
		if floor_number not in [1,2,5,10] and int(occurrences[theme])==2:
			repeats.append(floor_number)
	if wet_floors.is_empty() and not repeats.is_empty():
		var pick := SeedRNG.new(global_seed,0,version,30113)
		# A shallow POOL is appropriate before players are guaranteed gear.
		lineup[int(pick.pick(repeats))] = "POOL"
	elif wet_floors.size()>1:
		var pick := SeedRNG.new(global_seed,0,version,30119)
		for floor_number in wet_floors.slice(1):
			var alternatives: Array[String] = []
			var min_count := 11
			for candidate: String in (ORIGINAL_ROTATION if legacy_rotation else STANDARD_ROTATION):
				if candidate=="POOL":
					continue
				var count := int(occurrences.get(candidate,0))
				if count<min_count:
					alternatives.clear()
					min_count=count
				if count==min_count:
					alternatives.append(candidate)
			var selected: String = pick.pick(alternatives)
			lineup[floor_number]=selected
			occurrences[selected]=min_count+1
	return lineup


static func get_theme(theme_id: String) -> Dictionary:
	return THEMES.get(theme_id, THEMES["OFFICE"])
