extends RefCounted
## Original physically supported MEP kit for the dry data center and the
## shallow-water plant. It does not run on the fully submerged scenario.
const PALETTE := {
	"galv":Color("#77848a"),"dark":Color("#29363c"),"reinforce":Color("#505e60"),
	"muted":Color("#626c64"),"pipe":Color("#63928d"),"return":Color("#7d8589"),
	"warning":Color("#c6a161"),"cyan":Color("#6394a1"),"ink":Color("#172529"),
	"paper":Color("#c0c7b7"),"copper":Color("#987761"),"black_cable":Color("#282f34"),
	"blue_cable":Color("#435b73"),"teal_cable":Color("#4d7172"),"amber_cable":Color("#a08455"),
	"needle":Color("#eee4b9"),"concrete":Color("#596061"),"sight":Color("#46757c"),
	"water_led":Color("#82c6b3")
}
const ROOM_SERVICE := "water_treatment"
const METERING_PUMP := "res://assets/models/third_party/plant-metering-pump.glb"
const MOUNT := preload("res://src/rendering/PlacementSurfaces.gd")
static var _metering_scene: PackedScene
const EPS := .018
const PLAYER_RADIUS := .34
var _bp: FloorBlueprint
var _kit: Node3D
var _nav: Node3D
var _materials := {}
var _boxes := {}
var _rods := {}
var _blocks: Array[Rect2] = []
var _holes: Array[Vector2i] = []
var _controls: Array[Vector2] = []
var _duct_count := 0
var _pipe_count := 0
var _anchor_count := 0
var _vessels := 0
var _pump_count := 0
var _metering_count := 0
var _rack_endpoints := 0
var _ceiling_origins: Array[Vector3] = []
var _wall_origins: Array[Vector3] = []
var _skid_sites: Array[Vector3] = []

static func populate(parent: Node3D, bp: FloorBlueprint, navigation: Node3D, cutouts: Array[Vector2i]) -> Array[Node3D]:
	var overhead: Array[Node3D] = []
	if bp.theme_id not in ["DATACENTER","POOL"]:
		return overhead
	var art := new()
	art._bp = bp
	art._nav = navigation
	art._holes = cutouts
	art._kit = Node3D.new()
	art._kit.name = "SuspendedServiceTrays" if bp.theme_id == "DATACENTER" else "WaterTreatmentServices"
	parent.add_child(art._kit)
	if bp.theme_id == "DATACENTER":
		for room in bp.rooms:
			if not room["is_exit"] and str(room["room_type"]) in ["server_hall","control_room","electrical_room"]:
				art._rack_cabling(room)
		# In very small fallback maps the arrival room can be the only room
		# without an architectural role. Dress it conservatively.
		if art._duct_count == 0 and not bp.rooms.is_empty():
			art._rack_cabling(bp.rooms[0])
		overhead.append(art._kit)
	else:
		for room in bp.rooms:
			if not room["is_spawn"] and not room["is_exit"] and str(room["room_type"]) == ROOM_SERVICE:
				art._plant(room)
	art._bake()
	art._kit.set_meta("tray_runs",art._duct_count)
	art._kit.set_meta("wall_runs",art._pipe_count)
	art._kit.set_meta("physical_anchors",art._anchor_count)
	art._kit.set_meta("reservoirs",art._vessels)
	art._kit.set_meta("pumps",art._pump_count)
	art._kit.set_meta("metering_pumps",art._metering_count)
	art._kit.set_meta("connected_racks",art._rack_endpoints)
	art._kit.set_meta("ceiling_origins",art._ceiling_origins)
	art._kit.set_meta("wall_origins",art._wall_origins)
	art._kit.set_meta("skid_sites",art._skid_sites)
	return overhead

