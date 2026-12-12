extends "res://src/rendering/NightShiftEcologies.gd"
## In-house night-shift equipment. The wall fittings are shallow reliefs;
## freestanding pieces occupy the exact bounds of non-interactive furniture.
const LINEN := Color("#dfd2af")
const OAK := Color("#765743")
const BRASS := Color("#c4a16e")
const PALE := Color("#929c8d")
const GREEN := Color("#405e58")
const RED := Color("#954d3e")
const BROWN := Color("#432d24")
const PLATE := Color("#202e30")
const BOUNDS := preload("res://src/rendering/PlacementSurfaces.gd")
const FIXTURES := ["MailRun","FirstAid","AirHandler","NightRoster"]

func fit_bay(parent: Node3D, wall: Dictionary, rid: int, index: int, rng: RandomNumberGenerator) -> void:
	var face:=Basis(Vector3.UP,float(wall.yaw))
	var bracket:=Node3D.new()
	bracket.name=FIXTURES[index]+"_%02d" % rid
	bracket.transform=Transform3D(face,wall.at-face.z*.048)
	parent.add_child(bracket)
	match index:
		0: _mail(rng)
		1: _linen_press(rng)
		2: _damper(rng)
		3: _time_clock(rng)
	_mount(bracket,_bake(),"Fixture",25.)
	if index==3:
		_letter(bracket,Vector3(0,1.808,.172),Basis.IDENTITY,"0   9   1   7",.060,PLATE)
	if index==0:
		_letter(bracket,Vector3(0,2.031,.139),Basis.IDENTITY,"I N T E R N A L    •    7",.028,LINEN)

func _mail(rng: RandomNumberGenerator) -> void:
	# Split-post pigeonholes. A handful of cubbies have not been emptied.
	_block(Vector3(0,1.68,.031),Vector3(1.49,.71,.069),BROWN)
	for i in 4:
		var x := -.54+.36*i
		for j in 3:
			var y := 1.456+.218*j
			var loaded := rng.randf()<.67
			_block(Vector3(x,y,.068),Vector3(.338,.197,.015),PLATE)
			if loaded:
				var slant := rng.randf_range(-.13,.13)
				var index := rng.randi_range(0,4)
				_block(Vector3(x,y,.089),Vector3(.295,.146,.014),CARDS[index],0.,Basis(Vector3.BACK,slant))
				_block(Vector3(x-.060,y+.011,.099),Vector3(.084,.033,.009),LINEN,0.,Basis(Vector3.BACK,slant))
				_block(Vector3(x+.089,y+.044,.101),Vector3(.044,.031,.009),GREEN,0.,Basis(Vector3.BACK,slant))
			_block(Vector3(x,y-.067,.110),Vector3(.341,.058,.024),OAK)
			_block(Vector3(x,y-.067,.127),Vector3(.129,.042,.008),BRASS)
			_block(Vector3(x,y-.067,.132),Vector3(.106,.026,.006),LINEN if loaded else GREEN)
	for i in 5:
		_block(Vector3(-.72+i*.36,1.68,.074),Vector3(.021,.694,.123),OAK)
	for h in [1.331,2.031]:
		_block(Vector3(0,h,.065),Vector3(1.51,.033,.14),OAK.lightened(.07))
	_block(Vector3(.01,1.309,.084),Vector3(1.51,.014,.043),BROWN)

