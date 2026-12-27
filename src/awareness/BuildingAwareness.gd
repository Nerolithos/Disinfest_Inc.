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

const SPEAKER := "大楼广播系统"
const MAX_VISIT_BROADCASTS := 4
const VISIT_OPENING := 12.0
const QUIET_OPENING := 34.0
const PRIORITY_GAP := 5.0
const TIER_GAPS := [48.0, 38.0, 30.0, 24.0]

const FLOOR_LINES := {
	"OFFICE": [
		"总务处提醒：找不到门卡，先沿还没搜过的房间找。不要跟着地板上多出来的脚印。",
		"夜间保洁将在零点结束。请把椅子推回桌下。今天早晨已确认没有人坐过那把椅子。",
		"本层已无人值班。各位听到本通知的职员，请不要替空工位交接。"
	],
	"COMMERCIAL": [
		"最后一轮供餐已经结束。如仍听到取餐叫号，请核对手上的号码，而不是托盘里的那张。",
		"餐厅关闭后请走标有出口的通道，不要穿过黑灯的备餐间。门那边可能还在营业。",
		"今日特别供应为昨日剩余。昨日特别供应是今日剩余。请不要向窗口询问日期。",
		"听说餐区旧柜机还通电。若看见它，一枚游戏币换三次拉杆；找零口空了是正常的。"
	],
	"SAFE_FLOOR": [
		"补给登记：别忘了使用记录终端。总务部门可以补发绷带，不能补发你刚走过的这一段路。",
		"这里暂时安全。整理装备后再离开；值班室不收无人认领的钥匙，也不问你从哪一层带来。",
		"补给室柜机偶尔会自己亮。遇到它，一枚游戏币能拉三次；三格对齐才会结算。"
	],
	"POOL": [
		"循环泵已停，但水声仍从墙后传来。不要沿着逆流移动的水纹找人。",
		"取样口仅限维修人员操作。每次检测都比上一次多一份样本，负责人仍坚持只有一个水箱。"
	],
	"SUBMERGED": [
		"应急回路：看准高顶和干燥平台，先换气再往深处走。不要把水中亮着的标牌当作出口。",
		"水下联络测试。若听见自己报出工号，请不要回传。通讯录登记的是还没下水的你。"
	],
	"GREENHOUSE": [
		"请不要给投影里的草坪浇水。上次收到报修时，那场雨已经下到了下一层。",
		"温室日照系统将于零点重启。在天空恢复前，请勿直视远处那一扇没有草的窗。"
	],
	"ARCHIVE": [
		"借阅归还请核对年份。未入库便已发黄的表格，应交还给你身后的档案员。",
		"本班只整理已经发生的事故。凡今天之后才打印的档案，一律不用签收。"
	],
	"DATACENTER": [
		"值班员提醒：遇到断电门禁，先找配电断路器。不要按一台本来没有接电的服务器上的开机键。",
		"例行备份尚未完成。本轮错误数为零，在线人数为负一。系统认为可以接受。"
	],
	"MAINTENANCE": [
		"检修通报：听到走廊里传来电缆拖地声时，先停一下。拖动的那一头未必有工人。",
		"东侧替换件已到，清点数比出库单多一件。请先确认多出来的不是你自己的工具。"
	],
	"SURREAL": [
		"应急照明未恢复，手电记得留电。若光圈里出现另一束光，请不要和它同时熄灭。",
		"广播校准：此处没有对讲键。刚才那句“收到”也不是值班室回的。"
	],
	"RESEARCH": [
		"样本库例行登记：低温柜需保持关闭。若标签上的姓名与你一致，不代表你有权开柜。",
		"观测室已停止记录。请不要回答从隔离玻璃另一侧传来的提问，上一班回答后就失去记录了。"
	],
	"INTERROGATION": [
		"问询记录只认纸带，不认单向玻璃里的倒影。若听到第二个声音，请先确认空椅子有没有被挪过。",
		"停尸柜移交完毕。如冷柜里有人按值班铃，请不要替他报姓名。"
	]
}
const PA_LINES_TIER1 := [
	"静音提示：按 C 蹲下再走，可减轻脚步声。走廊里听见你的人，不一定在你看见的地方。",
	"人事中心通告：未经登记的脚步将单独存档。若出现两套完全一致的步态，后一套不计工时。",
	"请勿在摄像头下停留。保安室收到的不是实时画面，但画面里的职员一直在等你。",
	"夜班巡检将关闭不必要的广播频道。这是本层关闭后的第一次广播。"
]
const PA_LINES_TIER2 := [
	"员工 {investigator_name}（{badge_id}），考勤机记下了你的第二次离岗。我们没能查到第一次。",
	"{investigator_name}，前台正在接听你的来电。请保持双手离开电话。",
	"本层摄像记录已被套印。若看见相同身影经过两次，请不要等它第三次经过。",
	"安保回执：请忽略与你动作同步的门响。保洁员报告自己从未开过那扇门。"
]
const PA_LINES_TIER3 := [
	"审计条目：{investigator_name}已在下一层签字。请不要试图核对签名。",
	"{investigator_name}，本层通行权限不变。指向您工位的箭头已被撤掉，其余箭头仍指向您。",
	"门禁重新索引完毕。一份回执从封闭区送出，时间比打开门早了四分钟。",
	"最后一次通告：不要回答频道里呼叫你名字的声音。这里是唯一获准呼叫你名字的频道。"
]

