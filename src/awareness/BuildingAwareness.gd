class_name BuildingAwareness
extends Node
## Hidden Building Awareness system — NEVER presented as a raw aggro bar.
## Expresses awareness purely through architectural & environmental phenomena:
##   - Security CCTV cameras physically swivel to track the player
##   - PA intercom broadcasts calling the investigator by badge ID / name
##   - Office printers eject anomalous memos
##   - Fluorescent lights flicker and shift tone
##   - Terminals and signage mutate content
##   - Enemy alert radii & patrol intensity tighten around the player's wing

var cctv_pivots: Array[Node3D] = []
var floor_lights: Array[Light3D] = []
var player_ref: Node3D
var _broadcast_cooldown: float = 0.0
var _printer_cooldown: float = 0.0
var _decay_timer: float = 0.0

const PA_LINES_TIER1 := [
	"大楼广播：请各位员工保持办公区域安静。",
	"大楼广播：检测到未登记的走廊活动，安保系统已记录。",
]
const PA_LINES_TIER2 := [
	"大楼广播：员工 {investigator_name} ({badge_id})，请立即返回您的工位。",
	"大楼广播：提醒 {investigator_name} — 您偏离了核准的通勤路径。",
]
const PA_LINES_TIER3 := [
	"大楼广播：审计程序已启动。{investigator_name}，您无须再使用楼梯。",
	"大楼广播：本层门禁已重新索引。{investigator_name}，请留在摄像头视野内。",
]


func register_floor_hooks(cameras: Array[Node3D], lights: Array[Light3D], player: Node3D) -> void:
	cctv_pivots = cameras
	floor_lights = lights
	player_ref = player
	_broadcast_cooldown = 10.0
	_printer_cooldown = 16.0


func on_player_noise(world_pos: Vector3, radius: float, awareness_delta: float, reason: String) -> void:
	if awareness_delta > 0.0:
		GameState.add_building_awareness(awareness_delta, reason)
	# Alert acoustic enemies in hearing range (boosted subtly by Building Awareness!)
	var boost := 1.0 + (GameState.building_awareness / 100.0) * 0.45
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.has_method("hear_noise"):
			enemy.hear_noise(world_pos, radius * boost)


func _process(delta: float) -> void:
	if player_ref == null or not is_instance_valid(player_ref):
		return

	# Quiet stealth slowly reduces awareness over time
	_decay_timer += delta
	if _decay_timer >= 2.0:
		_decay_timer = 0.0
		var is_quiet := false
		if "is_crouching" in player_ref and player_ref.is_crouching:
			is_quiet = true
		if is_quiet and GameState.building_awareness > 0.0:
			GameState.add_building_awareness(-1.2, "")
		elif GameState.building_awareness > 15.0:
			GameState.add_building_awareness(-0.35, "")

	var tier := GameState.get_awareness_tier()
	var flick := 0.0
	if tier >= 2:
		flick = 0.45 if tier == 2 else 0.95
	elif tier == 1:
		flick = 0.15
	RenderingServer.global_shader_parameter_set("awareness_flicker", flick)

	# 1. CCTV Cameras turn smoothly to stare at the player once awareness >= Tier 1
	if tier >= 1:
		var track_speed := 1.2 + tier * 1.4
		for cam in cctv_pivots:
			if not is_instance_valid(cam):
				continue
			if cam.global_position.distance_to(player_ref.global_position) < 22.0:
				var target := player_ref.global_position + Vector3(0.0, 1.25, 0.0)
				var desired := cam.global_transform.looking_at(target, Vector3.UP)
				cam.global_transform = cam.global_transform.interpolate_with(desired, clamp(delta * track_speed, 0.0, 1.0))

	# 2. Subtle fluorescent light flicker at Tier 2+
	if tier >= 2 and not floor_lights.is_empty():
		var t := Time.get_ticks_msec() * 0.001
		for i in range(floor_lights.size()):
			var l := floor_lights[i]
			if not is_instance_valid(l):
				continue
			if i % 3 == 0:
				var base_e := float(l.get_meta("base_energy", 1.4))
				var dip := 0.55 if sin(t * (13.0 + i) + i * 2.1) > 0.72 else 1.0
				l.light_energy = base_e * dip

	# 3. PA Intercom broadcasts calling player name/badge at elevated awareness
	_broadcast_cooldown -= delta
	if tier >= 1 and _broadcast_cooldown <= 0.0:
		_broadcast_cooldown = 28.0 if tier == 1 else (20.0 if tier == 2 else 15.0)
		AudioManager.play_sfx("intercom_chime", -9.0, 0.95 if tier >= 2 else 1.0)
		var lines: Array = PA_LINES_TIER1 if tier == 1 else (PA_LINES_TIER2 if tier == 2 else PA_LINES_TIER3)
		var template: String = lines[randi() % lines.size()]
		# Some messages omit the badge; named fields don't require a fixed argument count.
		var line := template.format({
			"investigator_name": GameState.investigator_name,
			"badge_id": GameState.badge_id,
		})
		GameState.emit_signal("dialogue_requested", "大楼广播系统", line, 5.2)

	# 4. Printers spit anomalous memos at Tier 2+
	_printer_cooldown -= delta
	if tier >= 2 and _printer_cooldown <= 0.0:
		_printer_cooldown = 26.0
		GameState.emit_signal("message_logged", "远处传来打印机启动的声音……纸张正在不断吐出。")
