class_name EnemyBase
extends CharacterBody3D
## Diegetic anomalies share the combat API, not silhouettes or hunting rules.
const Sculpture = preload("res://src/enemies/DreamSculpture.gd")
const STAIN = preload("res://assets/characters/dream_entities/stain.gdshader")
const Voice = preload("res://src/enemies/EnemyVocalization.gd")

signal boss_defeated(boss_node: EnemyBase)
signal boss_hp_changed(hp: float, max_hp: float, phase: int, shield_active: bool)

enum AIState {
	IDLE,
	PATROL,
	INVESTIGATE,
	CHASE,
	TELEGRAPH,
	ATTACK,
	STAGGER,
	FROZEN,
	DEAD,
}

var enemy_kind: String = "auditor"
var max_hp: float = 90.0
var hp: float = 90.0
var move_speed: float = 2.9
var attack_damage: float = 18.0
var attack_range: float = 2.15
var vision_range: float = 13.5
var hearing_mult: float = 1.0
var is_water_invisible: bool = false

var state: int = AIState.PATROL
var patrol_points: Array[Vector3] = []
var _patrol_idx: int = 0
var _investigate_pos: Vector3 = Vector3.ZERO
var _state_timer: float = 0.0
var _attack_cooldown: float = 0.0
var _hit_flash: float = 0.0
var _mimic_revealed: bool = false

# Boss-specific multi-phase mechanics
var is_boss: bool = false
var boss_phase: int = 1
var boss_shield_active: bool = false
var boss_breakers_remaining: int = 0
var _boss_shockwave_cooldown: float = 6.5

var _player: Node3D
var _nav_agent: NavigationAgent3D
var _visual: Node3D
var _telegraph_ink: ShaderMaterial
var _warning_total := 1.0
var _strike_direction := Vector3.FORWARD
var _strike_kind := 0 # 0 close, 1 committed lunge, 2 boss wave
var _pulse_spent := false
var _shadow_tell := 0.0
var _listen_posture := 0.0
var _path_clock := 0.0
var _navigated_to := Vector3(INF,INF,INF)
var _noise_impulse := 0.0
var _death_clock := 0.0
var _attack_ground_ring: MeshInstance3D
var _pulse_meter := 0.0
var _telegraph_ring: MeshInstance3D
var _current_anim: String = ""
var _voice: Voice


func setup(kind: String, start_pos: Vector3, patrols: Array, player_node: Node3D, water_invis: bool = false) -> void:
	enemy_kind = kind
	position = start_pos
	_player = player_node
	is_water_invisible = water_invis
	patrol_points.clear()
	for p in patrols:
		if p is Vector3:
			patrol_points.append(p)
	if patrol_points.is_empty():
		patrol_points.append(start_pos)

	match enemy_kind:
		"auditor":
			max_hp = 95.0; move_speed = 3.1; attack_damage = 18.0; attack_range = 2.2; vision_range = 14.5
		"ceiling_stalker":
			max_hp = 78.0; move_speed = 4.15; attack_damage = 15.0; attack_range = 2.0; vision_range = 7.5; hearing_mult = 1.9
		"mimic":
			max_hp = 110.0; move_speed = 3.35; attack_damage = 22.0; attack_range = 2.1; vision_range = 4.2
			state = AIState.IDLE
		"hedge_guest":
			max_hp = 74.0; move_speed = 3.35; attack_damage = 16.0; attack_range = 3.9; vision_range = 9.4
			state = AIState.IDLE
		"echo_guest":
			max_hp = 67.0; move_speed = 3.95; attack_damage = 15.0; attack_range = 2.9; vision_range = 7.0; hearing_mult = 2.15
		"observer":
			max_hp = 120.0; move_speed = 4.9; attack_damage = 26.0; attack_range = 2.0; vision_range = 18.0
		"boss_chief_auditor":
			is_boss = true
			max_hp = 460.0; move_speed = 2.65; attack_damage = 24.0; attack_range = 3.6; vision_range = 36.0
			state = AIState.CHASE
	hp = max_hp


