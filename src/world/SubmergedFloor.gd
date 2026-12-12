extends Node3D
## All walkable ground is inundated. Low soffits fill to their underside;
## each tall room has an air pocket, while the stair landing is physically dry.
const LEVEL := 2.14
const CORRIDOR_CEILING := 2.075
const SURFACE := preload("res://shaders/submerged_surface.gdshader")
const BED := preload("res://shaders/submerged_bed.gdshader")
const SURGE := preload("res://shaders/submerged_surge.gdshader")
const OPTICS := preload("res://shaders/submerged_optics.gdshader")
const AIR_HUD := preload("res://src/ui/SwimOxygenHUD.gd")
const FLOATING_KINDS := ["lounge_chair","chair","office_chair","side_chair","office_book","desk_lamp","waste_bin"]
var blueprint: FloorBlueprint
var pawn: Node3D
var stair_in: Node3D
var stair_out: Node3D
var excluded_roof: Array = []
var air_hud: Control
var screen: ColorRect
var screen_material: ShaderMaterial
var floats: Array[Dictionary] = []
var age := 0.0
var wash_count := 0
var wash_time := -1.0
var wash_gate: Node3D
var wave: MeshInstance3D
var spray: GPUParticles3D
var bubbles: GPUParticles3D
var surface_material: ShaderMaterial
var surface_ripples := PackedVector4Array()
var surface_slot := 0
var wake_clock := 0.0
var was_submerged := false
var optics_amount := 0.0

func configure(data:FloorBlueprint, player:Node3D) -> void:
	blueprint=data
	pawn=player

func build(entry:Node3D, egress:Node3D, lane:Array) -> void:
	stair_in=entry;stair_out=egress;excluded_roof=lane
	var layers := CanvasLayer.new()
	layers.name="UnderwaterScreen"
	layers.layer=0
	add_child(layers)
	screen=ColorRect.new()
	screen.mouse_filter=Control.MOUSE_FILTER_IGNORE
	layers.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_material=ShaderMaterial.new()
	screen_material.shader=OPTICS
	screen.material=screen_material
	screen.hide()
	var hud_layer:=CanvasLayer.new()
	hud_layer.name="AirReadout"
	hud_layer.layer=3
	add_child(hud_layer)
	air_hud=AIR_HUD.new()
	hud_layer.add_child(air_hud)
	air_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	air_hud.hide()
	_build_water_and_soffits()
	_pocket_signs()
	bubbles=_particles(35,1.65,false)
	bubbles.emitting=false
	add_child(bubbles)
	if is_instance_valid(stair_in):
		stair_in.fire_door_opening.connect(_surge.bind(stair_in))

func wet_column(p:Vector3) -> bool:
	var tile:=blueprint.world_to_cell(p)
	if blueprint.is_walkable(tile.x,tile.y):
		return true
	# The lower part of the exit throat is also wet, until the stairs rise above it.
	if is_instance_valid(stair_out) and stair_out.door_open:
		var q:=stair_out.to_local(p)
		return absf(q.x)<.81 and q.z>=-.15 and q.z<stair_out.throat_depth+4.9
	return false

func can_breathe_at(p:Vector3) -> bool:
	# The swimming controller passes the position of the breathing point, not the
	# camera position. This remains true in every view, including isometric.
	return not wet_column(p) or p.y >= LEVEL+.055

func is_low_tile(tile:Vector2i) -> bool:
	return blueprint.is_walkable(tile.x,tile.y) and blueprint.get_room_at(tile.x,tile.y)<0 and not (tile in excluded_roof)

func can_float_kind(kind:String) -> bool:
	return kind in FLOATING_KINDS and floats.size()<30

