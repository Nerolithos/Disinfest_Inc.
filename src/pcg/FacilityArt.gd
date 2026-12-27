extends RefCounted
## Original facility fixtures, grouped by finish into a single multi-surface
## mesh per prop. No downloaded meshes or licenses required.
const OPEN_PROPS := preload("res://src/rendering/OfficePropLibrary.gd")
const FINISH_SHADER := preload("res://src/pcg/facility_finish.gdshader")
const PLAN := preload("res://src/pcg/FacilityLayout.gd")
const PATINA := preload("res://src/rendering/NightPatina.gd")
const WALLS := preload("res://src/rendering/DreamThemeArt.gd")
const NAMEPLATES := {
	"research_lab":"SAMPLE PREPARATION", "isolation_suite":"NEGATIVE PRESSURE",
	"instrument_room":"METROLOGY", "observation_room":"MONITORING / TAPE",
	"morgue":"COLD STORAGE", "interrogation_room":"INTERVIEW B", "evidence_room":"CHAIN OF CUSTODY",
}
const HEIGHT := {
	"lab_bench":2.21,"sample_tower":1.92,"lab_console":1.48,"isolation_vessel":2.32,
	"interview_desk":1.18,"recording_rack":1.62,"evidence_cabinet":1.85,"cold_drawers":2.04,
	"exam_trolley":1.09,"utility_sink":1.04,
}
const PALETTE := {
	"shell":Color("#556761"),"steel":Color("#859391"),"rubber":Color("#222d2e"),
	"chrome":Color("#adb4a7"),"paper":Color("#b7b1a0"),"old_coat":Color("#787361"),
	"rust":Color("#734951"),"scan":Color("#73d5b2"),"amber":Color("#d29d70"),
	"green":Color("#405854"),"wood":Color("#665752"),"stain":Color("#4f3135"),
}
var batches: Dictionary = {}
static var finishes: Dictionary = {}

func _finish_material(kind: String) -> ShaderMaterial:
	if not finishes.has(kind):
		var m:=ShaderMaterial.new()
		m.shader=FINISH_SHADER
		m.set_shader_parameter("finish",PALETTE[kind])
		m.set_shader_parameter("roughness",.43 if kind in ["steel","chrome"] else .73)
		m.set_shader_parameter("metalness",.38 if kind in ["steel","chrome"] else .07)
		m.set_shader_parameter("wear_scale",.3 if kind in ["scan","amber"] else (1.12 if kind in ["steel","chrome"] else .76))
		m.set_shader_parameter("active_glow",.55 if kind in ["scan","amber"] else 0.)
		finishes[kind]=m
	return finishes[kind]

func _add(mesh: PrimitiveMesh, at: Vector3, surface: String, orientation: Basis = Basis.IDENTITY) -> void:
	if not batches.has(surface):
		var builder:=SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(_finish_material(surface))
		batches[surface]=builder
	batches[surface].append_from(mesh,0,Transform3D(orientation,at))

func _box(p: Vector3, s: Vector3, mat: String, b: Basis = Basis.IDENTITY) -> void:
	var geom:=BoxMesh.new()
	geom.size=s
	_add(geom,p,mat,b)

func _pipe(a: Vector3, b: Vector3, rad: float, mat: String, taper: float = 1.) -> void:
	var geom:=CylinderMesh.new()
	geom.height=a.distance_to(b)
	geom.top_radius=rad*taper
	geom.bottom_radius=rad
	geom.radial_segments=16
	geom.rings=1
	var y:=(b-a).normalized()
	var x:=y.cross(Vector3.BACK if absf(y.z)<.95 else Vector3.RIGHT).normalized()
	_add(geom,(a+b)*.5,mat,Basis(x,y,x.cross(y)))

func _bolts(face_at: Vector3, span: Vector2) -> void:
	for i in [-1,1]:
		for j in [-1,1]:
			var p:=face_at+Vector3(i*span.x*.5,j*span.y*.5,0)
			_pipe(p,p+Vector3(0,0,.012),.018,"chrome")