func _ready() -> void:
	collision_layer = 4 # Enemy layer
	collision_mask = 1 | 2
	add_to_group("enemies")

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.88 if is_boss else (0.36 if enemy_kind in ["hedge_guest","echo_guest"] else 0.43)
	cap.height = {
		"boss_chief_auditor":3.25,"auditor":2.04,"ceiling_stalker":2.52,"mimic":1.51,
		"observer":2.15,"hedge_guest":1.04,"echo_guest":1.06
	}.get(enemy_kind,1.85)
	floor_snap_length=0.25
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)

	_nav_agent = NavigationAgent3D.new()
	_nav_agent.path_desired_distance = 0.65
	_nav_agent.target_desired_distance = 1.2
	add_child(_nav_agent)

	_load_enemy_model()
	_build_telegraph_ring()
	_voice = Voice.new()
	_voice.configure(enemy_kind, position)
	add_child(_voice)

	if is_boss:
		emit_signal("boss_hp_changed", hp, max_hp, boss_phase, boss_shield_active)


func _load_enemy_model() -> void:
	_visual=Sculpture.new()
	_visual.name="DreamSculpture"
	add_child(_visual)
	_visual.build(enemy_kind)


func _build_telegraph_ring() -> void:
	_telegraph_ring=MeshInstance3D.new()
	var plane:=PlaneMesh.new();plane.size=Vector2(2.0,2.0)
	_telegraph_ring.mesh=plane
	_telegraph_ink=ShaderMaterial.new();_telegraph_ink.shader=STAIN
	_telegraph_ring.material_override=_telegraph_ink
	_telegraph_ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph_ring.position.y=0.044
	_telegraph_ring.hide()
	add_child(_telegraph_ring)
	if enemy_kind in ["echo_guest","ceiling_stalker"] or is_water_invisible:
		_attack_ground_ring=MeshInstance3D.new()
		_attack_ground_ring.mesh=plane
		_attack_ground_ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ripple:=ShaderMaterial.new()
		ripple.shader=STAIN
		ripple.set_shader_parameter("pattern",2.0)
		_attack_ground_ring.material_override=ripple
		_attack_ground_ring.position.y=0.051
		_attack_ground_ring.hide()
		add_child(_attack_ground_ring)