func _linen_press(rng: RandomNumberGenerator) -> void:
	# A latched steel supply press with rolled linen, tins and spare tags.
	var shell:=GREEN if rng.randf()<.55 else RED
	_block(Vector3(0,1.67,.057),Vector3(.91,.794,.118),shell)
	_block(Vector3(.196,1.673,.115),Vector3(.451,.718,.013),PLATE)
	_block(Vector3(-.236,1.673,.125),Vector3(.366,.712,.023),PALE)
	_block(Vector3(-.239,1.751,.141),Vector3(.218,.219,.012),LINEN)
	_block(Vector3(-.239,1.751,.148),Vector3(.149,.047,.007),GREEN)
	_block(Vector3(-.239,1.751,.149),Vector3(.047,.149,.007),GREEN)
	for i in 4:
		_block(Vector3(-.24,1.411+.02*i,.139),Vector3(.235,.008,.012),PLATE)
	for i in 3:
		var y := 1.338+.231*i
		_block(Vector3(.196,y,.124),Vector3(.45,.014,.056),PALE)
		for k in 4:
			if rng.randf()<.16:
				continue
			var x := .043+.100*k
			if i==0:
				_turn(Vector3(x,y+.087,.139),[Vector2(.038,-.08),Vector2(.038,.038),
					Vector2(.024,.06),Vector2(.024,.074),Vector2(0.,.074)],OAK,0.,10)
				_turn(Vector3(x,y+.059,.139),[Vector2(.039,-.029),Vector2(.039,.027)],LINEN,0.,10)
			else:
				_block(Vector3(x,y+.087,.134),Vector3(.084,.151,.048),CARDS[rng.randi_range(0,4)])
				_block(Vector3(x,y+.114,.161),Vector3(.082,.026,.013),GREEN)
	_block(Vector3(-.046,1.68,.146),Vector3(.034,.152,.053),BRASS)

func _damper(rng: RandomNumberGenerator) -> void:
	# One bent edge and imperfect slats; a seam down one side of the casing.
	var old:=rng.randf()<.6
	var base:=Color("#8a8571") if old else PALE
	_block(Vector3(0,2.241,.045),Vector3(1.33,.412,.097),base)
	_block(Vector3(-.103,2.243,.094),Vector3(1.029,.323,.021),PLATE)
	for k in 8:
		var twist:=rng.randf_range(-.023,.012) if k==2 and old else 0.
		var rot:=Basis(Vector3.BACK,twist)*Basis(Vector3.RIGHT,.42)
		_block(Vector3(-.103,2.11+.038*k,.115),Vector3(1.011,.013,.043),base,0.,rot)
	for k in 5:
		_block(Vector3(.458+.032*k,2.28,.097),Vector3(.015,.136,.013),GREEN)
	_block(Vector3(.516,2.14,.096),Vector3(.139,.051,.011),LINEN)
	_block(Vector3(.488,2.14,.105),Vector3(.061,.025,.009),RED)
	for x in [-.631,.632]:
		for y in [2.065,2.411]:
			_block(Vector3(x,y,.099),Vector3(.014,.014,.014),BROWN)

func _time_clock(rng: RandomNumberGenerator) -> void:
	# Clock in. Different columns of timecards are missing on each floor.
	_block(Vector3(0,1.665,.024),Vector3(1.02,.84,.054),BROWN)
	for side in [-1,1]:
		var x := .354*float(side)
		_block(Vector3(x,1.665,.052),Vector3(.235,.767,.029),PLATE)
		for k in 7:
			var y := 1.318+.104*k
			if rng.randf()<.82:
				_block(Vector3(x,y+.045,.08),Vector3(.167,.093,.021),LINEN,0.,Basis(Vector3.BACK,rng.randf_range(-.05,.05)))
				_block(Vector3(x+.038,y+.076,.092),Vector3(.048,.011,.007),RED)
			_block(Vector3(x,y,.099),Vector3(.211,.043,.044),OAK)
	_block(Vector3(0,1.707,.089),Vector3(.382,.536,.095),GREEN)
	_block(Vector3(0,1.807,.142),Vector3(.325,.161,.016),PLATE)
	_block(Vector3(0,1.574,.145),Vector3(.297,.043,.018),PLATE)
	_block(Vector3(0,1.546,.161),Vector3(.327,.017,.045),BRASS)
	_block(Vector3(.012,1.616,.163),Vector3(.167,.084,.010),LINEN,0.,Basis(Vector3.RIGHT,-.16))
	for k in 4:
		_block(Vector3(-.10+.066*k,1.808,.156),Vector3(.044,.093,.012),LINEN,.092)
		_block(Vector3(-.10+.066*k,1.808,.166),Vector3(.044,.009,.009),BROWN)