func _lever(p: Vector3, width: float) -> void:
	for signum in [-1,1]:
		var end := p + Vector3(width*.5*signum,0,0)
		_pipe(end,end+Vector3(0,0,.06),.019,"steel")
	_pipe(p+Vector3(-width*.5,0,.06),p+Vector3(width*.5,0,.06),.022,"chrome")

func _label(parent: Node3D, msg: String, at: Vector3, font_px: int = 30, tint: Color = Color("#c6d5cb")) -> void:
	var l:=Label3D.new()
	l.text=msg
	l.position=at
	l.pixel_size=.0018
	l.font_size=font_px
	l.outline_size=0
	l.modulate=tint
	parent.add_child(l)

func _controls(p: Vector3, span: float, parent: Node3D, title: String) -> void:
	_box(p,Vector3(span,.38,.065),"rubber")
	var lcd:=p+Vector3(-span*.13,.04,.038)
	_box(lcd,Vector3(span*.55,.19,.014),"green")
	for i in 9:
		var a:=.033+float(posmod(i*i+17*i,11))*.008
		_box(lcd+Vector3(float(i-4)*span*.054,-.062+a*.5,.009),Vector3(.008,a,.002),"scan")
	for i in 3:
		_pipe(p+Vector3(span*.25,float(i-1)*.07,.034),p+Vector3(span*.25,float(i-1)*.07,.054),.019,"amber" if i==0 else "scan")
	_label(parent,title,p+Vector3(0,-.14,.048),12)

func _pool(parent: Node3D, origin: Vector3, tint: Color, energy: float, spread: float, tilt: float) -> void:
	var light:=SpotLight3D.new()
	light.position=origin
	light.rotation_degrees.x=tilt
	light.spot_range=3.1
	light.spot_angle=spread
	light.spot_attenuation=1.08
	light.light_color=tint
	light.light_energy=energy
	light.distance_fade_enabled=true
	light.distance_fade_begin=12.
	light.distance_fade_length=3.
	parent.add_child(light)