func _physics_process(delta: float) -> void:
	_voice.tick_impact(delta)
	if state == AIState.DEAD:
		_death_clock += delta
		if _death_clock < 1.75:
			_visual.animate(delta,"Death",0.0,true,0.0,false,0.0,0.0,false)
		return

	_noise_impulse=move_toward(_noise_impulse,0.0,delta*.85)
	_attack_cooldown = max(0.0, _attack_cooldown - delta)
	if _hit_flash > 0.0:
		_hit_flash = max(0.0, _hit_flash - delta * 4.5)
		# Sculptural paint animates its own per-instance material below.

	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = -0.1

	if _player == null or not is_instance_valid(_player):
		_voice.silence()
		move_and_slide()
		return

	# Observer anomaly rule: FREEZES completely when player looks directly at it!
	if enemy_kind == "observer" and _player.has_method("is_looking_at_point"):
		var watched: bool = _player.is_looking_at_point(global_position + Vector3(0.0, 1.35, 0.0), 46.0, 22.0)
		if watched:
			_voice.tick(delta,_player,false,true,false,_listen_posture)
			state = AIState.FROZEN
			velocity.x = 0.0
			velocity.z = 0.0
			_telegraph_ring.visible = false
			_visual.animate(delta,"Frozen",0.0,true,0.0,false,0.0,_hit_flash,false)
			move_and_slide()
			return
		elif state == AIState.FROZEN:
			state = AIState.CHASE

	var dist := global_position.distance_to(_player.global_position)
	var concealed := enemy_kind in ["mimic","hedge_guest"] and not _mimic_revealed
	_voice.tick(delta,_player,state in [AIState.IDLE,AIState.PATROL,AIState.INVESTIGATE,AIState.CHASE],false,concealed,_listen_posture)

	# An idle potted rosette gives a physical rustle before opening. The
	# flashlight reveals it from farther away only when actually aimed at it.
	if enemy_kind in ["mimic","hedge_guest"] and not _mimic_revealed:
		var plant:=enemy_kind=="hedge_guest"
		var threshold:=3.5 if plant else 3.25
		var identified:bool=false
		if plant and GameState.flashlight_on and _player.has_method("is_looking_at_point"):
			identified=_player.is_looking_at_point(global_position+Vector3.UP*.60,23.0,8.5)
		if (dist<threshold and _can_see_player(dist)) or identified:
			_shadow_tell=move_toward(_shadow_tell,1.0,delta*(1.60 if identified else 1.15))
		else:
			_shadow_tell=move_toward(_shadow_tell,0.0,delta*.85)
		if _shadow_tell>=1.0:
			_reveal_disguise()
		else:
			velocity.x=0.0;velocity.z=0.0
			_visual.animate(delta,"Idle",_shadow_tell,false,0.0,false,0.0,_hit_flash,false)
			move_and_slide()
			return

	_listen_posture=move_toward(_listen_posture,1.0 if state in [AIState.IDLE,AIState.PATROL,AIState.INVESTIGATE] else 0.0,delta*2.0)
	var has_warning:=state in [AIState.TELEGRAPH,AIState.ATTACK]
	if is_water_invisible and _visual:
		_visual.visible=dist<3.1 or _hit_flash>0.05 or has_warning
	if _attack_ground_ring:
		if enemy_kind=="echo_guest" or is_water_invisible:
			_attack_ground_ring.visible=dist<15.0 and not has_warning and (_noise_impulse>.08 or velocity.length_squared()>.1)
			_pulse_meter=fmod(_pulse_meter+delta*.53,1.0)
			_attack_ground_ring.scale=Vector3(lerpf(.6,2.0,_pulse_meter),1.0,lerpf(.6,2.0,_pulse_meter))
			(_attack_ground_ring.material_override as ShaderMaterial).set_shader_parameter("linger",_pulse_meter)
		elif enemy_kind=="ceiling_stalker":
			_attack_ground_ring.visible=state==AIState.INVESTIGATE and dist<11.0 and _noise_impulse>.1
			_attack_ground_ring.scale=Vector3(1.10+_noise_impulse,1,1.10+_noise_impulse)
			(_attack_ground_ring.material_override as ShaderMaterial).set_shader_parameter("linger",1.0-_noise_impulse)

	match state:
		AIState.PATROL, AIState.IDLE:
			_do_patrol(delta, dist)
		AIState.INVESTIGATE:
			_do_investigate(delta, dist)
		AIState.CHASE:
			_do_chase(delta, dist)
		AIState.TELEGRAPH:
			_do_telegraph(delta, dist)
		AIState.ATTACK:
			_do_attack(delta)
		AIState.STAGGER:
			_state_timer -= delta
			velocity.x = lerp(velocity.x, 0.0, delta * 8.0)
			velocity.z = lerp(velocity.z, 0.0, delta * 8.0)
			if _state_timer <= 0.0:
				state = AIState.CHASE

	var tension:=clampf(1.0-_state_timer/_warning_total,0.0,1.0) if state==AIState.TELEGRAPH else 0.0
	_visual.animate(delta,_current_anim,tension,_mimic_revealed,_listen_posture,state==AIState.ATTACK,
		0.75 if enemy_kind=="echo_guest" and not has_warning else 0.0,_hit_flash,boss_shield_active)
	move_and_slide()


func _reveal_disguise() -> void:
	_mimic_revealed=true
	state=AIState.CHASE
	_attack_cooldown=.49 if enemy_kind=="hedge_guest" else .35
	_voice.event(Voice.ALERT,_player)
	if enemy_kind=="mimic":
		GameState.emit_signal("message_logged","文件柜的抽屉在呼吸。")


