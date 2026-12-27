extends Node3D
## Main Game Orchestrator for THE BUILDING NEVER ENDS.
## Manages Floor 0 (Street & Modernist Lobby) <-> Infinite Procedural Tower Floors (1..N),
## Player + 3-Mode CameraRig, BuildingAwareness, AnomalyManager, UI, Save/Load,
## and an automated visual showcase capture harness (`--capture-showcase`)!

const ARCADE_PLAN = preload("res://src/world/NightArcadePlan.gd")
const ARCADE_CABINET = preload("res://src/items/NightSlotMachine.gd")
const ARCADE_AMMO := [
	["ammo_9mm","9mm 弹匣",6],
	["ammo_rifle","狙击备弹盒",4],
	["ammo_shotgun","霰弹盒",4],
]
const SWIM_MODE = preload("res://src/player/SwimController.gd")

var _world_container: Node3D
var _current_scene: Node3D
var _current_blueprint: FloorBlueprint
var _player: PlayerController
var _camera_rig: CameraRig
var _awareness: BuildingAwareness
var _anomaly_mgr: AnomalyManager
var _ui: GameUI

var _is_playing: bool = false
var _is_paused: bool = false
var _inv_open: bool = false
var _boss_decision_open: bool = false
var _stair_transition := false
var _stair_curtain: CanvasLayer
var _next_objective_refresh: float = 0.0
const PRESENTATION_PATH := "user://presentation.cfg"
const SHAKE_STRENGTHS := [1.0, 0.45, 0.0]
var _presentation := ConfigFile.new()


func _ready() -> void:
	# The controller must receive Esc even when the world is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	_world_container = Node3D.new()
	_world_container.name = "WorldContainer"
	_world_container.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world_container)

	_awareness = BuildingAwareness.new()
	_awareness.name = "BuildingAwareness"
	_awareness.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_awareness)

	_anomaly_mgr = AnomalyManager.new()
	_anomaly_mgr.name = "AnomalyManager"
	_anomaly_mgr.add_to_group("anomaly_manager")
	_anomaly_mgr.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_anomaly_mgr)

	_player = PlayerController.new()
	_player.name = "Player"
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_player)

	_camera_rig = CameraRig.new()
	_camera_rig.name = "CameraRig"
	add_child(_camera_rig)
	_camera_rig.setup(_player)
	_player.camera_rig = _camera_rig

	_ui = GameUI.new()
	_ui.name = "GameUI"
	_ui.presentation_camera = _camera_rig
	add_child(_ui)

	# Wire signals
	_player.noise_emitted.connect(_awareness.on_player_noise)
	_player.interact_prompt_changed.connect(_ui.set_interact_prompt)
	_player.player_died.connect(_on_player_died)
	_camera_rig.mode_changed.connect(func(_idx, mname): _ui.set_camera_header(mname))

	_ui.start_new_game.connect(_on_start_new_game)
	_ui.continue_saved_game.connect(_on_continue_saved_game)
	_ui.resume_game.connect(_toggle_pause)
	_ui.camera_shake_changed.connect(_set_preferred_shake)
	_load_presentation_preferences()
	_ui.save_requested.connect(_save_from_pause)
	_ui.return_to_title_requested.connect(_return_to_title)
	_ui.boss_extract_chosen.connect(_on_boss_extract)
	_ui.boss_continue_chosen.connect(_on_boss_continue)
	_ui.retry_floor_requested.connect(_on_retry_floor)

	# Check if launched in automated visual screenshot verification mode
	var user_args := OS.get_cmdline_user_args()
	if user_args.has("--capture-showcase"):
		_run_visual_showcase_capture()
		return

	# The night desk uses its own render. Load 3D only when entering play.
	_ui.show_title_menu()
	_sync_pause_state()


func _save_from_pause() -> void:
	var saved := GameState.save_game()
	_ui.confirm_save(saved, GameState.release_slot)