func _rack_cabling(room: Dictionary) -> void:
	var r: Rect2i = room["rect"]
	if r.size.x<2 or r.size.y<2:
		return
	var b := Rect2(Vector2(r.position)*_bp.cell_size,Vector2(r.size)*_bp.cell_size)
	var n := Vector3.RIGHT if b.size.x>b.size.y else Vector3.BACK
	var side := Vector3(-n.z,0,n.x)
	var span := maxf(b.size.x,b.size.y)
	var width := minf(b.size.x,b.size.y)
	var center := Vector3(b.get_center().x,_bp.ceiling_height-.40,b.get_center().y)
	var a := center-n*(span*.5-.78)+side*minf(width*.26,1.85)
	var z := center+n*(span*.5-.78)+side*minf(width*.26,1.85)
	if (z-a).length()<2.15:
		return
	_ladder(a,z,.48,true)
	var offer := (a+z)*.5+n*minf(1.08,span*.17)
	var spur := offer-side*minf(1.98,width*.37)
	_ladder(offer,spur,.38,false)
	var bridge := (a+z)*.5-n*minf(1.55,span*.20)
	if width>5.10:
		_ladder(bridge,bridge+side*minf(1.28,width*.28),.35,false)
	var local_racks:Array[Vector3]=[]
	for f in _bp.furniture:
		if int(f["room_id"]) != int(room["id"]) or str(f["kind"]) != "server_rack":
			continue
		var p:Vector3=f["pos"]
		p.y=float(f.get("height",1.93))-.02
		local_racks.append(p)
	local_racks.sort_custom(func(p:Vector3,q:Vector3):return Vector2(p.x-a.x,p.z-a.z).length_squared()<Vector2(q.x-a.x,q.z-a.z).length_squared())
	# Link only when a rack sits reasonably close to a main trunk; the
	# short descending sleeve lands on the rack cabinet lid.
	for i in mini(local_racks.size(),3):
		var p := local_racks[i]
		var proj := a+n*clampf((p-a).dot(n),.45,span-2.0)
		var rise := Vector3(p.x,proj.y,p.z)
		if not _under_roof(proj) or not _under_roof(rise) or p.distance_to(proj)>3.2:
			continue
		if proj.distance_to(rise)>.44:
			_ladder(proj,rise,.27,false)
		_run(rise+Vector3.UP*.035,p,.049,"dark")
		_run(rise+Vector3.UP*.022,p+Vector3.UP*.019,.039,"blue_cable")
		_box(p+Vector3.UP*.035,Vector3(.23,.074,.21),"galv")
		_rack_endpoints+=1

func _under_roof(p: Vector3) -> bool:
	var c:=_bp.world_to_cell(p)
	return _bp.is_walkable(c.x,c.y) and not c in _holes

func _ladder(from: Vector3, to: Vector3, w: float, main: bool) -> void:
	var length:=from.distance_to(to)
	if length<.40:
		return
	var yaw:=atan2((to-from).x,(to-from).z)
	var across:=Vector3(cos(yaw),0,-sin(yaw))
	var forward:Vector3=(to-from)/length
	for i in range(ceili(length/.45)+1):
		if not _under_roof(from.lerp(to,float(i)/ceili(length/.45))):
			return
	_duct_count+=1
	var mid:Vector3=(from+to)*.5
	for sg:float in [-1.0,1.0]:
		_box(mid+across*sg*w*.5+Vector3.DOWN*.062,Vector3(.036,.096,length),"galv",yaw)
		_box(mid+across*sg*(w*.5-.017)+Vector3.UP*.001,Vector3(.068,.022,length),"reinforce",yaw)
		_box(mid+across*sg*w*.5+Vector3.DOWN*.108,Vector3(.045,.012,length),"dark",yaw)
	for rung in range(maxi(2,ceili(length/.32))):
		var u:float=(float(rung)+.50)/maxi(2,ceili(length/.32))
		_box(from.lerp(to,u)+Vector3.DOWN*.079,Vector3(w,.033,.060),"galv",yaw)
	var colors:=["black_cable","blue_cable","amber_cable","teal_cable","dark","black_cable"]
	var line_count:=6 if main else 3
	for layer in range(line_count):
		var offset:=across*w*(.73*(float(layer)+.5)/float(line_count)-.365)
		_run(from+offset+Vector3.DOWN*.034,to+offset+Vector3.DOWN*.034,.021 if main else .017,colors[layer])
	var support_total:=maxi(2,ceili(length/1.92))
	for i in support_total:
		var m:=from.lerp(to,lerpf(.10,.89,float(i)/float(support_total-1)))
		_box(m+Vector3.DOWN*.131,Vector3(w+.18,.042,.082),"reinforce",yaw)
		for dir:float in [-1.0,1.0]:
			var stem:=m+across*dir*(w*.5+.061)
			var slab:=Vector3(stem.x,_bp.ceiling_height-.012,stem.z)
			_run(stem+Vector3.DOWN*.132,slab,.012,"galv")
			_box(slab,Vector3(.12,.035,.12),"reinforce",yaw)
			_ceiling_origins.append(slab)
			_box(stem+Vector3.DOWN*.129,Vector3(.044,.040,.044),"dark",yaw)
			_anchor_count+=1
		if i%2==0:
			_box(m+across*(w*.5+.023)+Vector3.DOWN*.054,Vector3(.007,.036,.17),"warning",yaw)
			if main:
				_label("FIBRE / A",m+across*(w*.5+.028)+Vector3.DOWN*.053,yaw+PI*.5,.0019,Color("#263530"))