func _do_patrol(delta: float, dist_to_player: float) -> void:
	if _can_see_player(dist_to_player):
		state = AIState.CHASE
		_voice.event(Voice.ALERT,_player)
		return
	var target := patrol_points[_patrol_idx]
	if global_position.distance_to(target) < 1.2:
		_patrol_idx = (_patrol_idx + 1) % patrol_points.size()
	_move_toward_target(target, move_speed * 0.58, delta)
	_play_anim("Walk", 0.14, true, 0.85)


func _do_investigate(delta: float, dist_to_player: float) -> void:
	if _can_see_player(dist_to_player):
		state = AIState.CHASE
		return
	_state_timer -= delta
	if global_position.distance_to(_investigate_pos) < 1.3 or _state_timer <= 0.0:
		state = AIState.PATROL
		return
	_move_toward_target(_investigate_pos, move_speed * 0.82, delta)
	_play_anim("Walk", 0.12, true, 1.05)


func _do_chase(delta: float, dist: float) -> void:
	if is_boss:
		_boss_shockwave_cooldown -= delta
		if _boss_shockwave_cooldown <= 0.0 and dist<12.0 and _attack_cooldown<=0.0 and _can_see_player(dist):
			_boss_shockwave_cooldown=7.2 if boss_phase<3 else 5.1
			_start_warning(2,0.99 if boss_phase<3 else 0.78,6.00)
			return
	if dist<=attack_range and _attack_cooldown<=0.0 and _can_see_player(dist):
		var leap:=enemy_kind in ["ceiling_stalker","hedge_guest","echo_guest"]
		_start_warning(1 if leap else 0,.80 if enemy_kind=="hedge_guest" else (.72 if is_boss else .57),
			4.65 if enemy_kind=="hedge_guest" else (4.38 if leap else attack_range*1.20))
		return
	if not is_boss and dist>vision_range*1.90:
		state=AIState.PATROL
		return
	var spd:=move_speed*(1.19 if is_boss and boss_phase==3 else 1.0)
	_move_toward_target(_player.global_position,spd,delta)
	_play_anim("Walk")


func _start_warning(mode:int,duration:float,radius:float) -> void:
	_strike_kind=mode;_warning_total=duration
	_pulse_spent=false;_state_timer=duration
	var offset:=_player.global_position-global_position
	offset.y=0.0
	_strike_direction=offset.normalized() if offset.length_squared()>.0025 else -global_basis.z
	_face_point(global_position+_strike_direction,1.0)
	_telegraph_ring.scale=Vector3(radius,1,radius)
	_telegraph_ring.show()
	_telegraph_ink.set_shader_parameter("pattern",float(mode))
	_telegraph_ink.set_shader_parameter("progress",0.0)
	_telegraph_ink.set_shader_parameter("linger",0.0)
	velocity.x=0.0;velocity.z=0.0
	state=AIState.TELEGRAPH
	_play_anim("Shockwave" if mode==2 else "Attack")
	_voice.event(Voice.WARN,_player,1.25 if mode==2 else 1.0)


func _do_telegraph(delta: float, _dist: float) -> void:
	velocity.x=move_toward(velocity.x,0,delta*12)
	velocity.z=move_toward(velocity.z,0,delta*12)
	_state_timer-=delta
	var pct:=clampf(1.0-_state_timer/_warning_total,0.0,1.0)
	_telegraph_ink.set_shader_parameter("progress",pct)
	if _state_timer<=0.0:
		state=AIState.ATTACK
		_state_timer=.82 if _strike_kind==2 else (.35 if _strike_kind==1 else .38)
		_attack_cooldown=1.48 if not is_boss else (1.53 if boss_phase<3 else 1.21)
		if _strike_kind==0:
			_apply_strike(attack_range*1.20)
		if _strike_kind!=2:_telegraph_ring.hide()