# These props never hold a supported item, a player seat or a vault target.
# Use only fitted GLBs, retaining their original hull and authored transform.
static func exchange(floor_node: Node3D, bp: FloorBlueprint) -> void:
	if bp.theme_id not in ["COMMERCIAL","OFFICE","ARCHIVE","SAFE_FLOOR"]:
		return
	var filled := {}
	var candidates := {}
	for f in bp.furniture:
		if f.kind not in ["filing_cabinet","printer_unit"] or f.pos.y>.01 or not f.get("solid",true):
			continue
		if f.get("is_mimic_candidate",false) or f.get("asset_id","") not in ["","filing_cabinet","printer"]:
			continue
		candidates[f.pos]=f.room_id
	for item in floor_node.get_children():
		if not item is Node3D or not candidates.has(item.position):
			continue
		var rid: int=candidates[item.position]
		if filled.has(rid) or filled.size()>=3:
			continue
		var room: Dictionary=bp.rooms[rid]
		if room.get("service_kitchen",false) or room.room_type in ["restroom","service_kitchen","armoury"]:
			continue
		var model:=item.get_node_or_null("Model") as Node3D
		if not model or not model.visible:
			continue
		var is_press:=model.scene_file_path.ends_with("/filing_cabinet.glb")
		if not is_press and not model.scene_file_path.ends_with("/printer.glb"):
			continue
		var salt:=posmod(hash([bp.seed_hash,item.position,1159]),100)
		if salt>51 and not (is_press and room.is_spawn):
			continue
		var size := BOUNDS.visual_bounds(item).size
		if size.x<.42 or size.z<.37 or size.y<.79:
			continue
		var replacement := new()
		var title: String
		if not is_press:
			title="ListeningStation"
			replacement._receiver()
		elif bp.theme_id=="COMMERCIAL" or (bp.theme_id=="OFFICE" and salt<52):
			title="ColdDrinks"
			replacement._drinks(salt)
		else:
			title="CorrespondenceIndex"
			replacement._catalogue(salt)
		var batch:=MeshInstance3D.new()
		batch.mesh=replacement._bake()
		batch.name=title
		batch.scale=size
		batch.set_meta("original_extent",size)
		batch.set_meta("room",rid)
		item.add_child(batch)
		if title=="ColdDrinks":
			_letter(item,Vector3(0,.925,.477)*size,Basis.IDENTITY,"C O L D   /   24",.036,RED)
		model.visible=false
		filled[rid]=true

# Unit-space designs with their visible base at zero and feet inset.
func _plinth(paint: Color) -> void:
	_block(Vector3(0,.048,0),Vector3(.912,.096,.88),PLATE)
	_block(Vector3(0,.114,0),Vector3(.987,.042,.979),paint)

func _catalogue(salt: int) -> void:
	_plinth(OAK)
	_block(Vector3(0,.53,-.056),Vector3(.94,.827,.853),BROWN)
	for x in [-.475,.475]:
		_block(Vector3(x,.53,-.012),Vector3(.048,.818,.926),OAK)
	_block(Vector3(0,.964,0),Vector3(1.,.072,1.),OAK)
	_block(Vector3(0,.944,0),Vector3(.978,.012,1.),BRASS)
	for i in 3:
		for j in 7:
			var p:=Vector3(-.297+.297*i,.193+.111*j,.398)
			_block(p,Vector3(.286,.104,.091),OAK.lightened(float(posmod(salt+i+3*j,5))*.021))
			_block(p+Vector3(0,.013,.054),Vector3(.146,.033,.018),BRASS)
			_block(p+Vector3(0,.014,.066),Vector3(.12,.021,.008),LINEN if posmod(salt+3*i+j,4)>0 else BROWN)
			_block(p+Vector3(0,-.016,.068),Vector3(.076,.012,.051),BROWN)