func _room_metrics(room: Dictionary) -> Rect2:
	var r: Rect2i=room["rect"]
	return Rect2(Vector2(r.position)*_bp.cell_size,Vector2(r.size)*_bp.cell_size)

func _wall_runs(room: Dictionary) -> Array[Dictionary]:
	var r: Rect2i=room.rect
	var bounds:=_room_metrics(room)
	var out: Array[Dictionary] = []
	for dir:Vector2i in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
		var along_x:=dir.y!=0
		var steps:=r.size.x if along_x else r.size.y
		var first: int=-1
		var face:=bounds.position.y if dir==Vector2i.UP else bounds.end.y
		if not along_x:
			face=bounds.position.x if dir==Vector2i.LEFT else bounds.end.x
		var origin:=bounds.position.x if along_x else bounds.position.y
		for i in range(steps+1):
			var cell:=Vector2i(r.position.x+i,r.position.y if dir==Vector2i.UP else r.end.y-1) if along_x else Vector2i(r.position.x if dir==Vector2i.LEFT else r.end.x-1,r.position.y+i)
			var solid:=i<steps and _bp.get_cell(cell.x+dir.x,cell.y+dir.y)==FloorBlueprint.CellType.WALL and not (cell+dir) in _holes
			if solid:
				if first<0:
					first=i
			elif first>=0:
				var start:=origin+float(first)*_bp.cell_size
				var end:=origin+float(i)*_bp.cell_size
				var a:=Vector3(start,0,face) if along_x else Vector3(face,0,start)
				var b:=Vector3(end,0,face) if along_x else Vector3(face,0,end)
				out.append({"start":a,"end":b,"normal":Vector3(-dir.x,0,-dir.y),"length":end-start})
				first=-1
	out.sort_custom(func(a:Dictionary,b:Dictionary):return a.length>b.length)
	return out

func _plant(room: Dictionary) -> void:
	var runs:=_wall_runs(room)
	if runs.is_empty():
		return
	for i in mini(3,runs.size()):
		if runs[i].length>1.61:
			_pipe_run(runs[i],i)
	var plaque: Dictionary = runs[0]
	var sign_face:Vector3=plaque.normal
	var sign_yaw:=atan2(sign_face.x,sign_face.z)
	var sign_at:Vector3=(plaque.start+plaque.end)*.5+sign_face*.093+Vector3.UP*2.57
	_box(sign_at,Vector3(1.77,.33,.068),"ink",sign_yaw)
	_box(sign_at+Vector3(cos(sign_yaw),0,-sin(sign_yaw))*.82+sign_face*.039,Vector3(.065,.26,.014),"warning",sign_yaw)
	_label("WATER TREATMENT",sign_at+sign_face*.040+Vector3.UP*.052,sign_yaw,.0037,Color("#d0d7c0"))
	_label("SERVICE PLANT  /  R-02",sign_at+sign_face*.040-Vector3.UP*.062,sign_yaw,.00235,Color("#90a39e"))
	var region:=_room_metrics(room)
	_controls.clear()
	var existing := _obstacles(room)
	var got := false
	# Prefer a complete single plinth (tank and pump) aligned along one
	# uninterrupted masonry bay. Try smaller equipment on narrow wall runs.
	for sep:float in [2.42,1.77]:
		if got:break
		for wall in runs:
			var a:Vector3=wall.start
			var b:Vector3=wall.end
			var dir:Vector3=(b-a).normalized()
			var inside:Vector3=wall.normal
			if float(wall.length)<sep+.26: continue
			for shift:float in [.5,.24,.76,.09,.91]:
				var padded:=sep*.5+.120
				var p:=a+dir*lerpf(padded,float(wall.length)-padded,shift)+inside*.66
				var space:=Vector2(sep,1.18)
				var yaw:=atan2(inside.x,inside.z)
				var h:=_flat_rect(p,space,yaw)
				if not _safe_island(room,region,h,existing):
					continue
				_reservoir_skid(p,inside,space,yaw,sep>=2.4)
				_blocks.append(h)
				got=true
				break
			if got:break
	if not got:
		# Some layouts carve the entire wall into connected door openings. A
		# smaller pair is still legal in the reserved dry-side service area.
		var ext:=region.size
		for dx:float in [-.28,.28]:
			if got:break
			for dz:float in [-.31,.31]:
				var at:=region.get_center()+Vector2(ext.x*dx,ext.y*dz)
				var pos:=Vector3(at.x,0,at.y)
				var size:=Vector2(1.74,.91)
				var h:=_flat_rect(pos,size,0.0)
				if not _safe_island(room,region,h,existing):continue
				_reservoir_skid(pos,Vector3.BACK,size,0.0,false)
				_blocks.append(h)
				got=true
				break