func _apply_strike(radius:float, require_arc:=false, radial_band:=false) -> void:
	if _pulse_spent or not _player.has_method("take_damage"):return
	var diff:=_player.global_position-global_position
	if absf(diff.y)>1.5:return
	diff.y=0
	var dist:=diff.length()
	if radial_band:
		if absf(dist-radius)>.68:return
	elif dist>radius:return
	if require_arc and dist>.45 and _strike_direction.dot(diff.normalized())<.56:return
	if not _can_see_player(dist):return
	_pulse_spent=true
	var kb:=diff.normalized()*(6.3 if is_boss else 3.8)
	kb.y=.87 if is_boss else .54
	_player.take_damage(attack_damage,kb,12.0 if is_boss else 8.0)


func _do_attack(delta: float) -> void:
	if _strike_kind==1:
		var speed:=8.6 if enemy_kind=="hedge_guest" else 7.8
		velocity.x=_strike_direction.x*speed
		velocity.z=_strike_direction.z*speed
		_apply_strike(1.62,true)
	elif _strike_kind==2:
		var pct:=clampf(1.0-_state_timer/.82,0.0,1.0)
		_telegraph_ink.set_shader_parameter("linger",pct)
		_apply_strike(lerpf(.36,6.0,pct),false,true)
	_state_timer-=delta
	if _state_timer<=0:
		_telegraph_ring.hide()
		velocity.x=0.0;velocity.z=0.0
		state=AIState.CHASE


func _move_toward_target(target_pos: Vector3, spd: float, delta: float) -> void:
	_path_clock-=delta
	var next_pt:=target_pos
	if NavigationServer3D.map_get_iteration_id(_nav_agent.get_navigation_map())>0:
		if _path_clock<=0.0 and _navigated_to.distance_squared_to(target_pos)>.34:
			_path_clock=.29
			_navigated_to=target_pos
			_nav_agent.target_position=target_pos
		next_pt=_nav_agent.get_next_path_position()
	var dir := next_pt - global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		dir = target_pos - global_position
		dir.y = 0.0
	if dir.length() > 0.05:
		dir = dir.normalized()
		velocity.x = lerp(velocity.x, dir.x * spd, 1.0 - exp(-8.0 * delta))
		velocity.z = lerp(velocity.z, dir.z * spd, 1.0 - exp(-8.0 * delta))
		_face_point(global_position + dir, delta * 9.0)


func _face_point(pt: Vector3, weight: float) -> void:
	var d := pt - global_position
	d.y = 0.0
	if d.length() > 0.05:
		var target_y := atan2(-d.x, -d.z)
		rotation.y = lerp_angle(rotation.y, target_y, clampf(weight, 0.0, 1.0))


func _can_see_player(dist: float) -> bool:
	var eff_range := vision_range * (1.28 if GameState.flashlight_on else 1.0)
	if dist > eff_range:
		return false
	var origin := global_position + Vector3(0.0, 0.87 if enemy_kind in ["hedge_guest","echo_guest"] else 1.4, 0.0)
	var target := _player.global_position + Vector3(0.0, 1.1, 0.0)
	var q := PhysicsRayQueryParameters3D.create(origin, target, 1)
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	return res.is_empty()


func hear_noise(noise_pos: Vector3, noise_radius: float) -> void:
	if state == AIState.DEAD or state == AIState.FROZEN:
		return
	if global_position.distance_to(noise_pos) <= noise_radius * hearing_mult:
		if enemy_kind in ["mimic","hedge_guest"] and not _mimic_revealed:
			if enemy_kind=="hedge_guest": _shadow_tell=minf(.43,_shadow_tell+.10)
			return
		_noise_impulse=1.0
		_investigate_pos = noise_pos
		if state in [AIState.IDLE, AIState.PATROL]:
			state = AIState.INVESTIGATE
			_state_timer = 7.0
			if enemy_kind in ["ceiling_stalker","echo_guest"]:
				_voice.event(Voice.ALERT,_player,.86)


func on_power_restored() -> void:
	if not is_boss:
		vision_range *= 0.72
		move_speed *= 0.88