var _theme_id := ""
var _floor_elapsed := 0.0
var _priority_busy := 0.0
var _visit_count := 0
var _theme_line_sent := false
var _broadcast_seed: int = -1
var _heard_this_run := {}
var _radio_rng := RandomNumberGenerator.new()


func _ready() -> void:
	GameState.dialogue_requested.connect(_on_dialogue_requested)


func register_floor_hooks(cameras: Array[Node3D], lights: Array[Light3D], player: Node3D, theme_id: String = "") -> void:
	cctv_pivots = cameras
	floor_lights = lights
	player_ref = player
	_theme_id = theme_id
	_floor_elapsed = 0.0
	_priority_busy = 0.0
	_visit_count = 0
	_theme_line_sent = false
	_broadcast_cooldown = VISIT_OPENING
	_printer_cooldown = 16.0
	if _broadcast_seed != GameState.global_seed:
		_broadcast_seed = GameState.global_seed
		_heard_this_run.clear()
	_radio_rng.seed = int(hash([GameState.global_seed, GameState.current_floor, theme_id]))


func _on_dialogue_requested(speaker: String, _line: String, duration: float) -> void:
	if speaker != SPEAKER:
		_priority_busy = maxf(_priority_busy, duration + PRIORITY_GAP)


func _pick_unheard(lines: Array) -> String:
	var choices: Array[String] = []
	for line: String in lines:
		if not _heard_this_run.has(line):
			choices.append(line)
	if choices.is_empty():
		return ""
	return choices[_radio_rng.randi_range(0, choices.size() - 1)]


func _tick_pa(delta: float, tier: int) -> void:
	_floor_elapsed += delta
	_priority_busy = maxf(0.0, _priority_busy - delta)
	_broadcast_cooldown -= delta
	if _visit_count >= MAX_VISIT_BROADCASTS or _priority_busy > 0.0 or _broadcast_cooldown > 0.0 or GameState.hp <= 0.0:
		return
	# Entry alerts already own the boss floor. No incidental chatter during that fight.
	if _theme_id == "BOSS_FLOOR":
		return
	if tier == 0 and (_floor_elapsed < QUIET_OPENING or _theme_line_sent):
		return
	var template := ""
	var chose_theme := false
	if not _theme_line_sent and tier <= 1:
		template = _pick_unheard(FLOOR_LINES.get(_theme_id, []))
		chose_theme = not template.is_empty()
	if template.is_empty() and tier >= 1:
		var tier_lines: Array = PA_LINES_TIER1 if tier == 1 else (PA_LINES_TIER2 if tier == 2 else PA_LINES_TIER3)
		template = _pick_unheard(tier_lines)
	if template.is_empty():
		# Once heard, do not replay a line just to fill the air.
		_broadcast_cooldown = 8.0
		return
	_heard_this_run[template] = true
	_theme_line_sent = _theme_line_sent or chose_theme
	_visit_count += 1
	_broadcast_cooldown = TIER_GAPS[clampi(tier, 0, 3)]
	var line := template.format({
		"investigator_name": GameState.investigator_name,
		"badge_id": GameState.badge_id,
	})
	AudioManager.play_sfx("intercom_chime", -11.0 if tier <= 1 else -9.0, _radio_rng.randf_range(0.89, 1.05))
	GameState.emit_signal("dialogue_requested", SPEAKER, line, 5.4)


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

	# 3. Contextual intercom; subordinates itself to foreground dialogue.
	_tick_pa(delta, tier)

	# 4. Printers spit anomalous memos at Tier 2+
	_printer_cooldown -= delta
	if tier >= 2 and _printer_cooldown <= 0.0:
		_printer_cooldown = 26.0
		GameState.emit_signal("message_logged", "远处传来打印机启动的声音……纸张正在不断吐出。")