func _bench(parent: Node3D) -> void:
	# Slotted uprights, lab backsplash, signal conduit and loaded shelf.
	for x in [-1.049,1.049]:
		_box(Vector3(x,1.53,-.365),Vector3(.064,1.29,.063),"steel")
		for k in 10:
			_box(Vector3(x,1.14+k*.101,-.328),Vector3(.025,.033,.003),"rubber")
	_box(Vector3(0,1.43,-.388),Vector3(2.01,.84,.036),"green")
	for j in 17:
		_box(Vector3(-.91+j*.111,1.54,-.365),Vector3(.004,.51,.002),"steel")
	_box(Vector3(0,1.86,-.23),Vector3(2.19,.064,.37),"steel")
	_box(Vector3(0,1.895,-.069),Vector3(2.04,.069,.019),"chrome")
	_box(Vector3(0,1.809,-.18),Vector3(1.85,.065,.078),"rubber")
	_box(Vector3(0,1.766,-.172),Vector3(1.71,.012,.065),"scan")
	_pool(parent,Vector3(0,1.749,-.15),Color("#b7e8d8"),.72, 59.,-74.)
	_pipe(Vector3(-1.06,1.77,-.42),Vector3(-1.06,2.07,-.42),.024,"rubber")
	_pipe(Vector3(-1.06,2.07,-.42),Vector3(.96,2.07,-.42),.024,"rubber")
	_box(Vector3(.99,2.076,-.35),Vector3(.12,.16,.10),"shell")
	_controls(Vector3(-.51,1.54,-.304),.66,parent,"ISOLATION MANIFOLD")
	for j in 4:
		var ax:=-.25+j*.071
		_pipe(Vector3(ax,1.06,-.237),Vector3(ax,1.23,-.237),.023,"steel")
		_box(Vector3(ax,1.257,-.237),Vector3(.047,.045,.047),"amber" if j==2 else "chrome")
	for j in 7:
		var x:=-.91+j*.12
		_box(Vector3(x,2.003,-.236),Vector3(.10,.208,.24),"paper" if j in [2,5] else "shell")
		_box(Vector3(x,2.046,-.107),Vector3(.072,.034,.006),"old_coat")
	for j in 3:
		var x:=.45+j*.157
		_pipe(Vector3(x,1.902,-.225),Vector3(x,2.123,-.225),.048,"green",.72)
		_pipe(Vector3(x,2.123,-.225),Vector3(x,2.155,-.225),.034,"chrome")
	_label(parent,"WET BENCH    •    ISOLATION 07",Vector3(.25,1.718,-.356),14)
	for x in [-1.02,1.02]:
		for z in [-.32,.32]:
			_box(Vector3(x,.43,z),Vector3(.076,.86,.076),"steel")
			_box(Vector3(x,.04,z),Vector3(.14,.065,.13),"rubber")
		_box(Vector3(x,.19,0),Vector3(.065,.08,.74),"shell")
	_box(Vector3(0,.91,0),Vector3(2.25,.13,.78),"green")
	_box(Vector3(0,.98,.02),Vector3(2.24,.025,.76),"rubber")
	_box(Vector3(-.72,.58,0),Vector3(.46,.60,.63),"shell")
	for i in 3:
		var y:=.44+.17*i
		_box(Vector3(-.72,y,.321),Vector3(.41,.13,.03),"steel")
		_lever(Vector3(-.72,y,.34),.18)
	# Microscope: heavy cast foot, focus assembly, eyepiece and distinct lenses.
	_box(Vector3(.42,1.026,.04),Vector3(.35,.075,.42),"old_coat")
	_box(Vector3(.42,1.048,.042),Vector3(.12,.013,.26),"chrome")
	_box(Vector3(.42,1.30,-.102),Vector3(.20,.16,.18),"shell")
	_pipe(Vector3(.42,1.04,-.10),Vector3(.42,1.49,-.10),.094,"old_coat")
	_box(Vector3(.42,1.24,.07),Vector3(.26,.038,.20),"steel")
	_pipe(Vector3(.42,1.35,.07),Vector3(.42,1.49,.07),.079,"shell")
	_pipe(Vector3(.42,1.47,.065),Vector3(.42,1.63,-.035),.052,"rubber")
	_pipe(Vector3(.42,1.31,.07),Vector3(.42,1.39,.07),.029,"chrome")
	_pipe(Vector3(.42,1.30,.113),Vector3(.42,1.38,.115),.022,"steel")
	_pipe(Vector3(.47,1.28,-.09),Vector3(.535,1.28,-.09),.039,"rubber")
	_box(Vector3(.84,1.014,.15),Vector3(.25,.045,.25),"paper")
	_box(Vector3(.84,1.041,.15),Vector3(.075,.005,.059),"green")
	_pipe(Vector3(.08,.99,-.24),Vector3(.08,1.29,-.24),.018,"chrome")
	_pipe(Vector3(.08,1.28,-.24),Vector3(-.17,1.28,-.24),.017,"chrome")
	_pipe(Vector3(-.17,1.26,-.24),Vector3(-.17,1.31,-.24),.047,"green")
	# Numbered vial rack and safety rail.
	_box(Vector3(-.58,1.066,.06),Vector3(.72,.13,.24),"paper")
	for i in 6:
		var x:=-.86+i*.11
		_pipe(Vector3(x,1.10,.04),Vector3(x,1.25+.02*(i%3),.04),.031,"green" if i%2==0 else "steel")
		_pipe(Vector3(x,1.23+.02*(i%3),.04),Vector3(x,1.263+.02*(i%3),.04),.033,"amber" if i==4 else "chrome")
	_label(parent,"WET LAB  /  07",Vector3(.01,.925,.407),14)

