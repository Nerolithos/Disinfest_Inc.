extends AudioStreamPlayer3D
## A mouth-sized positional emitter, carried by each monster. Never a music channel.
## Ambient tells yield to attack timing; reserve one voice per monster and a couple
## of incidental sounds for the entire floor, not a new DSP node for every breath.
signal cue_started(event: StringName, family: StringName, variant: int, applied_db: float)
const BANK = preload("res://src/enemies/EnemyVoiceBank.gd")
const PRESENCE := &"presence"
const ALERT := &"alert"
const HURT := &"hurt"
const IMPACTS := {
	&"audit": [
		preload("res://assets/audio/creatures/impact/audit_0.wav"),
		preload("res://assets/audio/creatures/impact/audit_1.wav"),
	],
	&"spider": [
		preload("res://assets/audio/creatures/impact/spider_0.wav"),
		preload("res://assets/audio/creatures/impact/spider_1.wav"),
	],
	&"cabinet": [
		preload("res://assets/audio/creatures/impact/cabinet_0.wav"),
		preload("res://assets/audio/creatures/impact/cabinet_1.wav"),
	],
	&"observer": [
		preload("res://assets/audio/creatures/impact/observer_0.wav"),
		preload("res://assets/audio/creatures/impact/observer_1.wav"),
	],
	&"hedge": [
		preload("res://assets/audio/creatures/impact/hedge_0.wav"),
		preload("res://assets/audio/creatures/impact/hedge_1.wav"),
	],
	&"echo": [
		preload("res://assets/audio/creatures/impact/echo_0.wav"),
		preload("res://assets/audio/creatures/impact/echo_1.wav"),
	],
	&"chief": [
		preload("res://assets/audio/creatures/impact/chief_0.wav"),
		preload("res://assets/audio/creatures/impact/chief_1.wav"),
	],
}
const WARN := &"warn"
const PHASE := &"phase"
const EMITTER_GROUP := &"enemy_voice_emitters"
const SPEC := {
	"auditor": [&"audit", 12.5, -14.0, 6.0, 11.0, 1.36],
	"ceiling_stalker": [&"spider", 16.5, -10.5, 3.6, 6.9, 2.21],
	"mimic": [&"cabinet", 8.8, -12.8, 8.8, 14.0, .90],
	"observer": [&"observer", 13.5, -10.6, 6.2, 10.6, 1.50],
	"hedge_guest": [&"hedge", 9.4, -12.1, 5.4, 9.7, .58],
	"echo_guest": [&"echo", 12.2, -11.2, 4.9, 8.2, .53],
	"boss_chief_auditor": [&"chief", 18.2, -12.1, 7.4, 11.3, 1.83],
}
var family: StringName = &"audit"
var _spec: Array = SPEC["auditor"]
var _rng := RandomNumberGenerator.new()
var _pause_left := 0.0
var _voice_left := 0.0
var _priority := -1
var _mix_db := -60.0
var _open_db := -18.0
var _sampled_occlusion := false
var _ear_check := 0.0
var _rear_time := 0.0
var _rear_armed := false
var _attenuating_out := false
var _last_index := {}
var _playback_enabled := true
var _impact_source: AudioStreamPlayer3D
var _impact_left := 0.0
var _impact_retry := 0.0
var _impact_variant := -1
var _impact_rng := RandomNumberGenerator.new()

func configure(kind: String, spawn: Vector3) -> void:
	_spec = SPEC.get(kind,SPEC["auditor"])
	family = _spec[0]
	_rng.seed = hash(spawn) ^ hash(kind) ^ 4093187
	_impact_rng.seed = hash(spawn) ^ hash(kind) ^ 5941919
	_pause_left = _rng.randf_range(.97,3.47)
	# A fresh rear detection already has a small reaction time of its own.
	if family == &"observer": _pause_left = 0.0
	name = "CreatureVoice"
	position.y = _spec[5]
	bus = &"Master"
	max_distance = 25.0 if family==&"chief" else 20.0
	unit_size = 4.1
	max_db = -4.0
	attenuation_model = ATTENUATION_INVERSE_DISTANCE
	attenuation_filter_cutoff_hz = 6200.0
	attenuation_filter_db = -12.0
	doppler_tracking = DOPPLER_TRACKING_DISABLED
	_playback_enabled = DisplayServer.get_name()!="headless"