func float_prop(prop:Node3D) -> void:
	var seed_value:=posmod(hash(str(prop.position)+str(blueprint.seed_hash)),1200)
	var phase:=float(seed_value)*.081
	var base:=prop.position
	base.y=LEVEL-.68-float(seed_value%7)*.17
	floats.append({"prop":prop,"base":base,"rot":prop.rotation,"phase":phase})
	prop.position=base
	prop.rotation.x=.15*sin(phase)
	prop.rotation.z=.30*cos(phase)

func update_effects(seconds:float, total:float, head_under:bool, swimming:bool, camera:Camera3D) -> void:
	air_hud.update_air(seconds,total,head_under,swimming)
	if swimming and was_submerged != head_under and is_instance_valid(pawn):
		_mark_water(pawn.global_position)
	was_submerged=head_under
	var wet_view:=is_instance_valid(camera) and wet_column(camera.global_position) and camera.global_position.y<LEVEL+.045
	var depth:=maxf(0.0,LEVEL-camera.global_position.y) if wet_view else 0.0
	var tint_goal:=smoothstep(.012,.27,depth)*clampf(.32+depth*.39,0.0,.95)
	optics_amount=move_toward(optics_amount,tint_goal,get_physics_process_delta_time()*2.9)
	screen.visible=optics_amount>.006
	if screen.visible:
		screen_material.set_shader_parameter("depth_amount",optics_amount)
		screen_material.set_shader_parameter("danger",clampf(1.0-seconds/5.0,0.0,1.0))
	if is_instance_valid(bubbles):
		bubbles.emitting=head_under and is_instance_valid(pawn) and pawn.velocity.length()>.50
		if bubbles.emitting:
			bubbles.global_position=pawn.global_position+Vector3.UP*1.19

func _build_water_and_soffits() -> void:
	var s:=blueprint.cell_size
	var surface:=PlaneMesh.new();surface.size=Vector2(s,s)
	surface.subdivide_width=3;surface.subdivide_depth=3
	surface_material=ShaderMaterial.new();surface_material.shader=SURFACE
	surface_material.render_priority=-1
	surface_ripples.resize(8)
	surface_ripples.fill(Vector4(0,0,0,-1.0))
	surface_material.set_shader_parameter("ripples",surface_ripples)
	var bed:=PlaneMesh.new();bed.size=Vector2(s,s)
	var bed_material:=ShaderMaterial.new();bed_material.shader=BED
	bed_material.render_priority=-3
	var roof:=BoxMesh.new();roof.size=Vector3(s,.21,s)
	var roof_m:=CelMaterialFactory.make_arch_material("metal_plate",Color(.28,.38,.40),Color(.10,.19,.23),Vector2(.48,.46),true,true)
	var roof_body:=StaticBody3D.new()
	roof_body.name="SubmergedCeilingCollision"
	roof_body.collision_layer=1
	add_child(roof_body)
	var shape:=BoxShape3D.new();shape.size=Vector3(s,.22,s)
	var surface_frames:Array[Transform3D]=[]
	var caustic_frames:Array[Transform3D]=[]
	var low_frames:Array[Transform3D]=[]
	for z in range(blueprint.grid_h):
		for x in range(blueprint.grid_w):
			if not blueprint.is_walkable(x,z):
				continue
			var cell:=Vector2i(x,z)
			if cell in excluded_roof:
				continue
			var low:=is_low_tile(cell)
			if not low:
				surface_frames.append(Transform3D(Basis.IDENTITY,blueprint.cell_to_world(cell,LEVEL)))
				caustic_frames.append(Transform3D(Basis.IDENTITY,blueprint.cell_to_world(cell,.009)))
			var at:=blueprint.cell_to_world(cell,(CORRIDOR_CEILING if low else blueprint.ceiling_height)+.11)
			var collider:=CollisionShape3D.new();collider.shape=shape;collider.position=at;roof_body.add_child(collider)
			if low:
				low_frames.append(Transform3D(Basis.IDENTITY,at))
	_batch("ProjectedWaterCaustics",bed,bed_material,caustic_frames)
	_batch("MovingWaterline",surface,surface_material,surface_frames)
	_batch("FloodedLowPlenum",roof,roof_m,low_frames)

