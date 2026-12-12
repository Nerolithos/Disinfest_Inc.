extends RefCounted
## Original fictional props, sealed scenic silhouettes with no functional geometry.
## Asset axes +Z front / +Y up. Points are Godot avatar-art mounts only.
const INK:=Color("#26302e")
const OLIVE:=Color("#555f53")
const SLATE:=Color("#6f827c")
const BRASS:=Color("#b49a64")
const WOOD:=Color("#745747")
const PALE:=Color("#d2d0b7")
static var _mats:Dictionary={}
static var _meshes:Dictionary={}

static func pose_points(id:String)->Dictionary:
	match id:
		"shotgun":return {"rear":Vector3(0,.038,-.36),"right":Vector3(0,-.024,0),"left":Vector3(0,.003,.21),"front":Vector3(0,.066,.49)}
		"revolver":return {"right":Vector3(0,-.016,.009),"front":Vector3(0,.076,.207)}
		"katana":return {"right":Vector3.ZERO,"front":Vector3(0,.088,.73)}
	return {}

static func model(id:String)->Node3D:
	var p:=Node3D.new()
	p.name={"shotgun":"GatekeeperDisplay","revolver":"WardenDisplay","katana":"QuietWingDisplay","ammo_shotgun":"SGSupplyCase"}.get(id,"ArmouryDisplay")
	match id:
		"shotgun":
			var textured := "res://assets/models/props/shotgun-textured.glb"
			if ResourceLoader.exists(textured):
				var scene := load(textured) as PackedScene
				if scene != null:
					p.add_child(scene.instantiate())
					return p
			_loft(p,"WoodenSilhouette",[Vector4(-.375,.038,.043,.057),Vector4(-.319,.039,.042,.056),Vector4(-.174,.024,.029,.037),Vector4(-.047,.040,.040,.035)],WOOD)
			_loft(p,"Chassis",[Vector4(-.109,.053,.042,.039),Vector4(-.077,.053,.047,.049),Vector4(.16,.056,.046,.044),Vector4(.20,.060,.032,.037)],OLIVE)
			_loft(p,"SealedFront",[Vector4(.135,.067,.032,.025),Vector4(.28,.071,.027,.023),Vector4(.476,.065,.027,.022),Vector4(.490,.066,.030,.025)],SLATE)
			_loft(p,"DarkHeel",[Vector4(-.384,.038,.038,.050),Vector4(-.375,.038,.043,.057),Vector4(-.353,.038,.043,.057)],INK)
			_loft(p,"StyledForegrip",[Vector4(.117,.044,.039,.023),Vector4(.145,.039,.051,.029),Vector4(.278,.039,.050,.030),Vector4(.31,.050,.036,.024)],WOOD)
			_box(p,"PalmGrip",Vector3(0,-.019,-.005),Vector3(.046,.118,.053),WOOD).rotation.x=.28
			_box(p,"SolidFrontIndex",Vector3(0,.067,.490),Vector3(.040,.024,.004),INK)
			_box(p,"OchreIntakeBand",Vector3(0,.067,.464),Vector3(.056,.048,.022),BRASS)
			for side:float in [-1.,1.]:
				for j in 6:
					_box(p,"ShadowCut",Vector3(side*.047,.040,.143+j*.024),Vector3(.005,.038,.006),INK).rotation.x=.19
				_box(p,"IssuePlaque",Vector3(side*.047,.052,.027),Vector3(.006,.026,.104),SLATE)
				for x:float in [-.018,.068]:
					_rod(p,"PlaqueStud",Vector3(side*.051,.053,x),.005,.004,BRASS,Vector3(0,0,PI*.5))
		"revolver":
			# Textured CC0 exterior, baked to a static visual fitting the original hand pose.
			var textured := "res://assets/models/props/revolver-textured.glb"
			if ResourceLoader.exists(textured):
				var scene := load(textured) as PackedScene
				if scene != null:
					p.add_child(scene.instantiate())
					return p
			_loft(p,"DarkBody",[Vector4(-.091,.043,.023,.032),Vector4(-.058,.048,.043,.041),Vector4(.070,.048,.034,.038),Vector4(.091,.062,.025,.028)],OLIVE)
			_rod(p,"DecorativeOctagonDrum",Vector3(0,.056,.005),.050,.081,SLATE,Vector3(PI*.5,0,0),8)
			for j in 6:
				var a:=float(j)*TAU/6.
				_box(p,"InkIndex",Vector3(.045*cos(a),.056+.045*sin(a),.0003),Vector3(.007,.015,.062),INK).rotation.z=a-PI*.5
			_loft(p,"ShortSealedNose",[Vector4(.050,.079,.029,.030),Vector4(.073,.079,.024,.027),Vector4(.199,.076,.021,.026),Vector4(.211,.076,.023,.026)],SLATE)
			_rod(p,"BlackSolidIndex",Vector3(0,.076,.212),.015,.003,INK,Vector3(PI*.5,0,0))
			_box(p,"BackWrap",Vector3(0,-.023,-.039),Vector3(.054,.125,.078),WOOD).rotation.x=-.4
			for side:float in [-1.,1.]:
				_rod(p,"GripMedallion",Vector3(side*.031,-.029,-.035),.012,.005,BRASS,Vector3(0,0,PI*.5))
			_box(p,"IssueBand",Vector3(0,.100,.187),Vector3(.035,.006,.035),BRASS)
		"katana":
			# A closed bevel with asymmetric hand-painted silver colors.
			_loft(p,"BrightCurvedEdge",[Vector4(.084,.008,.009,.021),Vector4(.231,.017,.009,.022),Vector4(.407,.031,.008,.019),Vector4(.563,.062,.008,.016),Vector4(.693,.088,.007,.013),Vector4(.732,.088,.002,.001)],PALE)
			_loft(p,"DarkBladeSpine",[Vector4(.092,.002,.010,.009),Vector4(.230,.008,.010,.011),Vector4(.41,.023,.009,.010),Vector4(.570,.055,.008,.008),Vector4(.698,.082,.007,.005)],SLATE)
			_rod(p,"OchreGuard",Vector3(0,.003,.106),.049,.012,BRASS,Vector3(PI*.5,0,0),8)
			_rod(p,"GuardShadow",Vector3(0,.003,.112),.035,.007,INK,Vector3(PI*.5,0,0),8)
			_loft(p,"ClothHandle",[Vector4(-.152,0,.021,.021),Vector4(-.131,0,.024,.023),Vector4(.067,0,.022,.021),Vector4(.098,0,.019,.020)],INK)
			for j in 7:
				for side:float in [-1.,1.]:
					_box(p,"WrapDiamond",Vector3(side*.022,0,-.126+j*.031),Vector3(.005,.021,.021),WOOD).rotation.x=PI*.25
			_rod(p,"InscribedPommel",Vector3(0,0,-.150),.024,.013,BRASS,Vector3(PI*.5,0,0),8)
		"ammo_shotgun":
			_box(p,"ShallowCase",Vector3(0,.063,0),Vector3(.37,.126,.265),INK)
			_box(p,"SleeveTop",Vector3(0,.124,0),Vector3(.375,.030,.27),OLIVE)
			for x:float in [-.138,.138]:
				_box(p,"FabricRail",Vector3(x,.139,0),Vector3(.032,.005,.26),SLATE)
				_box(p,"BrassCatch",Vector3(x,.091,.136),Vector3(.040,.034,.013),BRASS)
			_box(p,"InventorySlip",Vector3(0,.142,0),Vector3(.218,.005,.073),BRASS)
			var l:=Label3D.new();l.text="SG / STOCK";l.rotation.x=-PI*.5;l.position=Vector3(0,.146,0)
			l.font_size=17;l.pixel_size=.0015;l.modulate=INK;l.outline_size=0;p.add_child(l)
	return p

