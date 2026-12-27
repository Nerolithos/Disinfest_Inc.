extends RefCounted
## Fictional laser prop, arcade token and short-lived Godot-only screen-space readable effects.
const DARK := Color("#26232d")
const CERAMIC := Color("#a6aea7")
const BRASS := Color("#ac7844")
const JADE := Color("#65fee0")
const LASER_TIP := Vector3(0.0,0.068,0.265)
static var _materials:Dictionary={}

static func token()->Node3D:
	var root:=Node3D.new()
	root.name="BrassNightToken"
	_cylinder(root,"MilledEdge",Vector3(0,.014,0),.084,.025,_mat(BRASS,.60),48)
	_cylinder(root,"EtchedFace",Vector3(0,.027,0),.073,.006,_mat(Color("#d7ae66"),.51),48)
	_cylinder(root,"Recess",Vector3(0,.031,0),.056,.003,_mat(Color("#715132"),.53),48)
	for i in range(24):
		var a:=float(i)*TAU/24.0
		var line:=_box(root,"Groove",Vector3(cos(a)*.081,.013,sin(a)*.081),Vector3(.007,.018,.004),_mat(Color("#754f2e"),.35))
		line.rotation.y=-a
	for i in range(3):
		var diamond:=_box(root,"MintMark",Vector3((i-1)*.028,.033,0),Vector3(.014,.003,.014),_mat(Color("#e7c281"),.55))
		diamond.rotation.y=PI*.25
	return root

static func laser()->Node3D:
	var root:=Node3D.new()
	root.name="NightArcEmitter"
	_box(root,"HandSeat",Vector3(0,.018,.024),Vector3(.069,.122,.067),_mat(DARK,.08)).rotation.x=-.22
	_box(root,"CeramicShroud",Vector3(0,.073,.100),Vector3(.104,.081,.259),_mat(CERAMIC,.29)).rotation.z=.04
	_box(root,"OnyxPowerCell",Vector3(0,.075,.114),Vector3(.121,.052,.116),_mat(DARK,.32))
	_box(root,"RearCounterweight",Vector3(0,.067,-.045),Vector3(.073,.057,.068),_mat(BRASS,.42))
	for side in [-1,1]:
		var signf:=float(side)
		var flank:=_box(root,"EmitterCheek",Vector3(signf*.058,.068,.178),Vector3(.024,.069,.161),_mat(DARK,.35))
		flank.rotation.y=signf*.085
		_box(root,"ResonatorSeam",Vector3(signf*.071,.073,.177),Vector3(.006,.017,.120),_mat(JADE,.0,.8)).rotation.y=signf*.085
		for j in range(3):
			_box(root,"CoolingFin",Vector3(signf*.059,.075,.038+j*.015),Vector3(.019,.063,.006),_mat(BRASS,.43))
		var electrode:=_cylinder(root,"EmitterRing",Vector3(signf*.021,.067,.236),.028,.051,_mat(BRASS,.52),14)
		electrode.rotation.x=PI*.5
	var buried:=_cylinder(root,"Crystal",LASER_TIP,.020,.027,_mat(JADE,.12,1.15),12)
	buried.rotation.x=PI*.5
	for i in range(4):
		_box(root,"ChargeGlyph",Vector3(-.024+i*.016,.116,.046),Vector3(.010,.006,.018),_mat(JADE,.0,.58))
	return root

static func flash(parent:Node3D,a:Vector3,b:Vector3)->void:
	var axis:=b-a
	if axis.length()<.02:return
	var holder:=Node3D.new()
	holder.name="FictionalArcPulse"
	parent.add_child(holder)
	holder.global_position=(a+b)*.5
	holder.look_at(b,Vector3.RIGHT if absf(axis.normalized().dot(Vector3.UP))>.98 else Vector3.UP)
	var distance:=axis.length()
	_box(holder,"PulseCore",Vector3.ZERO,Vector3(.017,.017,distance),_mat(Color("#bcfff7"),0,2.4))
	_box(holder,"PulseRim",Vector3.ZERO,Vector3(.023,.023,distance*.99),_mat(Color("#159e89"),0,.7))
	var light:=OmniLight3D.new()
	light.position.z=-distance*.5
	light.light_color=JADE
	light.light_energy=1.45
	light.omni_range=2.2
	light.shadow_enabled=false
	holder.add_child(light)
	var tween:=holder.create_tween().set_parallel()
	tween.tween_property(holder,"scale",Vector3(.12,.12,1),.15)
	tween.tween_property(light,"light_energy",0.0,.16)
	tween.chain().tween_callback(holder.queue_free)

static func _mat(col:Color,metal:float,emit:=0.0)->StandardMaterial3D:
	var key:=[col,metal,emit]
	if _materials.has(key):return _materials[key]
	var m:=StandardMaterial3D.new()
	m.albedo_color=col
	m.roughness=.47
	m.metallic=metal
	m.emission_enabled=emit>0
	m.emission=col
	m.emission_energy_multiplier=emit
	_materials[key]=m
	return m

static func _box(root:Node3D,label:String,p:Vector3,dim:Vector3,m:Material)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=dim
	n.mesh=mesh
	n.name=label
	n.material_override=m
	n.position=p
	root.add_child(n)
	return n

static func _cylinder(root:Node3D,label:String,p:Vector3,r:float,h:float,m:Material,segments:int)->MeshInstance3D:
	var n:=MeshInstance3D.new()
	var mesh:=CylinderMesh.new()
	mesh.top_radius=r
	mesh.bottom_radius=r
	mesh.height=h
	mesh.radial_segments=segments
	mesh.rings=1
	n.mesh=mesh
	n.name=label
	n.material_override=m
	n.position=p
	root.add_child(n)
	return n