func _ready() -> void:
	add_to_group(EMITTER_GROUP)
	# A short body impact must not restart a mouth/footstep cue or steal a
	# combat warning. Keep a second reusable positional player, not node churn.
	_impact_source=AudioStreamPlayer3D.new()
	_impact_source.name="CreatureImpact"
	_impact_source.position.y=-.23
	_impact_source.max_distance=17.0 if family==&"chief" else 13.0
	_impact_source.unit_size=3.8
	_impact_source.max_db=-4.0
	_impact_source.attenuation_model=ATTENUATION_INVERSE_DISTANCE
	_impact_source.attenuation_filter_db=-14.0
	add_child(_impact_source)


func tick_impact(delta:float) -> void:
	_impact_left=maxf(0.0,_impact_left-delta)
	_impact_retry=maxf(0.0,_impact_retry-delta)


func impact(listener:Node3D, lost_hp:float) -> void:
	if lost_hp<=0.0 or _impact_retry>0.0 or not is_instance_valid(listener):
		return
	if global_position.distance_to(listener.global_position)>_impact_source.max_distance:
		return
	var simultaneous:=0
	for e in get_tree().get_nodes_in_group(EMITTER_GROUP):
		if e!=self and e._impact_left>0:
			simultaneous+=1
			if simultaneous>=3:return
	var options:Array=IMPACTS[family]
	var next:=_impact_rng.randi_range(0,options.size()-1)
	if next==_impact_variant and options.size()>1:next=(next+1)%options.size()
	_impact_variant=next
	var clip: AudioStream=options[next]
	var open:=_has_clear_sound(listener)
	var gain:=(-9.8 if family==&"chief" else -11.4)+lerpf(-2.0,1.8,clampf(lost_hp/55.0,0,1))
	gain-=float(simultaneous)*2.25
	if not open:gain-=17.0
	_impact_source.attenuation_filter_cutoff_hz=5900.0 if open else 950.0
	_impact_source.volume_db=gain
	_impact_source.pitch_scale=_impact_rng.randf_range(.94,1.06)
	_impact_source.bus=bus
	_impact_source.stream=clip
	_impact_left=clip.get_length()/_impact_source.pitch_scale
	_impact_retry=maxf(_impact_left,_impact_rng.randf_range(.28,.39))
	if _playback_enabled:_impact_source.play()
	cue_started.emit(HURT,family,next,gain)


## Use the same projected aim as the observer mechanic. Overhead instead follows
## the avatar's actual heading; the compass direction of the map isn't her gaze.
func _player_forward(player: Node3D) -> Vector3:
	var rig: Node3D
	# Real players expose these fields; editor fixtures may have only a transform.
	if player.has_method("is_looking_at_point"):
		rig = player.get("camera_rig") as Node3D
		if is_instance_valid(rig):
			if int(rig.get("current_mode")) != CameraRig.Mode.ISOMETRIC and rig.has_method("get_aim_forward"):
				return rig.call("get_aim_forward")
			var avatar := player.get("_visual_root") as Node3D
			if is_instance_valid(avatar):return -avatar.global_basis.z
	return -player.global_basis.z

func rear_can_laugh(player: Node3D) -> bool:
	if not is_instance_valid(player): return false
	var off := global_position-player.global_position
	var fwd := _player_forward(player)
	off.y=0.0;fwd.y=0.0
	if off.length_squared()<2.25 or fwd.length_squared()<.1:return false
	if fwd.normalized().dot(off.normalized()) > -.28:return false
	return _has_clear_sound(player)

func _has_clear_sound(player: Node3D) -> bool:
	var origin:=player.global_position + Vector3.UP*1.36
	var query:=PhysicsRayQueryParameters3D.create(origin,global_position,1)
	query.hit_from_inside=true
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _presence_busy() -> bool:
	var voices:=0
	for v in get_tree().get_nodes_in_group(EMITTER_GROUP):
		if v!=self and v._voice_left>0.0 and v._priority in [0,1] and not v._attenuating_out:
			voices+=1
			if voices>=2:return true
	return false

