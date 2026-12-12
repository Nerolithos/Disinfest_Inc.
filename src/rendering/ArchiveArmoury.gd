extends Node3D
## Contained ARCHIVE display, using static scene geometry only. The center
## aisle and original doorway remain accessible at their original widths.
const INK:=Color("#26312e")
const SAGE:=Color("#57635a")
const ZINC:=Color("#737a6e")
const BEIGE:=Color("#d1c7a7")
const AMBER:=Color("#b19a62")
const BRONZE:=Color("#897857")
const FELT:=Color("#343c36")
const CODES:=["A / SERVICE","B / SCOPE","C / STOCK","D / WARDEN","E / QUIET","F / GATE"]
var _paint:Dictionary={}
var _blocks:Dictionary={}
func construct(data:Dictionary)->void:
	name="ArchiveEquipmentRoom"
	position=data.at;rotation.y=data.yaw
	_block("HeavyBase",Vector3(0,.16,-.01),Vector3(5.13,.32,.64),INK)
	_block("OliveFilingCabinet",Vector3(0,.631,-.03),Vector3(5.06,.751,.64),SAGE)
	_block("CounterTop",Vector3(0,1.007,.016),Vector3(5.15,.066,.78),ZINC)
	_block("BackRail",Vector3(0,1.035,-.281),Vector3(5.09,.153,.13),INK)
	_solid("CaseFootprint",Vector3(0,.517,0.0),Vector3(5.14,1.034,.74))
	_block("PegBoard",Vector3(0,1.659,-.353),Vector3(5.12,1.26,.10),ZINC)
	_block("UpperShelf",Vector3(0,2.267,-.21),Vector3(5.09,.13,.43),INK)
	_block("PracticalLens",Vector3(0,2.17,-.056),Vector3(4.91,.025,.079),Color("#e7d5a9"),.54)
	for j in 6:
		var x:=(float(j)-2.5)*.81
		_display_bay(x,j)
	for x:float in [-2.48,2.48]:
		_block("SideUpright",Vector3(x,1.656,.18),Vector3(.088,1.14,.42),INK)
		_block("SideFlange",Vector3(x,1.634,-.159),Vector3(.072,1.16,.41),INK)
		_block("SteelHeaderRivet",Vector3(x,2.403,.044),Vector3(.049,.062,.049),BRONZE)
		_block("CageCrossbar",Vector3(x,1.712,.127),Vector3(.030,.042,.37),ZINC)
		for j in 4:
			_block("CageMesh",Vector3(x,1.332+j*.208,.097),Vector3(.033,.018,.438),ZINC)
	# Narrow room header sits flush with the caged display, not the doorway.
	_block("EmbossedHeader",Vector3(0,2.444,-.194),Vector3(4.34,.262,.088),INK)
	_block("OchreHeaderKey",Vector3(-2.065,2.448,-.136),Vector3(.095,.196,.020),AMBER)
	_plate("ARCHIVE    /    CONTROLLED EQUIPMENT",Vector3(0,2.448,-.136),34,.0048,BEIGE)
	for j in 11:
		var at:=Vector3(-2.45+j*.453,.191,.338)
		var strip:=_block("SlantedBaseIndex",at,Vector3(.144,.073,.006),AMBER)
		strip.rotation.z=-.49
	# Low cabinet light: non-shadowing, tight range, no reflection passes.
	for x:float in [-1.65,0.0,1.65]:
		var light:=OmniLight3D.new();light.name="InspectionSoftbox";light.position=Vector3(x,2.03,.46)
		light.light_color=Color("#e4ddbb");light.light_energy=.63;light.omni_range=3.25;light.omni_attenuation=.87
		add_child(light)
	# One noninteractive dispatch log on the narrow back rail.
	_block("IntakeClipboard",Vector3(-1.97,1.377,-.276),Vector3(.38,.26,.035),BEIGE).rotation.z=.027
	_plate("ISSUE LOG  04",Vector3(-1.97,1.414,-.255),16,.0026,INK)
	for j in 3:_block("LedgerStroke",Vector3(-1.97,1.366-j*.020,-.254),Vector3(.25,.004,.006),BRONZE)
	# Room-side wayfinding at an original opening, no new door or collision.
	var header_delta:Vector3=data.entry_at-data.at
	var local:=Basis(Vector3.UP,-rotation.y)*header_delta
	var relative_yaw:float=data.entry_yaw-rotation.y
	var badge:=_block("CorridorEquipmentBadge",local,Vector3(1.53,.169,.035),INK)
	badge.rotation.y=relative_yaw
	var face_delta:=Basis(Vector3.UP,relative_yaw)*Vector3(0,0,.021)
	_plate("S-04  /  EQUIPMENT",local+face_delta,22,.0033,BEIGE)
	(get_child(get_child_count()-1) as Label3D).rotation.y=relative_yaw

func _display_bay(x:float,index:int)->void:
	_block("CabinetDoor",Vector3(x,.622,.298),Vector3(.773,.523,.05),SAGE)
	_block("CabinetInset",Vector3(x,.603,.325),Vector3(.704,.414,.012),INK)
	_block("PullHandle",Vector3(x,.756,.338),Vector3(.194,.030,.027),ZINC)
	_block("BookingTab",Vector3(x,.862,.331),Vector3(.291,.075,.012),AMBER)
	_plate("S-%02d"%(index+1),Vector3(x,.862,.343),21,.0032,INK)
	_block("RecessedFelt",Vector3(x,1.035,.081),Vector3(.766,.010,.465),FELT)
	_block("BorderCushion",Vector3(x,1.046,.321),Vector3(.765,.013,.035),INK)
	_block("BayCard",Vector3(x,1.336,-.287),Vector3(.689,.126,.020),INK)
	_plate(CODES[index],Vector3(x,1.336,-.272),21,.0043,BEIGE)
	_block("BayIndicator",Vector3(x+.28,1.337,-.264),Vector3(.023,.024,.012),AMBER,.23)
	for i in 3:
		for q in 3:
			_block("PegDot",Vector3(x-.25+q*.248,1.611+i*.173,-.299),Vector3(.012,.012,.016),INK)
	if index<5:
		_block("NarrowDivider",Vector3(x+.404,1.122,-.083),Vector3(.017,.163,.240),ZINC)

func _solid(label:String,p:Vector3,sz:Vector3)->void:
	var obj:=StaticBody3D.new();obj.name=label;obj.position=p;obj.collision_layer=1;obj.collision_mask=0
	var col:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=sz;col.shape=shape
	obj.add_child(col);add_child(obj)
func _block(label:String,p:Vector3,sz:Vector3,col:Color,glow:=0.0)->MeshInstance3D:
	var key:=str(sz)
	if not _blocks.has(key):
		var b:=BoxMesh.new();b.size=sz;_blocks[key]=b
	var mk:=str(col)+str(glow)
	if not _paint.has(mk):
		var m:=StandardMaterial3D.new();m.albedo_color=col;m.roughness=.85;m.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
		m.emission_enabled=glow>0.;m.emission=col;m.emission_energy_multiplier=glow;_paint[mk]=m
	var n:=MeshInstance3D.new();n.name=label;n.mesh=_blocks[key];n.position=p;n.material_override=_paint[mk]
	n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n);return n
func _plate(message:String,p:Vector3,px:int,scale_px:float,col:Color)->void:
	var n:=Label3D.new();n.text=message;n.position=p;n.font_size=px;n.pixel_size=scale_px;n.modulate=col;n.outline_size=0
	n.double_sided=false;n.alpha_cut=Label3D.ALPHA_CUT_DISCARD;n.shaded=false
	add_child(n)