func _obstacles(room: Dictionary) -> Array[Rect2]:
	var data: Array[Rect2] = []
	for f in _bp.furniture:
		var p:Vector3=f["pos"]
		if int(f["room_id"])==int(room["id"]) and p.y<.26 and f.get("solid",true):
			data.append(_flat_rect(p,f["size"],f["rot_y"]))
	for x in _bp.items+_bp.interactables+_bp.enemies:
		if int(x.get("room_id",-1))==int(room["id"]):
			var p:Vector3=x["pos"]
			_controls.append(Vector2(p.x,p.z))
	return data

func _safe_island(room: Dictionary, bounds: Rect2, h: Rect2, existing: Array[Rect2]) -> bool:
	if not bounds.grow(-.033).encloses(h):
		return false
	for r in existing+_blocks:
		if h.grow(.22).intersects(r):
			return false
	for p in _controls:
		if h.grow(1.04).has_point(p):
			return false
	var rd: Rect2i=room.rect
	var entrances: Array[Vector2] = []
	for x in range(rd.position.x,rd.end.x):
		_connection(room,Vector2i(x,rd.position.y),Vector2i.UP,entrances)
		_connection(room,Vector2i(x,rd.end.y-1),Vector2i.DOWN,entrances)
	for z in range(rd.position.y,rd.end.y):
		_connection(room,Vector2i(rd.position.x,z),Vector2i.LEFT,entrances)
		_connection(room,Vector2i(rd.end.x-1,z),Vector2i.RIGHT,entrances)
	for p in entrances:
		if h.grow(1.10).has_point(p):
			return false
	for d in _bp.doors:
		var p:Vector3=_bp.cell_to_world(d["cell"])
		if h.grow(1.20).has_point(Vector2(p.x,p.z)):
			return false
	return _service_aisle_connected(bounds,entrances,existing,h)

func _connection(room: Dictionary, tile: Vector2i, step: Vector2i, entries: Array[Vector2]) -> void:
	var n:=tile+step
	if _bp.get_room_at(n.x,n.y)==int(room["id"]) or not _bp.is_walkable(n.x,n.y):
		return
	var p:=_bp.cell_to_world(tile)+Vector3(step.x,0,step.y)*(_bp.cell_size*.5-.38)
	entries.append(Vector2(p.x,p.z))

func _service_aisle_connected(bounds:Rect2,starts:Array[Vector2],occupied:Array[Rect2],island:Rect2)->bool:
	var scale := .39
	var dims:=Vector2i((bounds.size-Vector2.ONE*.58)/scale)
	var base:=bounds.position+Vector2.ONE*.33
	var movable:={}
	var extra:=island.grow(.46)
	for y in range(dims.y):
		for x in range(dims.x):
			var pt:=base+Vector2(x,y)*scale
			if extra.has_point(pt):continue
			var free:=true
			for box in occupied:
				if box.grow(PLAYER_RADIUS).has_point(pt):
					free=false
					break
			if free:movable[Vector2i(x,y)]=true
	if movable.is_empty():
		return false
	var goals:=starts.duplicate()
	goals.append(bounds.get_center())
	var close: Array[Vector2i]=[]
	for p in goals:
		var dist:=INF
		var sample:=Vector2i.ZERO
		for c:Vector2i in movable:
			var v:=base+Vector2(c)*scale
			if v.distance_squared_to(p)<dist:
				sample=c;dist=v.distance_squared_to(p)
		if dist>.85*.85:return false
		close.append(sample)
	var seen:={close[0]:true}
	var queue:Array[Vector2i]=[close[0]]
	var i:=0
	while i<queue.size():
		var c:=queue[i]
		i+=1
		for d:Vector2i in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
			var next:=c+d
			if movable.has(next) and not seen.has(next):
				seen[next]=true;queue.append(next)
	for p in close:
		if not seen.has(p):return false
	return true