func _tall(parent: Node3D, kind: String) -> void:
	var is_sample:=kind=="sample_tower"
	var is_record:=kind=="recording_rack"
	var span:=.78 if is_sample or is_record else 1.24
	var h:float=HEIGHT[kind]
	var d:=.54 if is_sample else (.66 if is_record else .49)
	_box(Vector3(0,.07,0),Vector3(span*.85,.14,d*.86),"rubber")
	_box(Vector3(0,h*.5+.025,0),Vector3(span,h-.10,d),"shell")
	var n:=3 if is_sample else (5 if is_record else 4)
	for j in n:
		var y:=.25+(h-.33)/float(n)*(j+.5)
		_box(Vector3(0,y,d*.51),Vector3(span*.91,(h-.35)/float(n)-.035,.022),"rubber")
		_box(Vector3(0,y,d*.54),Vector3(span*.84,(h-.35)/float(n)-.061,.034),"green" if is_record else "steel")
		if is_record:
			_box(Vector3(-.09,y,d*.58),Vector3(span*.47,.098,.018),"rubber")
			for i in 3:
				_pipe(Vector3(.16+.048*i,y,d*.57),Vector3(.16+.048*i,y,d*.60),.012,"scan" if j%2==0 else "amber")
		else:
			_lever(Vector3(-span*.1,y-.035,d*.58),span*.38)
			_box(Vector3(span*.29,y+.074,d*.575),Vector3(.115,.055,.014),"paper")
	_bolts(Vector3(0,h*.5,d*.56),Vector2(span*.90,h*.89))
	var label:="TAPE MONITOR  04" if is_record else ("CULTURE   /   07" if is_sample else "EVIDENCE   /   LOCKED")
	_label(parent,label,Vector3(0,h-.11,d*.58),15)

func _vessel(parent: Node3D) -> void:
	for x in [-.42,.42]:
		_box(Vector3(x,.135,0),Vector3(.16,.27,1.03),"rubber")
		for z in [-.38,.38]:
			_box(Vector3(x,1.06,z),Vector3(.055,1.55,.057),"chrome")
	_pipe(Vector3(0,.18,0),Vector3(0,.48,0),.49,"shell")
	_pipe(Vector3(0,.46,0),Vector3(0,1.82,0),.43,"green")
	_pipe(Vector3(0,1.83,0),Vector3(0,1.99,0),.51,"steel")
	_pipe(Vector3(0,1.99,0),Vector3(0,2.15,0),.39,"shell",.63)
	for y in [.53,1.70,1.86]:
		_pipe(Vector3(0,y,0),Vector3(0,y+.045,0),.468,"chrome")
	for x in [-.29,.29]:
		_box(Vector3(x,1.10,.37),Vector3(.08,1.13,.04),"steel")
	_box(Vector3(0,1.11,.422),Vector3(.48,.95,.048),"rubber")
	_box(Vector3(0,1.11,.453),Vector3(.39,.83,.020),"green")
	# Layered green inspection panel, not a generic flat albedo block.
	for i in 10:
		_box(Vector3(0,.76+i*.077,.466),Vector3(.38,.003,.002),"steel")
	_box(Vector3(-.13,1.33,.47),Vector3(.009,.25,.002),"scan")
	var last:=Vector2(-.17,-.043)
	for j in 18:
		var next:=Vector2(-.17+float(j+1)*.019,sin(float(j)*1.82)*.028*(1.+(j%4)*.37)-.04)
		_pipe(Vector3(last.x,1.13+last.y,.47),Vector3(next.x,1.13+next.y,.47),.0032,"scan")
		last=next
	for j in 5:
		_box(Vector3(-.34,.73+j*.22,.433),Vector3(.080,.019,.007),"chrome")
		_box(Vector3(.345,.73+j*.22,.433),Vector3(.080,.019,.007),"chrome")
	_pipe(Vector3(-.45,.49,.25),Vector3(-.45,1.77,.25),.042,"rust")
	_pipe(Vector3(-.45,.54,.25),Vector3(-.45,.6,.25),.063,"chrome")
	_pipe(Vector3(-.45,1.65,.25),Vector3(-.45,1.71,.25),.061,"chrome")
	_label(parent,"LIVE CULTURE",Vector3(0,1.53,.475),20)
	_label(parent,"DO NOT OPEN",Vector3(0,.789,.475),16,PALETTE.amber)
	_pipe(Vector3(.25,2.06,0),Vector3(.25,2.23,0),.036,"chrome")
	_pipe(Vector3(.25,2.22,0),Vector3(.53,2.22,0),.036,"chrome")
	_pipe(Vector3(.53,2.22,0),Vector3(.53,1.77,0),.034,"steel")
	_controls(Vector3(0,.41,.465),.52,parent,"PRESS.   NORMAL")