func _drinks(salt: int) -> void:
	_plinth(GREEN)
	_block(Vector3(0,.55,-.087),Vector3(.986,.89,.812),GREEN)
	_block(Vector3(0,.598,.332),Vector3(.893,.724,.042),PLATE)
	_block(Vector3(0,.918,.376),Vector3(.981,.155,.171),PALE)
	_block(Vector3(0,.919,.462),Vector3(.911,.109,.018),LINEN,.24)
	for side in [-.461,.461]:
		_block(Vector3(side,.511,.361),Vector3(.066,.748,.253),GREEN)
	for r in 4:
		var y:=.307+.136*r
		for k in 5:
			if posmod(salt+3*r+5*k,8)==0:
				continue
			var x:= -.317+.157*k
			var tint: Color = [GREEN,RED,BRASS,PALE][posmod(r*2+k+salt,4)]
			_turn(Vector3(x,y,.405),[Vector2(.057,0),Vector2(.068,.006),Vector2(.068,.098),
				Vector2(.055,.105),Vector2(0.,.105)],tint,.14,10)
			_turn(Vector3(x,y,.405),[Vector2(.056,.103),Vector2(.056,.107),Vector2(.045,.107),Vector2(.045,.105)],PALE,.025,10)
			_block(Vector3(x,y+.061,.475),Vector3(.034,.018,.006),tint.darkened(.11),.013,Basis(Vector3.BACK,.29))
			_turn(Vector3(x,y,.405),[Vector2(.069,.047),Vector2(.069,.075)],LINEN,.095,10)
		_block(Vector3(0,y-.008,.41),Vector3(.867,.016,.178),PALE)
		_block(Vector3(0,y-.012,.489),Vector3(.858,.009,.007),LINEN,.26)
	_block(Vector3(0,.199,.386),Vector3(.899,.123,.211),GREEN)
	for k in 3:
		_block(Vector3(-.03,.173+.026*k,.496),Vector3(.728,.012,.006),PLATE)
	for x in [-.413,-.353,.324,.384]:
		_block(Vector3(x,.921,.475),Vector3(.023,.066,.011),GREEN)
	for i in 6:
		_block(Vector3(.491,.738+.02*i,-.242),Vector3(.013,.009,.238),PLATE)
	_block(Vector3(-.012,.891,.476),Vector3(.489,.005,.007),RED)

func _receiver() -> void:
	# Wooden reel-to-reel equipment chest; the lid and both capstans lean
	# back from the operator. No new electronics, pickups or interaction.
	_plinth(OAK)
	_block(Vector3(0,.252,-.01),Vector3(.962,.279,.972),OAK)
	for k in 5:
		_block(Vector3(0,.185+.038*k,.477),Vector3(.793,.014,.017),PLATE)
	_block(Vector3(0,.410,0),Vector3(1.,.041,1.),BROWN)
	_block(Vector3(0,.704,-.052),Vector3(.952,.553,.626),OAK)
	_block(Vector3(0,.707,.278),Vector3(.897,.531,.04),PALE)
	_block(Vector3(0,.985,-.044),Vector3(.973,.030,.701),OAK)
	for i in 2:
		var rotor:=Vector3(-.214+.428*i,.787,.324)
		for j in 15:
			var twist:=Basis(Vector3.BACK,j*TAU/15.)
			for spec in [[.180,.026,PLATE],[.157,.042,BRASS],[.062,.068,BROWN]]:
				var d:=float(spec[0])
				var h:=float(spec[1])
				_block(rotor+twist*Vector3(0.,.365*d,h*.5),Vector3(.408*d,.747*d,h),spec[2],0.,twist)
		for j in 3:
			var axis:=Basis(Vector3.BACK,j*TAU/3.+.32*i)
			_block(rotor+axis*Vector3(0,.060,.06),Vector3(.021,.084,.018),PLATE,0.,axis)
		_block(rotor+Vector3(0,0,.092),Vector3(.066,.044,.052),LINEN)
	_block(Vector3(-.182,.539,.314),Vector3(.387,.099,.03),PLATE)
	for i in 5:
		_block(Vector3(-.335+i*.075,.538,.367),Vector3(.059,.062,.077),LINEN if i!=1 else RED)
	for x in [.12,.289]:
		_block(Vector3(x,.534,.336),Vector3(.096,.065,.083),BROWN)