func _pipe_run(wall: Dictionary, hand: int) -> void:
	var a:Vector3=wall.start
	var b:Vector3=wall.end
	var normal:Vector3=wall.normal
	var direction:Vector3=(b-a).normalized()
	var yaw:=atan2(normal.x,normal.z)
	var length:=a.distance_to(b)-.72
	a+=direction*.36;b-=direction*.36
	var mount_dist:float=.22 if hand%2==0 else .27
	for channel in range(2):
		var y:=1.61+float(channel)*.49
		var radius:=.061 if channel==0 else .086
		var first:=a+Vector3.UP*y+normal*mount_dist
		var last:=b+Vector3.UP*y+normal*mount_dist
		var pigment:="pipe" if channel==0 else "return"
		_run(first,last,radius,pigment)
		_pipe_count+=1
		var supports:=maxi(2,ceili(length/1.55))
		for c in range(supports):
			var pos:=first.lerp(last,lerpf(.12,.89,float(c)/float(supports-1)))
			var plate:=pos-normal*(mount_dist-.014)
			_box(plate,Vector3(.19,.22,.029),"reinforce",yaw)
			_wall_origins.append(plate)
			_box(plate+(pos-plate)*.51+Vector3.DOWN*(radius+.028),Vector3(.048,.066,mount_dist+.022),"galv",yaw)
			_run(pos-direction*.056,pos+direction*.056,radius+.017,"galv")
			for dy:float in [-.076,.078]:
				_box(plate+Vector3.UP*dy+normal*.030,Vector3(.042,.036,.019),"dark",yaw)
			_anchor_count+=1
		for tip:Vector3 in [first,last]:
			var joint:=tip-normal*.15
			_run(tip,joint,radius,pigment)
			_run(joint,tip-normal*(mount_dist-.014),radius+.019,"galv")
			_run(tip-normal*(mount_dist-.013),tip-normal*(mount_dist+.012),radius+.034,"dark")
		var tap:Vector3=first.lerp(last,.38 if channel==0 else .62)
		_run(tap-direction*.15,tap+direction*.15,radius+.026,"reinforce")
		_run(tap,tap+normal*.18,radius*.49,"galv")
		_handwheel(tap+normal*.19,normal,.142,"warning" if channel==0 else "return")
		_box(tap+direction*.41+normal*(radius+.013),Vector3(.21,.065,.024),"warning",yaw)
		_label("OUT" if channel==0 else "RCL",tap+direction*.41+normal*(radius+.028),yaw,.0018,Color("#293637"))