func _on_start_new_game(seed_val: int, start_floor: int) -> void:
	if not GameState.demo_floor_allowed(start_floor):
		return
	GameState.reset_new_run(seed_val)
	if start_floor > 0:
		GameState.has_employee_badge = true
	_is_playing = true
	_reset_modal_state()
	_ui.hide_title_menu()
	_load_floor(start_floor)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_continue_saved_game() -> void:
	if GameState.load_game():
		_is_playing = true
		_reset_modal_state()
		_ui.hide_title_menu()
		_load_floor(GameState.current_floor, "", true)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_retry_floor() -> void:
	_reset_modal_state()
	GameState.hp = GameState.max_hp
	GameState.stamina = GameState.max_stamina
	GameState.composure = GameState.max_composure
	_player.is_dead = false
	GameState.emit_signal("stats_changed")
	_load_floor(GameState.current_floor)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_boss_extract() -> void:
	_reset_modal_state()
	_load_floor(0)
	var saved := GameState.save_game()
	GameState.emit_signal("dialogue_requested", "撤离成功", "你已携带着第十层异常研究记录安全返回大堂。" + ("存档已保存。" if saved else "进度未保存。"), 6.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_boss_continue(next_floor: int) -> void:
	if not GameState.demo_floor_allowed(next_floor):
		return
	_reset_modal_state()
	var floor_scene := _current_scene as FloorBuilder
	if floor_scene and floor_scene.authorize_boss_stairs():
		GameState.emit_signal("dialogue_requested", "通行授权",
			"通往 %02dF 的防火门已解锁。穿过门并爬上楼梯。" % next_floor, 4.5)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_player_died() -> void:
	_ui.show_death()
	_sync_pause_state()


func _open_boss_choice(floor_number: int) -> void:
	_boss_decision_open = true
	_ui.show_boss_choice(floor_number)
	_sync_pause_state()


func _sync_pause_state() -> void:
	get_tree().paused = not _is_playing or _is_paused or _inv_open or _boss_decision_open or _stair_transition or _player.is_dead
	AudioManager.set_music_ducked(_is_playing and get_tree().paused)


func _reset_modal_state() -> void:
	_is_paused = false
	_inv_open = false
	_boss_decision_open = false
	_player.is_dead = false
	_ui.reset_overlays()
	_sync_pause_state()


func _return_to_title() -> void:
	_is_playing = false
	_reset_modal_state()
	_load_floor(0)
	_ui.show_title_menu()
	_sync_pause_state()


func _load_floor(floor_num: int, forced_theme: String = "", restore_saved_keys: bool = false,
		from_stairs: bool = false, staged: bool = false) -> void:
	if not GameState.demo_floor_allowed(floor_num):
		return
	if _player.has_method("cancel_rifle_scope"):
		_player.cancel_rifle_scope()
	if _player.swim_controller != null:
		_player.swim_controller.reset(_player)
		_player.swim_controller = null
	# Cleanly unload previous floor resources (never keeps infinite floors resident!)
	if _current_scene != null and is_instance_valid(_current_scene):
		_world_container.remove_child(_current_scene)
		_current_scene.queue_free()
		_current_scene = null
	_current_blueprint = null
	if GameState.legacy_rotation_floor != floor_num:
		GameState.legacy_rotation_floor = -1
	# Let the old tree's deferred frees run before allocating the new floor.
	if staged: await get_tree().process_frame
	if not staged:
		GameState.current_floor = floor_num
	GameState.highest_floor_reached = maxi(GameState.highest_floor_reached, floor_num)
	if not restore_saved_keys:
		GameState.floor_keys.clear()
	_next_objective_refresh = 0.0
	_ui.update_boss_bar(false)
	_ui.set_interact_prompt("")
	_ui.hide_dialogue()
	_ui.set_flood_controls(false)
	_player.update_equipped_visuals()

	if floor_num <= 0:
		_anomaly_mgr.setup([], [], [], null)
		_awareness.register_floor_hooks([], [], null)
		RenderingServer.global_shader_parameter_set("awareness_flicker", 0.0)
		var lobby := StreetAndLobbyScene.new()
		lobby.name = "StreetAndLobby"
		lobby.enter_tower_requested.connect(_advance_to_floor)
		_world_container.add_child(lobby)
		_current_scene = lobby

		_player.global_position = lobby.spawn_position
		_player.velocity = Vector3.ZERO
		_camera_rig.yaw = 0.0
		_camera_rig.pitch = -0.10
		_camera_rig.set_mode(GameState.active_camera_mode, true)
		_ui.set_floor_header("00F", "阴天街边与现代大堂")
		_ui.set_debug_context(null, _player)
		AudioManager.set_ambient("street_overcast")
		GameState.emit_signal("floor_changed", 0, "STREET_LOBBY")
		_refresh_objective()
		return

	# Deterministically generate procedural tower floor
	var bp := FloorGenerator.generate_floor(GameState.global_seed, floor_num, GameState.GENERATOR_VERSION, forced_theme, GameState.legacy_rotation_floor == floor_num)
	if staged: await get_tree().process_frame
	_current_blueprint = bp
	var arcade_key:="%d/%s" % [floor_num,bp.theme_id]
	if not GameState.arcade_records.get(arcade_key,{}) is Dictionary:
		GameState.arcade_records.erase(arcade_key)
	var arcade_record:Dictionary=GameState.arcade_records.get(arcade_key,{})
	var arcade_site:Dictionary=ARCADE_PLAN.plan(bp)
	ARCADE_PLAN.add_token(bp,arcade_site,bool(arcade_record.get("coin_collected",false)))
	if not arcade_site.is_empty():
		GameState.arcade_records[arcade_key]=arcade_record
		_append_prize_items(bp,arcade_site,arcade_record)
	var arcade_event:=false
	if GameState.arcade_swarm_floor==floor_num:
		arcade_event=ARCADE_PLAN.apply_swarm(bp)
	elif GameState.arcade_swarm_due>0 and floor_num>=GameState.arcade_swarm_due:
		if ARCADE_PLAN.apply_swarm(bp):
			arcade_event=true
			GameState.arcade_swarm_due=-1
			GameState.arcade_swarm_floor=floor_num
	_ui.set_flood_controls(bp.theme_id == "SUBMERGED")
	var fb := FloorBuilder.new()
	fb.name = "TowerFloor_%d" % floor_num
	_world_container.add_child(fb)
	await fb.build_from_blueprint(bp, _player, from_stairs, staged)
	GameState.current_floor = floor_num
	fb.floor_transition_requested.connect(_advance_to_floor)
	fb.boss_victory_choice_requested.connect(_open_boss_choice)
	_current_scene = fb
	if not arcade_site.is_empty():
		_place_arcade(fb,bp,arcade_site,arcade_key,arcade_record)
	if bp.items.any(func(item: Dictionary)->bool:return item.has(ARCADE_PLAN.STAMP)):
		_track_arcade_pickups(fb,arcade_key)

	_player.global_position = fb.spawn_position
	_player.velocity = Vector3.ZERO
	if is_instance_valid(fb.arrival_stair):
		var arrival_yaw: float = fb.arrival_stair.rotation.y
		_camera_rig.yaw = arrival_yaw
		_camera_rig.iso_yaw = arrival_yaw
		_camera_rig.pitch = -0.10
	_camera_rig.set_mode(GameState.active_camera_mode, true)

	if is_instance_valid(fb.submerged_field):
		_player.swim_controller = SWIM_MODE.new(fb.submerged_field)

	_awareness.register_floor_hooks(fb.cctv_pivots, fb.floor_lights, _player, bp.theme_id)
	_anomaly_mgr.setup(bp.active_anomalies, fb.water_materials, fb.shift_partitions, _player)

	var theme := FloorThemes.get_theme(bp.theme_id)
	AudioManager.set_ambient(str(theme.get("ambient_audio", "office_hvac")))
	_ui.set_floor_header(bp.displayed_floor_label, str(theme.get("name_zh", "")))
	_ui.set_debug_context(bp, _player)

	if fb.boss_node != null:
		_ui.update_boss_bar(true, fb.boss_node.hp, fb.boss_node.max_hp, 1, false)
		fb.boss_node.boss_hp_changed.connect(func(h, mh, ph, sh): _ui.update_boss_bar(h > 0.0, h, mh, ph, sh))

	GameState.emit_signal("floor_changed", floor_num, bp.theme_id)
	if arcade_event:
		GameState.message_logged.emit("夜班附加条款：本层遭遇为常规数量的三倍。")
	_refresh_objective()
	if bp.theme_id == "SUBMERGED":
		GameState.emit_signal("dialogue_requested", "水压警报", "这里完全被淹了。按 Space 上浮、C 或 Ctrl 下潜。低顶走廊要潜行；在高顶房间换气，找到门禁卡后从上方干燥平台撤出。", 6.8)
	elif bp.theme_id == "SAFE_FLOOR":
		GameState.emit_signal("dialogue_requested", "安全屋补给区", "抵达第 %02d 层补给仓库。这里没有敌对异常，请整理物资并使用终端保存进度。" % floor_num, 5.5)
	elif bp.theme_id == "BOSS_FLOOR":
		GameState.emit_signal("dialogue_requested", "顶层审计厅", "【警告】检测到高阶异常体：第十层审计官。利用石柱掩体躲避攻击，二阶段拉下四周配电断路器破除护盾！", 6.5)


func _place_arcade(fb: FloorBuilder,bp:FloorBlueprint,site:Dictionary,key:String,record:Dictionary)->void:
	var machine:=ARCADE_CABINET.new()
	machine.name="ShiftArcade"
	machine.position=site.position
	machine.rotation.y=site.yaw
	fb.nav_region.add_child(machine)
	var seed:=SeedRNG.compute_floor_seed(bp.global_seed,bp.floor_number,bp.generator_version,99701)
	machine.configure(seed,_debit_arcade_coin,_resolve_arcade_prize.bind(fb,site,key),record)
	if bp.theme_id=="COMMERCIAL":
		fb.nav_region.bake_navigation_mesh(false)


func _debit_arcade_coin()->bool:
	return GameState.consume_item(ARCADE_PLAN.TOKEN)


func _prize_pickup(spec:Array,i:int,count:int,site:Dictionary)->Dictionary:
	var fwd:Vector3=site.forward
	var cross_axis:=Vector3(fwd.z,0,-fwd.x)
	var p:=Vector3(site.position)+fwd*1.04+cross_axis*(float(i)-1.0)*.42
	return {"item_id":spec[0],"name":spec[1],"count":count,"category":"ammo","desc":"夜班机吐出的补给。","pos":p,"room_id":site.room_id,"arcade_id":spec[0]}


func _append_prize_items(bp:FloorBlueprint,site:Dictionary,record:Dictionary)->void:
	var cache:Variant=record.get("ammo",{})
	if not cache is Dictionary:return
	for i in range(ARCADE_AMMO.size()):
		var spec:Array=ARCADE_AMMO[i]
		var count:=int(cache.get(spec[0],0))
		if count>0:
			bp.items.append(_prize_pickup(spec,i,count,site))


func _track_arcade_pickups(fb:FloorBuilder,key:String)->void:
	for child in fb.get_children():
		if child is Interactable and child.kind=="pickup" and child.data.has(ARCADE_PLAN.STAMP) and not child.has_meta("arcade_tracked"):
			child.set_meta("arcade_tracked",true)
			child.triggered.connect(_remember_arcade_pickup.bind(key))


func _remember_arcade_pickup(item:Interactable,_actor:Node,key:String)->void:
	var record:Dictionary=GameState.arcade_records.get(key,{})
	var mark:=str(item.data.get(ARCADE_PLAN.STAMP,""))
	if mark=="coin":
		record["coin_collected"]=true
	elif record.get("ammo",{}) is Dictionary and not mark.is_empty():
		var stock:Dictionary=record.get("ammo",{})
		stock.erase(mark)
		record["ammo"]=stock
	GameState.arcade_records[key]=record


func _resolve_arcade_prize(reward:String,origin:Vector3,fb:FloorBuilder,site:Dictionary,key:String)->void:
	if not is_instance_valid(fb) or fb!=_current_scene:return
	var record:Dictionary=GameState.arcade_records.get(key,{})
	match reward:
		"swarm":
			if GameState.arcade_swarm_due<0:
				GameState.arcade_swarm_due=GameState.current_floor+1
			GameState.message_logged.emit("三个警铃：下一层可战斗楼面敌人 ×3。")
		"ammo":
			var stock:Dictionary=record.get("ammo",{}) if record.get("ammo",{}) is Dictionary else {}
			record["ammo"]=stock
			GameState.arcade_records[key]=record
			for i in range(ARCADE_AMMO.size()):
				var spec:Array=ARCADE_AMMO[i]
				var id:=str(spec[0])
				var count:=int(stock.get(id,0))+int(spec[2])
				stock[id]=count
				var existing:Interactable=null
				for child in fb.get_children():
					if child is Interactable and child.can_interact() and child.data.get(ARCADE_PLAN.STAMP,"")==id:
						existing=child
						break
				if existing!=null:
					existing.data["count"]=count
				else:
					fb._spawn_pickup(_prize_pickup(spec,i,count,site),origin)
			_track_arcade_pickups(fb,key)
		"laser":
			if GameState.get_item_count(ARCADE_PLAN.LASER)>0:
				# Still pay out a useful prize without duplicating unique gear.
				_resolve_arcade_prize("ammo",origin,fb,site,key)
			else:
				GameState.add_item(ARCADE_PLAN.LASER,"星弧发射器",1,"ranged","[9] 装备；无限充能，不消耗备弹。")
				_player.update_equipped_visuals()


func _advance_to_floor(next_floor: int) -> void:
	if _stair_transition or not GameState.demo_floor_allowed(next_floor):
		return
	var staged := OS.has_feature("web") or "--qa-stage-stair-load" in OS.get_cmdline_user_args()
	var viewport := get_viewport()
	var was_3d_disabled := viewport.disable_3d
	if staged:
		_stair_transition = true
		_sync_pause_state()
		_show_stair_curtain(next_floor)
		# Keep the climbed landing until the loading overlay has had a frame
		# to paint. A deferred signal alone doesn't yield a rendered frame.
		await get_tree().process_frame
		await get_tree().physics_frame
		await get_tree().process_frame
		# The opaque curtain does not otherwise skip rendering the old and partial new world.
		viewport.disable_3d = true
	_player._charge.recover()
	await _load_floor(next_floor, "", false, true, staged)
	GameState.save_game()
	if staged:
		viewport.disable_3d = was_3d_disabled
		# Render the arrival behind the curtain before restoring input.
		await get_tree().process_frame
		await get_tree().process_frame
		_stair_curtain.queue_free()
		_stair_curtain = null
		_stair_transition = false
		_sync_pause_state()

func _show_stair_curtain(next_floor: int) -> void:
	_stair_curtain = CanvasLayer.new()
	_stair_curtain.layer = 90
	add_child(_stair_curtain)
	var shade := ColorRect.new()
	shade.color = Color(.046,.063,.067,1.0)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stair_curtain.add_child(shade)
	var caption := Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.text = "STAIRWELL  /  %02dF\nLoading next floor..." % next_floor
	caption.add_theme_font_size_override("font_size", 23)
	caption.add_theme_color_override("font_color", Color(.78,.89,.83))
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(caption)


func _refresh_objective() -> void:
	if _current_scene is StreetAndLobbyScene:
		if not GameState.has_employee_badge:
			_ui.set_objective("进入大堂，在前台领取工牌" if _player.global_position.z > 6.0 else "靠近前台，按 E 领取工牌")
		elif is_instance_valid(_current_scene.stairwell) and _current_scene.stairwell.door_open:
			_ui.set_objective("走进东侧防火门，沿楼梯上行")
		else:
			_ui.set_objective("通过闸机，前往东侧防火楼梯")
		return
	var floor_scene := _current_scene as FloorBuilder
	if floor_scene == null or _current_blueprint == null:
		return
	var arrival := floor_scene.arrival_stair
	if is_instance_valid(arrival) and not arrival.door_open:
		var inside_stairs: Vector3 = arrival.to_local(_player.global_position)
		if inside_stairs.z >= 0.24 and absf(inside_stairs.x) <= 0.86 and inside_stairs.z < arrival.throat_depth + 0.72:
			_ui.set_objective("前方有积水 · 按 E 打开防火门，留意氧气" if _current_blueprint.theme_id == "SUBMERGED"
				else "按 E 打开防火门，进入本层")
			return
	if is_instance_valid(floor_scene.stairwell) and floor_scene.stairwell.door_open:
		_ui.set_objective("沿楼梯向上，抵达下一层平台")
		return
	if _current_blueprint.theme_id == "BOSS_FLOOR":
		if floor_scene._boss_stair_authorized:
			_ui.set_objective("打开防火门，走楼梯继续向上")
			return
		var portal := floor_scene.boss_portal_interact
		if is_instance_valid(portal) and portal.enabled:
			_ui.set_objective("前往撤离终端，返回大堂" if GameState.is_web_demo() else "前往撤离终端，选择撤离或继续")
		else:
			_ui.set_objective("击败审计官；护盾亮起时使用断路器")
		return
	if _current_blueprint.theme_id == "SAFE_FLOOR":
		_ui.set_objective("整理补给，再从上行楼梯继续")
		return
	for entry in _current_blueprint.interactables:
		if entry.get("kind") != "exit_stairwell":
			continue
		var props: Dictionary = entry.get("data", {})
		var key := str(props.get("locked_key_id", ""))
		if not key.is_empty() and not GameState.has_key(key):
			_ui.set_objective("找门禁卡 · 在高顶房间上浮换气" if _current_blueprint.theme_id == "SUBMERGED" else "搜索门禁卡，再前往本层上行楼梯")
		else:
			_ui.set_objective("跟着出口标识到上方干燥平台" if _current_blueprint.theme_id == "SUBMERGED" else "跟随楼梯标识，打开防火门并上行")
		return
	_ui.set_objective("探索本层，寻找上行楼梯")


func _process(delta: float) -> void:
	if _is_playing and not get_tree().paused:
		_next_objective_refresh -= delta
		if _next_objective_refresh <= 0.0:
			_next_objective_refresh = 0.2
			_refresh_objective()
	if get_tree().paused:
		return
	if _current_scene != null and is_instance_valid(_current_scene):
		if _current_scene.has_method("get_surface_at"):
			_player.current_surface = _current_scene.get_surface_at(_player.global_position)
		if _current_scene is FloorBuilder:
			(_current_scene as FloorBuilder).update_fog_of_war(
				_player.global_position,
				_camera_rig.get_effective_mode() == CameraRig.Mode.ISOMETRIC
			)
		elif _current_scene is StreetAndLobbyScene:
			# Crossfade overcast street wind <-> indoor lobby HVAC cleanly at glass curtain entrance!
			AudioManager.set_ambient("street_overcast" if _player.global_position.z > 6.0 else "office_hvac")


func _unhandled_input(event: InputEvent) -> void:
	if not _is_playing or _player.is_dead or _boss_decision_open or _stair_transition:
		return
	if event.is_action_pressed("pause_menu"):
		if _inv_open:
			_inv_open = _ui.toggle_inventory()
			_sync_pause_state()
		else:
			_toggle_pause()
		return
	if event.is_action_pressed("debug_toggle"):
		_ui.toggle_debug()
		return
	if event.is_action_pressed("inventory_toggle") and not _is_paused:
		_inv_open = _ui.toggle_inventory()
		_sync_pause_state()
		return

	if _is_paused or _inv_open or _player.is_dead:
		return

	# Browsers release the pointer on Escape or tab focus loss. A real click can restore it.
	if OS.has_feature("web") and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseButton:
			if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseMotion:
			return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_camera_rig.handle_mouse_motion((event as InputEventMouseMotion).screen_relative)
	else:
		_player.handle_action_input(event)


func _load_presentation_preferences(path: String = PRESENTATION_PATH) -> void:
	_presentation.clear()
	_presentation.load(path)
	var raw: Variant = _presentation.get_value("camera", "shake_level", 0)
	var level := clampi(raw, 0, 2) if raw is int else 0
	_ui.set_camera_shake_level(level)
	_camera_rig.set_shake_strength(SHAKE_STRENGTHS[level])


func _set_preferred_shake(level: int, path: String = PRESENTATION_PATH) -> void:
	var selected := clampi(level, 0, SHAKE_STRENGTHS.size() - 1)
	_camera_rig.set_shake_strength(SHAKE_STRENGTHS[selected])
	_ui.set_camera_shake_level(selected)
	_presentation.set_value("camera", "shake_level", selected)
	if _presentation.save(path) != OK:
		GameState.emit_signal("message_logged", "震动设置已生效，但无法保存到本机。")


func _toggle_pause() -> void:
	_is_paused = not _is_paused
	_sync_pause_state()
	_ui.set_pause_visible(_is_paused)


# ==============================================================================
# Automated In-Engine Visual Verification Showcase Harness (`--capture-showcase`)
# ==============================================================================
func _run_visual_showcase_capture() -> void:
	var out_dir := ProjectSettings.globalize_path("user://disinfest-showcase")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			var override := arg.trim_prefix("--capture-dir=")
			if override.is_absolute_path():
				out_dir = ProjectSettings.globalize_path(override)
	DirAccess.make_dir_recursive_absolute(out_dir)
	print("SHOWCASE_OUTPUT_DIR=", out_dir)
	GameState.reset_new_run(20261210)
	_is_playing = true
	_ui.hide_title_menu()

	# 1. Overcast City Street looking up at the Infinite Tower + Protagonist in 3rd Person
	_load_floor(0)
	_player.global_position = Vector3(0.0, 0.1, 21.0)
	_camera_rig.yaw = 0.0
	_camera_rig.pitch = 0.24 # Tilt slightly up to frame protagonist + towering skyscraper!
	_camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	await _wait_and_snap(out_dir + "/01_street_tower.png")

	# 2. Modernist Lobby: Protagonist talking to Receptionist + iconic dialogue!
	_player.global_position = Vector3(0.4, 0.1, -1.8)
	_camera_rig.yaw = 0.15
	_camera_rig.pitch = -0.06
	_camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	GameState.emit_signal("dialogue_requested", "前台接待员", "欢迎入职。您的办公室位于顶层。电梯暂时无法抵达顶层，请使用楼梯。祝您工作愉快。", 10.0)
	await _wait_and_snap(out_dir + "/02_lobby_reception.png")

	# 3. Floor 1 Procedural Office in 3rd-Person + F3 Developer Debug Overlay!
	_load_floor(1, "OFFICE")
	# Frame room 1 (furnished office bullpen) clearly for visual verification!
	if _current_blueprint.rooms.size() > 1:
		var r1_center := _current_blueprint.cell_to_world(_current_blueprint.rooms[1]["center"], 0.08)
		_player.global_position = r1_center + Vector3(0.0, 0.0, 2.2)
	_camera_rig.yaw = 0.12
	_camera_rig.pitch = -0.14
	_camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	_ui.toggle_debug()
	await _wait_and_snap(out_dir + "/03_floor1_office_debug.png")

	# 4. Same Floor 1 in Tactical Isometric View (demonstrating Roof/Wall Cutaway + Fog-of-War!)
	_camera_rig.set_mode(CameraRig.Mode.ISOMETRIC, true)
	await _wait_and_snap(out_dir + "/04_floor1_isometric_fow.png")

	# 5. Same Floor 1 in First-Person View!
	_ui.toggle_debug()
	_camera_rig.set_mode(CameraRig.Mode.FIRST_PERSON, true)
	await _wait_and_snap(out_dir + "/05_floor1_firstperson.png")

	# 6. Floor 2 Indoor Pool Ecology (Water Ripples + non-office theme!)
	_load_floor(2, "POOL")
	# Place player beside a flooded water basin so stylized cel water & concentric ripples are clearly visible!
	for r in _current_blueprint.rooms:
		if not r["is_spawn"] and not r["is_exit"]:
			var rc := _current_blueprint.cell_to_world(r["center"], 0.08)
			_player.global_position = rc + Vector3(0.0, 0.0, 2.0)
			if _anomaly_mgr:
				_anomaly_mgr.spawn_water_ripple(rc)
				_anomaly_mgr.spawn_water_ripple(rc + Vector3(1.4, 0, -0.8))
			break
	_camera_rig.yaw = 0.15
	_camera_rig.pitch = -0.22
	_camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	await _wait_and_snap(out_dir + "/06_floor2_pool_ecology.png")

	# 7. Floor 10 Boss Sanctum: Chief Auditor!
	_load_floor(10, "BOSS_FLOOR")
	_camera_rig.yaw = 0.0
	_camera_rig.pitch = 0.04
	_camera_rig.set_mode(CameraRig.Mode.THIRD_PERSON, true)
	await _wait_and_snap(out_dir + "/07_floor10_boss_arena.png")

	print("SHOWCASE_CAPTURE_COMPLETE")
	get_tree().quit(0)


func _wait_and_snap(path: String) -> void:
	for _i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.save_png(path) != OK:
		push_error("Could not save showcase capture: " + path)
		return
	print("Saved engine screenshot: ", path)