static func _loft(p:Node3D,label:String,slices:Array,tint:Color)->void:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows:Array[PackedVector3Array]=[]
	for s:Vector4 in slices:
		var ring:=PackedVector3Array()
		for n in 8:
			var a:float=(n+.5)*TAU/8.
			ring.append(Vector3(cos(a)*s.z,sin(a)*s.w+s.y,s.x))
		rows.append(ring)
	for y in rows.size()-1:
		for x in 8:
			var j:=(x+1)%8
			for vertex in [rows[y][x],rows[y+1][x],rows[y][j],rows[y][j],rows[y+1][x],rows[y+1][j]]:
				st.add_vertex(vertex)
	for x in range(1,7):
		for vertex in [rows.front()[0],rows.front()[x],rows.front()[x+1],rows.back()[0],rows.back()[x+1],rows.back()[x]]:
			st.add_vertex(vertex)
	st.generate_normals()
	_add(p,label,Vector3.ZERO,st.commit(),tint)

static func _box(p:Node3D,label:String,at:Vector3,size:Vector3,col:Color)->MeshInstance3D:
	var key:=str(size)
	if not _meshes.has(key):
		var b:=BoxMesh.new();b.size=size;_meshes[key]=b
	return _add(p,label,at,_meshes[key],col)

static func _rod(p:Node3D,label:String,at:Vector3,r:float,h:float,col:Color,angles:Vector3,segments:=12)->void:
	var key:=str(Vector3(r,h,segments))
	if not _meshes.has(key):
		var mesh:=CylinderMesh.new();mesh.top_radius=r;mesh.bottom_radius=r;mesh.height=h;mesh.radial_segments=segments;mesh.rings=0
		_meshes[key]=mesh
	_add(p,label,at,_meshes[key],col).rotation=angles

static func _add(p:Node3D,label:String,at:Vector3,mesh:Mesh,col:Color)->MeshInstance3D:
	var key:=col.to_html()
	if not _mats.has(key):
		var material:=StandardMaterial3D.new();material.albedo_color=col;material.roughness=.76
		material.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON;material.cull_mode=BaseMaterial3D.CULL_DISABLED
		_mats[key]=material
	var n:=MeshInstance3D.new();n.name=label;n.position=at;n.mesh=mesh;n.material_override=_mats[key]
	p.add_child(n);return n