func _console(parent: Node3D) -> void:
	for x in [-.58,.58]:
		_box(Vector3(x,.41,0),Vector3(.24,.82,.54),"shell")
		_box(Vector3(x,.075,.29),Vector3(.24,.12,.11),"rubber")
	_box(Vector3(0,.92,0),Vector3(1.55,.19,.76),"old_coat")
	_box(Vector3(0,1.196,-.13),Vector3(1.38,.44,.38),"shell",Basis(Vector3.RIGHT,-.15))
	_controls(Vector3(-.28,1.216,.087),.65,parent,"WAVELENGTH")
	_controls(Vector3(.355,1.216,.087),.51,parent,"PHASE")
	for j in 12:
		_box(Vector3(-.63+j*.11,1.030,.27),Vector3(.067,.038,.063),"amber" if j==7 else "paper")

func _tint_import(node: Node3D, tint: Color) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			for k in child.mesh.get_surface_count():
				var material := child.get_active_material(k) as ShaderMaterial
				if material:
					var color: Color=material.get_shader_parameter("albedo_color")
					material.set_shader_parameter("albedo_color",color*tint)
		elif child is Node3D:
			_tint_import(child,tint)

func _interview(parent: Node3D) -> void:
	var table:=OPEN_PROPS.instantiate("conference_table",Vector2(2.18,.86),.793)
	if table:
		CelMaterialFactory.apply_cel_to_imported_tree(table,false,.002)
		_tint_import(table,Color(.75,.76,.72))
		parent.add_child(table)
	else:
		for x in [-.94,.94]:
			for z in [-.33,.33]:
				_box(Vector3(x,.39,z),Vector3(.075,.78,.075),"steel")
		_box(Vector3(0,.77,0),Vector3(2.19,.09,.86),"wood")
	for side: int in [-1,1]:
		var z:=.622*side
		var chair:=OPEN_PROPS.instantiate("chair",Vector2(.56,.58),1.035)
		if chair:
			chair.position=Vector3(.12*side,0,z)
			chair.rotation.y=PI if side>0 else 0.
			CelMaterialFactory.apply_cel_to_imported_tree(chair,false,.002)
			parent.add_child(chair)
		else:
			for x in [-.23,.23]:
				for extra in [-.16,.16]:
					_box(Vector3(x,.21,z+extra),Vector3(.036,.42,.040),"steel")
			_box(Vector3(0,.45,z),Vector3(.54,.08,.38),"shell")
			_box(Vector3(0,.77,z+signf(z)*.19),Vector3(.53,.55,.071),"wood")
	# Real rotary controls, spool-windows and little VU meters; no bright HUD-like face.
	_box(Vector3(-.37,.815,.15),Vector3(.42,.034,.27),"paper")
	for i in 4:
		_box(Vector3(-.40,.837,.091+i*.029),Vector3(.20-.023*i,.002,.011),"old_coat")
	_box(Vector3(.40,.901,-.11),Vector3(.70,.211,.42),"rubber")
	_box(Vector3(.40,.951,.101),Vector3(.669,.096,.016),"steel")
	_box(Vector3(.35,.965,.113),Vector3(.246,.058,.009),"rubber")
	for j in 2:
		var x:=.27+j*.153
		_pipe(Vector3(x,.966,.12),Vector3(x,.966,.127),.020,"amber")
		_pipe(Vector3(x,.966,.127),Vector3(x,.966,.132),.011,"rubber")
		_pipe(Vector3(.61+j*.063,.967,.113),Vector3(.61+j*.063,.967,.146),.031,"chrome")
		_box(Vector3(.61+j*.063,.965,.151),Vector3(.024,.005,.003),"rubber")
	for j in 8:
		_box(Vector3(.15+.045*j,1.013,-.238),Vector3(.020,.003,.079),"green")
	_box(Vector3(.36,1.014,-.041),Vector3(.32,.006,.15),"old_coat")
	for j in 2:
		var x:=.285+.14*j
		_pipe(Vector3(x,1.018,-.055),Vector3(x,1.026,-.055),.057,"rubber")
		_pipe(Vector3(x,1.027,-.055),Vector3(x,1.033,-.055),.040,"chrome")
		_pipe(Vector3(x,1.035,-.055),Vector3(x,1.049,-.055),.013,"rubber")
	_pipe(Vector3(.18,.934,.064),Vector3(.13,1.168,.015),.019,"chrome")
	_pipe(Vector3(.13,1.168,.015),Vector3(.02,1.168,.068),.028,"rubber")
	_label(parent,"REC  /  03",Vector3(.39,.888,.116),16,PALETTE.amber)

