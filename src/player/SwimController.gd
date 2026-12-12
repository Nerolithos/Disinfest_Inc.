extends RefCounted
## A per-floor movement mode. Dry areas never consume oxygen or capture Space/C.
const MAX_AIR := 20.0
const MOUTH_AT := 1.32
const SWIM_SPEED := 3.15
const VERTICAL_SPEED := 1.58
const REFILL := 11.0
var field: Node3D
var air := MAX_AIR
var swimming := false
var submerged := false
var drown_clock := 0.0
var ripple_clock := 0.0
var age := 0.0
var saved_motion := CharacterBody3D.MOTION_MODE_GROUNDED
var saved_snap := 0.3
var saved_height := 1.52
var saved_shape_y := .76
var saved_crouch := false

func _init(volume:Node3D) -> void:
	field=volume

func reset(player) -> void:
	if swimming:_leave(player)
	air=MAX_AIR;submerged=false;drown_clock=0.0

func step(player, dt:float) -> bool:
	if not is_instance_valid(field):
		if swimming:_leave(player)
		return false
	var p:Vector3=player.global_position
	var wet:bool=field.wet_column(p) and p.y<field.LEVEL+.08 and p.y>-.22
	if not wet:
		if swimming:_leave(player)
		_breathe(player,dt,false)
		return false
	if not swimming:_enter(player)
	age+=dt
	var seam:Vector2=Input.get_vector("move_left","move_right","move_forward","move_back")
	var basis:Basis=player.camera_rig.get_move_basis() if player.camera_rig else Basis.IDENTITY
	var path:=basis*Vector3(seam.x,0,seam.y)
	var top:float=field.LEVEL-MOUTH_AT+.12
	var ascend:=Input.is_action_pressed("dodge") or Input.is_physical_key_pressed(KEY_SPACE)
	var dive:=Input.is_action_pressed("crouch") or Input.is_physical_key_pressed(KEY_C) or Input.is_physical_key_pressed(KEY_CTRL)
	var vertical_goal:=0.0
	if ascend and not dive:
		vertical_goal=minf(VERTICAL_SPEED,maxf(0.0,(top-p.y)*4.6))
	elif dive and not ascend:
		vertical_goal=-VERTICAL_SPEED
	# Near the surface, a small hysteresis keeps bobbing from interrupting breaths.
	elif p.y>top-.11:
		vertical_goal=clampf((top-p.y)*3.2,-.26,.26)
	var intent:=path*SWIM_SPEED
	intent.y=vertical_goal
	player.velocity=player.velocity.lerp(intent,1.0-exp(-dt*5.5))
	player.move_and_slide()
	var v:Vector3=player.get_real_velocity()
	var planar_speed:=Vector2(v.x,v.z).length()
	var first:bool=player.camera_rig and player.camera_rig.current_mode==0
	if first:
		player._visual_root.rotation.y=player.camera_rig.yaw
	elif path.length_squared()>.025:
		player._visual_root.rotation.y=lerp_angle(player._visual_root.rotation.y,atan2(-path.x,-path.z),1.0-exp(-dt*7.8))
	# Keep the capsule vertical for real door/railing collision. The visible
	# character inclines independently and kicks without land footsteps.
	var target_pitch:=0.0 if first else minf(.35,planar_speed*.11)
	player._visual_root.rotation.x=lerpf(player._visual_root.rotation.x,target_pitch,1.0-exp(-dt*5.0))
	player._visual_root.position.y=0.0 if first else sin(age*5.3)*.027
	player._play_anim("Swim",.12,true,clampf(.62+planar_speed*.19+absf(v.y)*.12,.55,1.3))
	player.attack_cooldown=maxf(0.0,player.attack_cooldown-dt)
	player.action_lock_timer=maxf(0.0,player.action_lock_timer-dt)
	player.adrenaline_timer=maxf(0.0,player.adrenaline_timer-dt)
	if player._muzzle_light.light_energy>0.01:
		player._muzzle_light.light_energy=maxf(0.0,player._muzzle_light.light_energy-dt*28.0)
	player._update_flashlight(dt)
	player._update_nearest_interactable()
	if player.camera_rig:player.camera_rig.update_camera(dt,0.0,false)
	ripple_clock-=dt
	if ripple_clock<=0.0 and planar_speed>1.0:
		ripple_clock=.76
		player.play_swim_foley(-22.0 if submerged else -13.0)
	_breathe(player,dt,true)
	return true

func _breathe(player, dt:float, in_water:bool) -> void:
	var head:Vector3=player.global_position+Vector3.UP*MOUTH_AT
	var old:=submerged
	submerged=not field.can_breathe_at(head) if in_water else false
	if submerged:
		air=maxf(0.0,air-dt)
		if air<=0.0:
			drown_clock+=dt
			if drown_clock>=.85:
				drown_clock-=.85
				player.take_damage(12.0,Vector3.ZERO,3.0)
	else:
		air=minf(MAX_AIR,air+dt*REFILL)
		drown_clock=0.0
		if old and air<MAX_AIR-1.0:
			player.play_swim_foley(-13.0)
	field.update_effects(air,MAX_AIR,submerged,in_water,player.camera_rig.get_camera() if player.camera_rig else null)

func _enter(player) -> void:
	swimming=true
	saved_motion=player.motion_mode;saved_snap=player.floor_snap_length
	saved_crouch=player.is_crouching
	var cap:=player._collider.shape as CapsuleShape3D
	saved_height=cap.height;saved_shape_y=player._collider.position.y
	cap.height=1.24;player._collider.position.y=.62
	player.motion_mode=CharacterBody3D.MOTION_MODE_FLOATING
	player.floor_snap_length=0.0
	player.is_crouching=false
	if player._standard_motion:player._standard_motion.set_crouching(false)
	player._cancel_dash_chain()
	if player.has_method("cancel_rifle_scope"):player.cancel_rifle_scope()

func _leave(player) -> void:
	swimming=false
	player.motion_mode=saved_motion;player.floor_snap_length=saved_snap
	player.is_crouching=saved_crouch
	var cap:=player._collider.shape as CapsuleShape3D
	cap.height=saved_height
	player._collider.position.y=saved_shape_y
	player._visual_root.rotation.x=0.0
	player._visual_root.position.y=0.0
	player.velocity.y=minf(player.velocity.y,0.0)
	player._play_anim("Crouch_Idle" if saved_crouch else "Idle")