func _reservoir_skid(p: Vector3, forward: Vector3, size: Vector2, yaw: float, large: bool) -> void:
	var side:=Vector3(forward.z,0,-forward.x)
	var base_y:float=.02
	var base:=p+Vector3.UP*base_y
	_box(base+Vector3.DOWN*.029,Vector3(size.x,.154,size.y),"concrete",yaw)
	_box(base+Vector3.UP*.057,Vector3(size.x-.049,.028,size.y-.048),"dark",yaw)
	var vessel:=base-side*(.49 if large else .36)-forward*.086
	var pump:=base+side*(.54 if large else .39)-forward*.042
	var r:=.445 if large else .337
	var h:=1.76 if large else 1.45
	_run(vessel+Vector3.UP*.186,vessel+Vector3.UP*(h+.07),r,"pipe")
	_run(vessel+Vector3.UP*(h+.052),vessel+Vector3.UP*(h+.124),r*.943,"galv")
	_run(vessel+Vector3.UP*(h+.12),vessel+Vector3.UP*(h+.168),r*.835,"pipe")
	_run(vessel+Vector3.UP*.169,vessel+Vector3.UP*.228,r+.028,"galv")
	for band:float in [.46,1.16]:
		_run(vessel+Vector3.UP*band,vessel+Vector3.UP*(band+.059),r+.012,"reinforce")
	for dir:float in [-1.0,1.0]:
		_box(vessel+side*(r*.57*dir)+Vector3.UP*.125,Vector3(.105,.142,.53),"reinforce",yaw)
	var sight:=vessel+forward*(r+.014)+side*(r*.23)
	_box(sight+Vector3.UP*.77,Vector3(.082,.75,.04),"reinforce",yaw)
	_box(sight+Vector3.UP*.76+forward*.026,Vector3(.029,.66,.012),"ink",yaw)
	_box(sight+Vector3.UP*.58+forward*.033,Vector3(.019,.30,.009),"water_led",yaw)
	for k in 7:
		_box(sight+Vector3.UP*(.47+k*.091)+side*.034+forward*.034,
			Vector3(.021,.011,.006),"paper",yaw)
	var panel:=vessel+Vector3.UP*1.415+forward*(r+.026)-side*(r*.13)
	_box(panel,Vector3(.53 if large else .43,.157,.031),"dark",yaw)
	_label("SERVICE / R02",panel+forward*.023,yaw,.00235,Color("#d6d5bd"))
	# Frame-mounted motor, flanges and return line. Every outlet has a
	# visible connection to a housing or skid (no interrupted air pipes).
	_box(pump+Vector3.UP*.12,Vector3(.60,.116,.58),"galv",yaw)
	var motor:=pump+Vector3.UP*.325
	_run(motor-forward*.22,motor+forward*.24,.224 if large else .172,"reinforce")
	_run(motor+forward*.17,motor+forward*.255,.226 if large else .174,"dark")
	for i in range(9):
		var fin:=motor+forward*(-.190+i*.036)
		_run(fin,fin+forward*.012,.231 if large else .182,"galv")
	_box(motor+Vector3.UP*.147,Vector3(.27,.11,.245),"dark",yaw)
	_box(motor+Vector3.UP*.153+forward*.124,Vector3(.14,.048,.019),"warning",yaw)
	var discharge:=pump+Vector3.UP*.77
	_run(motor,discharge,.075,"return")
	_run(discharge,vessel+Vector3.UP*.77,.075,"return")
	_run(discharge-side*.070,discharge+side*.064,.112,"galv")
	_run(vessel+Vector3.UP*.77+side*.18,vessel+Vector3.UP*.77+side*.35,.108,"galv")
	_handwheel(discharge+Vector3.UP*.13,Vector3.UP,.112,"warning")
	var dip:=vessel+Vector3.UP*(h+.166)
	_run(dip,dip+Vector3.UP*.25,.067,"return")
	_run(dip+Vector3.UP*.225,dip+Vector3.UP*.27,.105,"galv")
	_box(base-forward*size.y*.5+Vector3.UP*.061,Vector3(size.x-.09,.045,.025),"warning",yaw)
	_vessels+=1
	_pump_count+=1
	if large:
		_attach_metering_pump(base,side,forward,yaw,motor)
	_skid_sites.append(p)
	_plant_collision(p,size,yaw,h+.17,r)

func _attach_metering_pump(base:Vector3,side:Vector3,forward:Vector3,yaw:float,motor:Vector3)->void:
	# CC0 support accessory is set on the front of the existing cast-metal
	# skid. Same route/walk clearance as the original equipment island.
	if _metering_scene==null and ResourceLoader.exists(METERING_PUMP,"PackedScene"):
		_metering_scene=load(METERING_PUMP) as PackedScene
	if _metering_scene==null:
		return
	var prop:=_metering_scene.instantiate() as Node3D
	prop.name="InnersceneMeteringPump"
	var contact:=base+side*.55+forward*.391
	var mold:=MOUNT.visual_bounds(prop)
	if mold.has_surface():
		contact+=Vector3(-(mold.position.x+mold.size.x*.5),0.0,-(mold.position.z+mold.size.z*.5)).rotated(Vector3.UP,yaw)
	prop.position=contact
	prop.rotation.y=yaw
	_kit.add_child(prop)
	MOUNT.lower_to(prop,base.y+.071)
	var port:=prop.position+Vector3(.147,.222,-.003).rotated(Vector3.UP,yaw)
	var riser:=port+Vector3.UP*.11
	var main_stub:=motor+forward*.20+Vector3.UP*.07
	_run(port,riser,.019,"copper")
	_run(riser,main_stub,.019,"copper")
	_run(riser+Vector3.DOWN*.023,riser+Vector3.UP*.025,.032,"galv")
	_metering_count+=1