func _batch(title:String, mesh:Mesh, material:Material, frames:Array[Transform3D]) -> void:
	if frames.is_empty():return
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=frames.size()
	for i in frames.size():mm.set_instance_transform(i,frames[i])
	var n:=MultiMeshInstance3D.new()
	n.name=title;n.multimesh=mm;n.material_override=material
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)

func _pocket_signs() -> void:
	var paint:=StandardMaterial3D.new()
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color=Color("#94c3b6")
	for r in blueprint.rooms:
		var center:=blueprint.cell_to_world(r["center"],LEVEL+.34)
		var l:=Label3D.new()
		l.name="AirPocketBeacon"
		l.text="↑  AIR POCKET"
		l.font_size=30;l.pixel_size=.0105;l.outline_size=5
		l.modulate=Color("#bbd1c1");l.outline_modulate=Color("#273d46")
		l.billboard=BaseMaterial3D.BILLBOARD_FIXED_Y;l.position=center
		l.alpha_cut=Label3D.ALPHA_CUT_DISCARD
		add_child(l)
		# Twin station markers remain visible from below without obstructing the room.
		for sign_value in [-1.0,1.0]:
			var lamp:=MeshInstance3D.new()
			var block:=BoxMesh.new();block.size=Vector3(.105,.078,.40)
			lamp.mesh=block;lamp.material_override=paint
			lamp.position=center+Vector3(sign_value*.98,-.21,.025)
			lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(lamp)
	if is_instance_valid(stair_out):
		var sign_note:=Label3D.new()
		sign_note.text="DRY LANDING  ↑"
		sign_note.pixel_size=.0085;sign_note.font_size=35;sign_note.outline_size=7
		sign_note.modulate=Color("#e2ca9c")
		sign_note.rotation.y=stair_out.rotation.y
		sign_note.position=to_local(stair_out.to_global(Vector3(0,2.73,-.33)))
		add_child(sign_note)
	if is_instance_valid(stair_in):
		var entry_note:=Label3D.new()
		entry_note.text="FLOODED\nOPEN SLOWLY"
		entry_note.double_sided=false
		entry_note.pixel_size=.0048;entry_note.font_size=34;entry_note.outline_size=7
		entry_note.modulate=Color("#dec6a2")
		entry_note.rotation.y=stair_in.rotation.y+PI
		entry_note.position=to_local(stair_in.to_global(Vector3(0,1.92,.14)))
		add_child(entry_note)

func _particles(count:int, duration:float, burst:bool) -> GPUParticles3D:
	var n:=GPUParticles3D.new()
	n.name="BulkheadSpray" if burst else "SwimmerBubbles";n.amount=count;n.lifetime=duration
	n.one_shot=burst;n.explosiveness=.86 if burst else .12
	n.visibility_aabb=AABB(Vector3(-3,-2,-3),Vector3(6,5,6))
	var settings:=ParticleProcessMaterial.new()
	settings.direction=Vector3(0,.26,1) if burst else Vector3.UP
	settings.gravity=Vector3.DOWN*7.5 if burst else Vector3.UP*.14
	settings.initial_velocity_min=1.9 if burst else .20
	settings.initial_velocity_max=6.0 if burst else .58
	settings.spread=45.0 if burst else 37.0
	settings.scale_min=.45;settings.scale_max=1.08
	var colors:=Gradient.new()
	colors.colors=PackedColorArray([Color(.65,.88,.85,0),Color(.71,.89,.89,.85),Color(.63,.83,.87,.48),Color(.45,.73,.80,0)])
	colors.offsets=PackedFloat32Array([0.0,.09,.70,1.0])
	var ramp:=GradientTexture1D.new();ramp.gradient=colors
	settings.color_ramp=ramp;n.process_material=settings
	var mesh:=SphereMesh.new();mesh.radius=.012 if burst else .013;mesh.height=mesh.radius*2.0
	mesh.radial_segments=6;mesh.rings=4
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("#a5d0c9");mat.vertex_color_use_as_albedo=true
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material=mat;n.draw_pass_1=mesh
	n.emitting=false
	return n