func _cold(parent: Node3D) -> void:
	_box(Vector3(0,1.01,0),Vector3(2.04,2.02,.89),"shell")
	_box(Vector3(0,.091,.025),Vector3(2.10,.18,.94),"rubber")
	_box(Vector3(0,1.96,.018),Vector3(2.10,.165,.92),"steel")
	for col in [-1,1]:
		for row in 3:
			var p:=Vector3(col*.48,.444+row*.5,.458)
			_box(p,Vector3(.92,.447,.045),"rubber")
			_box(p+Vector3(0,0,.029),Vector3(.872,.402,.043),"steel")
			_lever(p+Vector3(.025,-.072,.053),.36)
			_bolts(p+Vector3(0,0,.052),Vector2(.80,.33))
			_box(p+Vector3(.27,-.114,.061),Vector3(.071,.029,.003),"rubber")
			_box(p+Vector3(-.24,.11,.055),Vector3(.137,.078,.008),"paper")
			_label(parent,"%02d" % ((col+1)*2+row+1),p+Vector3(-.23,.11,.062),19,PALETTE.rubber)
	for i in 9:
		_box(Vector3(-.48+i*.09,1.985,.489),Vector3(.054,.022,.008),"rubber")
	_label(parent,"COLD STORE  +02",Vector3(.49,1.945,.491),17)

func _trolley(parent: Node3D, sink: bool) -> void:
	var w:=1.48 if sink else .96
	var d:=.70 if sink else 1.91
	for x in [-1,1]:
		for z in [-1,1]:
			var p:=Vector3(x*(w*.5-.11),.46,z*(d*.5-.10))
			_box(p,Vector3(.065,.84,.065),"steel")
			if not sink:
				var a:=Vector3(p.x-.03,.074,p.z)
				_pipe(a,a+Vector3(.06,0,0),.072,"rubber")
	_box(Vector3(0,.22,0),Vector3(w*.85,.054,d*.84),"green")
	_box(Vector3(0,.92,0),Vector3(w,.12,d),"steel")
	if sink:
		_box(Vector3(0,.988,.003),Vector3(w*.68,.019,d*.58),"green")
		_pipe(Vector3(.25,.98,-.22),Vector3(.25,1.15,-.22),.026,"chrome")
		_pipe(Vector3(.25,1.15,-.22),Vector3(.25,1.15,-.12),.024,"chrome")
	else:
		_box(Vector3(0,.997,-.18),Vector3(.78,.047,1.37),"paper")
		_box(Vector3(-.12,1.027,-.18),Vector3(.36,.012,1.13),"old_coat")
		for y in [.88,.99]:
			_pipe(Vector3(-.44,y,-1.01),Vector3(.44,y,-1.01),.024,"chrome")
		for z in [-1.,1.]:
			_box(Vector3(0,.926,.97*z),Vector3(.83,.046,.051),"chrome")
		_label(parent,"STATION  02",Vector3(0,.931,.992),15)

func build_fixture(kind: String) -> Node3D:
	var result:=Node3D.new()
	result.name=kind.to_pascal_case()
	batches.clear()
	match kind:
		"lab_bench": _bench(result)
		"isolation_vessel": _vessel(result)
		"lab_console": _console(result)
		"interview_desk": _interview(result)
		"cold_drawers": _cold(result)
		"exam_trolley","utility_sink": _trolley(result,kind=="utility_sink")
		_: _tall(result,kind)
	var mesh := ArrayMesh.new()
	for batch: SurfaceTool in batches.values():
		batch.commit(mesh)
	var instance:=MeshInstance3D.new()
	instance.mesh=mesh
	instance.visibility_range_end=31.
	instance.visibility_range_end_margin=4.
	result.add_child(instance)
	return result