func on_boss_breaker_tripped() -> void:
	if not is_boss or not boss_shield_active:
		return
	boss_breakers_remaining = max(0, boss_breakers_remaining - 1)
	if boss_breakers_remaining <= 0:
		boss_shield_active = false
		state = AIState.STAGGER
		_state_timer = 3.2
		_play_anim("Hurt", 0.08, false, 0.85)
		_voice.event(Voice.PHASE,_player,.84)
		GameState.emit_signal("dialogue_requested", "系统警报", "审计官力场过载！中央核心已暴露 — 立即攻击！", 4.0)
		emit_signal("boss_hp_changed", hp, max_hp, boss_phase, boss_shield_active)
	else:
		GameState.emit_signal("message_logged", "断路器过载成功！剩余配电箱：%d" % boss_breakers_remaining)


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO, is_ranged: bool = false) -> void:
	if state == AIState.DEAD or amount<=0.0 or not is_finite(amount):
		return
	if enemy_kind in ["mimic","hedge_guest"] and not _mimic_revealed:
		_reveal_disguise()

	var final_dmg := amount
	if is_boss and boss_shield_active:
		final_dmg *= 0.15
		GameState.emit_signal("message_logged", "力场减伤！请拉下大厅四周的配电断路器来破除护盾！")

	var cutoff := 0.0
	if is_boss and boss_phase==1:
		cutoff=max_hp*.66
	elif is_boss and boss_shield_active:
		cutoff=max_hp*.31
	var previous_hp:=hp
	hp=maxf(cutoff,hp-final_dmg)
	if hp<previous_hp:
		_voice.impact(_player,previous_hp-hp)
	_hit_flash = 1.0
	velocity += knockback * (0.25 if is_boss else 1.0)

	# Boss multi-phase transitions!
	if is_boss:
		var ratio := hp / max_hp
		if boss_phase == 1 and ratio <= 0.661:
			boss_phase = 2
			boss_shield_active = true
			boss_breakers_remaining = 3
			_voice.event(Voice.PHASE,_player,1.12)
			GameState.emit_signal("dialogue_requested", "第十层审计官", "【第二阶段：停电协议】审计官展开建筑力场！拉下大厅三个配电断路器使核心过载！", 6.5)
		elif boss_phase == 2 and ratio <= 0.30 and not boss_shield_active:
			boss_phase = 3
			_voice.event(Voice.PHASE,_player,1.28)
			GameState.emit_signal("dialogue_requested", "第十层审计官", "【第三阶段：空间坍缩】审计官进入狂暴模式！注意地面红圈震荡预兆！", 5.5)
		emit_signal("boss_hp_changed", hp, max_hp, boss_phase, boss_shield_active)

	if hp <= 0.0:
		_finish_defeat()
	elif not is_boss and not is_ranged and state != AIState.FROZEN:
		state = AIState.STAGGER
		_state_timer = 0.42
		_telegraph_ring.visible = false
		_play_anim("Hurt", 0.05, false, 1.1)
	elif state in [AIState.IDLE, AIState.PATROL, AIState.INVESTIGATE]:
		state = AIState.CHASE


## Resolve a scripted game defeat without ordinary damage or phase gates.
## The actor still runs the same collision cleanup, animation and progression signal.
func defeat() -> void:
	if state == AIState.DEAD:
		return
	if enemy_kind in ["mimic","hedge_guest"] and not _mimic_revealed:
		_reveal_disguise()
	hp = 0.0
	_hit_flash = 1.0
	if is_boss:
		boss_shield_active = false
		boss_breakers_remaining = 0
		boss_hp_changed.emit(hp, max_hp, boss_phase, false)
	_finish_defeat()


func _finish_defeat() -> void:
	state = AIState.DEAD
	_telegraph_ring.visible = false
	_voice.silence()
	collision_layer = 0
	_play_anim("Death", 0.08, false, 1.0)
	if is_boss:
		boss_defeated.emit(self)
	else:
		get_tree().create_timer(4.5).timeout.connect(queue_free)


func _play_anim(aname: String, _blend: float = 0.1, _loop: bool = true, _speed: float = 1.0) -> void:
	_current_anim=aname