func _surge(gate:Node3D) -> void:
	if wash_count>0:return
	wash_count+=1;wash_gate=gate;wash_time=0.0
	_mark_water(gate.to_global(Vector3(0,LEVEL,-.92)),.92)
	AudioManager.play_footstep("water",gate.global_position,-2.5)
	if is_instance_valid(pawn) and pawn.global_position.distance_to(gate.global_position)<2.8:
		var out:=gate.global_basis.z.normalized()
		pawn.velocity+=out*2.85
		if pawn.camera_rig:pawn.camera_rig.add_shake(.29)
	# A travelling sheet rises from the jamb and falls into the vestibule.
	wave=MeshInstance3D.new();wave.name="WaterSurgeCurtain"
	var model:=PlaneMesh.new();model.size=Vector2(1.55,1.54);model.subdivide_depth=7;model.subdivide_width=22
	wave.mesh=model
	var wet:=ShaderMaterial.new();wet.shader=SURGE
	wave.material_override=wet;wave.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(wave)
	wave.position=Vector3(0,1.0,.09);wave.rotation.x=PI*.40
	spray=_particles(110,1.21,true)
	gate.add_child(spray);spray.position=Vector3(0,.70,.10)
	spray.restart();spray.emitting=true
	GameState.emit_signal("message_logged","积水冲出门缝。上方有空气：Space 上浮，C / Ctrl 下潜。")

func _mark_water(at:Vector3, strength:float=.52) -> void:
	if surface_ripples.is_empty():return
	surface_ripples[surface_slot]=Vector4(at.x,strength,at.z,.01)
	surface_slot=(surface_slot+1)%surface_ripples.size()

func _tick_surface(delta:float) -> void:
	wake_clock=maxf(0.0,wake_clock-delta)
	if wake_clock<=0.0 and is_instance_valid(pawn):
		var pos:=pawn.global_position
		var pace:=Vector2(pawn.velocity.x,pawn.velocity.z).length()
		if pace>.8 and pos.y>.47 and pos.y<LEVEL and wet_column(pos):
			_mark_water(pos,.37)
			wake_clock=.36
	var dirty:=false
	for i in surface_ripples.size():
		if surface_ripples[i].w>0.0:
			var r:=surface_ripples[i]
			r.w+=delta
			if r.w>2.4:r.w=-1.0
			surface_ripples[i]=r
			dirty=true
	if dirty:surface_material.set_shader_parameter("ripples",surface_ripples)

func _process(delta:float) -> void:
	age+=delta
	_tick_surface(delta)
	for spec in floats:
		var obj:=spec.prop as Node3D
		if not is_instance_valid(obj):continue
		var phase:float=spec.phase;var base:Vector3=spec.base;var orient:Vector3=spec.rot
		var t:=age*.81+phase
		obj.position=base+Vector3(.25*sin(t*.78),.17*sin(t*1.21),.27*cos(t*.70))
		obj.rotation=orient+Vector3(.17*sin(t),.20*sin(t*.5),.32*cos(t*.72))
	if wash_time<0.0:return
	wash_time+=delta
	if is_instance_valid(wave):
		var p:=clampf(wash_time/1.02,0.0,1.0)
		wave.position.z=.07+2.22*p
		wave.position.y=.84*(1.-p)*(1.-p)+.07
		wave.rotation.x=lerpf(PI*.42,0.0,p)
		wave.scale.z=lerpf(.72,1.35,p)
		(wave.material_override as ShaderMaterial).set_shader_parameter("advance",p)
		if p>=1.0:wave.queue_free()
	if wash_time>1.5:
		if is_instance_valid(spray):spray.queue_free()
		wash_time=-1.0