static func dress_walls(builder: Node3D, bp: FloorBlueprint, excluded: Array[Vector2i]) -> void:
	if bp.theme_id not in ["RESEARCH","INTERROGATION"]:
		return
	var hall:=Node3D.new()
	hall.name="FacilityWallPass"
	builder.add_child(hall)
	var author:=new()
	var is_lab:=bp.theme_id=="RESEARCH"
	var rng:=RandomNumberGenerator.new()
	rng.seed=bp.seed_hash
	var wear:=PATINA.new()
	for room in bp.rooms:
		var role := str(room.room_type)
		if room.is_spawn or room.is_exit or not NAMEPLATES.has(role):
			continue
		var walls: Array[Dictionary]=WALLS._wall_positions(bp,room.rect,excluded)
		if walls.is_empty(): continue
		var bay: Dictionary=walls[posmod(int(room.id)*7+1, walls.size())]
		var at: Vector3=bay.at
		var normal:=Basis(Vector3.UP,bay.yaw).z
		var plate:=Node3D.new()
		plate.position=at+normal*.017+Vector3.UP*2.12
		plate.rotation.y=bay.yaw
		plate.name="FacilityPlate"
		hall.add_child(plate)
		var box:=MeshInstance3D.new()
		var m:=BoxMesh.new()
		m.size=Vector3(1.26,.32,.035)
		box.mesh=m
		box.material_override=author._finish_material("shell" if is_lab else "rubber")
		plate.add_child(box)
		author._label(plate,NAMEPLATES[role],Vector3(0,.045,.022),29)
		author._label(plate,("CLEAN TRANSFER" if is_lab else "AUTHORIZED STAFF ONLY")+"    /    %02d" % room.id,Vector3(0,-.072,.022),14,PALETTE.amber)
		if walls.size()>=3:
			var service_bay: Dictionary=walls[posmod(int(room.id)*7+3,walls.size())]
			var diagram:=Node3D.new()
			diagram.position=Vector3(service_bay.at)+Basis(Vector3.UP,service_bay.yaw).z*.032+Vector3.UP*1.62
			diagram.rotation.y=service_bay.yaw
			diagram.name="ProcedureDiagram"
			hall.add_child(diagram)
			author._make_procedure_panel(diagram,is_lab,room.id)
		for j in mini(3,walls.size()):
			var face: Dictionary=walls[posmod(int(room.id)*7+j*5+2,walls.size())]
			wear._patch(face,Vector2(0,.42+j*.24),Vector2(1.27,.65),2 if not is_lab and j==1 else 3,rng)
		wear._finish(hall,"FacilityWear_%02d" % room.id,25.)


func _make_procedure_panel(parent: Node3D, is_lab: bool, rid: int) -> void:
	batches.clear()
	_box(Vector3.ZERO,Vector3(.68,.84,.027),"shell")
	_box(Vector3(0,0,.018),Vector3(.622,.785,.014),"paper")
	_bolts(Vector3(0,0,.022),Vector2(.64,.80))
	_box(Vector3(0,.254,.029),Vector3(.51,.098,.002),"green" if is_lab else "rust")
	_label(parent,"PRESSURE LOOP" if is_lab else "TAPE HANDLING",Vector3(0,.254,.034),25)
	_label(parent,"%s / %02d" % ["CLEAN ZONE" if is_lab else "EVIDENCE",rid+1],Vector3(0,-.277,.034),21,Color("#252f2d"))
	for j in 5:
		var height:=.05 + .18*float(posmod(j*j+rid*11+j,9))/9.
		var x:=-.2+j*.093
		_box(Vector3(x,-.147+height*.5,.031),Vector3(.045,height,.003),"green" if is_lab else "rust")
		_box(Vector3(x,-.18,.031),Vector3(.057,.006,.002),"rubber")
	for j in 3:
		_box(Vector3(0,.15-float(j)*.034,.031),Vector3(.36-float(j)*.053,.009,.002),"shell")
	var mesh:=ArrayMesh.new()
	for batch: SurfaceTool in batches.values():
		batch.commit(mesh)
	var item:=MeshInstance3D.new()
	item.mesh=mesh
	item.visibility_range_end=20.
	parent.add_child(item)
	batches.clear()