## Called by EnemyBase's physics, so the mixer stops making new events in pause.
func tick(delta:float, listener:Node3D, may_murmur:bool, watched:bool, concealed:bool, perched:float) -> void:
	if family==&"spider":position.y=lerpf(.60,2.21,perched)
	_voice_left=maxf(0.0,_voice_left-delta)
	_pause_left=maxf(0.0,_pause_left-delta)
	if not is_instance_valid(listener):
		silence();return
	_ear_check-=delta
	if _ear_check<=0.0:
		_ear_check=.125
		_sampled_occlusion=not _has_clear_sound(listener)
	if _voice_left>0.0:
		var near_db:=_open_db + (-23.0 if _sampled_occlusion else 0.0)
		_mix_db = move_toward(_mix_db,-60.0 if _attenuating_out else near_db,delta*(370.0 if _attenuating_out else 90.0))
		volume_db=_mix_db
		attenuation_filter_cutoff_hz = 1150.0 if _sampled_occlusion else 6200.0
		if _attenuating_out and _mix_db < -51.0:silence()
	if _voice_left<=0.0:
		_priority=-1
		_attenuating_out=false
	var distance:=listener.global_position.distance_to(global_position)
	var listen_range: float = _spec[1]
	if family==&"observer":
		# Away means the rear half of the player's actual heading, not simply
		# outside the freeze cone. An alcove wall must not trigger laughter.
		var rear := not watched and distance<=listen_range and rear_can_laugh(listener)
		if not rear:
			_rear_time=0.0
			_rear_armed=false
			if _priority==0 or watched and _priority==2:_attenuating_out=true
			return
		if not may_murmur:
			_rear_time=0.0
			return
		if not _rear_armed:
			_rear_armed=true
			_rear_time=_rng.randf_range(.30,.57)
		_rear_time=maxf(0.0,_rear_time-delta)
		if _rear_time>0.0:return
	if not may_murmur or concealed or distance>listen_range or _sampled_occlusion:return
	if _pause_left>0.0 or _voice_left>0.0:return
	if _presence_busy():
		_pause_left=_rng.randf_range(.65,1.35)
		return
	_emit(PRESENCE,0,listener,1.0)
	_pause_left=_rng.randf_range(float(_spec[3]),float(_spec[4]))

func event(what: StringName, listener: Node3D, focus := 1.0) -> void:
	if not is_instance_valid(listener):return
	var d:=global_position.distance_to(listener.global_position)
	if d>max_distance:return
	if what==ALERT:
		# Observer laughter is never substituted for a forward-facing alert.
		if family==&"observer" or _pause_left>0.0 or _priority>=1 or _presence_busy():return
		if not _has_clear_sound(listener):return
		_emit(ALERT,1,listener,focus)
		_pause_left=_rng.randf_range(float(_spec[3]),float(_spec[4]))
	elif what==WARN:
		if _priority>=2 and _voice_left>.13:return
		_emit(WARN,2,listener,focus)
		_pause_left=maxf(_pause_left,_rng.randf_range(1.75,2.95))
	elif what==PHASE:
		_emit(PHASE,3,listener,focus)
		_pause_left=maxf(_pause_left,2.95)

func _emit(what:StringName, priority:int, listener:Node3D, focus:float)->void:
	var clip_family:Dictionary=BANK.SOUNDS[family]
	var bucket:=PRESENCE if priority<2 else what
	var variants:Array=clip_family.get(bucket,clip_family[WARN])
	var last:int=_last_index.get(bucket,-1)
	var next:=_rng.randi_range(0,variants.size()-1)
	if next==last and variants.size()>1:next=(next+1)%variants.size()
	_last_index[bucket]=next
	var wave: AudioStream=variants[next]
	if wave==null:return
	pitch_scale=_rng.randf_range(.93,1.085) if priority<2 else _rng.randf_range(.96,1.047)
	_open_db=float(_spec[2])+_rng.randf_range(-1.5,1.0)
	if priority==1:_open_db+=1.5
	elif priority==2:_open_db+=4.2
	elif priority==3:_open_db+=5.4
	_open_db+=2.1*(clampf(focus,.6,1.5)-1.0)
	_sampled_occlusion=not _has_clear_sound(listener)
	_mix_db=_open_db+(-23.0 if _sampled_occlusion else 0.0)
	volume_db=_mix_db
	attenuation_filter_cutoff_hz=1150.0 if _sampled_occlusion else 6200.0
	_voice_left=wave.get_length()/pitch_scale
	_priority=priority
	_attenuating_out=false
	stream=wave
	if _playback_enabled:play()
	cue_started.emit(what,family,next,_mix_db)

func silence() -> void:
	if playing:stop()
	_voice_left=0.0
	_priority=-1
	_attenuating_out=false

func _exit_tree() -> void:
	silence()
	if is_instance_valid(_impact_source) and _impact_source.playing:_impact_source.stop()
	stream=null