func _plant_collision(p: Vector3, footprint: Vector2, yaw: float, h: float, radius: float) -> void:
	var foundation:=StaticBody3D.new()
	foundation.name="ReservoirSkidCollision"
	foundation.collision_layer=1
	foundation.collision_mask=0
	foundation.position=p
	foundation.rotation.y=yaw
	_nav.add_child(foundation)
	_hull(foundation,Vector3(0,.32,0),Vector3(footprint.x,.64,footprint.y))
	_hull(foundation,Vector3(-(footprint.x*.20),h*.50,-.086),Vector3(radius*1.91,h,radius*1.91))
	_anchor_count+=3

func _hull(parent: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var sh:=BoxShape3D.new()
	sh.size=size
	var c:=CollisionShape3D.new()
	c.shape=sh
	c.position=at
	parent.add_child(c)

func _flat_rect(p: Vector3,size: Vector2,yaw:float)->Rect2:
	var sx:=absf(cos(yaw))*size.x+absf(sin(yaw))*size.y
	var sz:=absf(sin(yaw))*size.x+absf(cos(yaw))*size.y
	return Rect2(Vector2(p.x,p.z)-Vector2(sx,sz)*.5,Vector2(sx,sz))

func _handwheel(center: Vector3, normal: Vector3, r: float, key: String) -> void:
	var reference:=Vector3.FORWARD if absf(normal.dot(Vector3.UP))>.75 else Vector3.UP
	var u:=normal.cross(reference).normalized()
	var v:=u.cross(normal).normalized()
	for i in 12:
		var a:=TAU*float(i)/12.0
		var b:=TAU*float(i+1)/12.0
		_run(center+(u*cos(a)+v*sin(a))*r,center+(u*cos(b)+v*sin(b))*r,.014,key)
	for k in 3:
		var a:=TAU*float(k)/3.0
		_run(center,center+(u*cos(a)+v*sin(a))*r,.011,key)
	_run(center-normal*.027,center+normal*.022,.038,"dark")

func _label(t: String, p: Vector3, yaw: float, scale_pixels: float, pigment: Color) -> void:
	var l:=Label3D.new()
	l.text=t;l.position=p;l.rotation.y=yaw
	l.pixel_size=scale_pixels;l.font_size=22;l.outline_size=0
	l.modulate=pigment
	_kit.add_child(l)

func _box(p: Vector3, size: Vector3, mat: String, yaw := 0.0) -> void:
	_put(_boxes,mat,Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),p))

func _run(a: Vector3,b: Vector3,r: float,mat: String) -> void:
	var vec:=b-a
	if vec.length_squared()<.000001:return
	var y:=vec.normalized()
	var other:=Vector3.BACK if absf(y.dot(Vector3.BACK))<.94 else Vector3.RIGHT
	var x:=y.cross(other).normalized()
	var z:=x.cross(y).normalized()
	_put(_rods,mat,Transform3D(Basis(x,y,z).scaled_local(Vector3(r*2.0,vec.length(),r*2.0)),(a+b)*.5))

func _put(group: Dictionary, mat: String, xform: Transform3D) -> void:
	if not group.has(mat):
		group[mat]=[]
	group[mat].append(xform)

func _bake() -> void:
	var box:=BoxMesh.new()
	box.size=Vector3.ONE
	var cylinder:=CylinderMesh.new()
	cylinder.radial_segments=14
	cylinder.top_radius=.5
	cylinder.bottom_radius=.5
	cylinder.height=1.
	_batch(_boxes,box,"Cut")
	_batch(_rods,cylinder,"Rolled")

func _batch(data:Dictionary,mesh:Mesh,prefix:String)->void:
	for key in data:
		var pack:Array=data[key]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=pack.size()
		for i in pack.size():
			mm.set_instance_transform(i,pack[i])
		var node:=MultiMeshInstance3D.new()
		node.name=prefix+"_"+key
		node.multimesh=mm
		node.material_override=_material(key)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_kit.add_child(node)

func _material(key:String)->StandardMaterial3D:
	if not _materials.has(key):
		var m:=StandardMaterial3D.new()
		m.albedo_color=PALETTE.get(key,Color("#657276"))
		m.roughness=.66 if key in ["galv","pipe","return","copper"] else .82
		m.metallic=.43 if key in ["galv","pipe","return","copper"] else .06
		m.diffuse_mode=BaseMaterial3D.DIFFUSE_TOON
		if key=="water_led":
			m.emission_enabled=true
			m.emission=m.albedo_color
			m.emission_energy_multiplier=.29
		_materials[key]=m
	return _materials[key]
