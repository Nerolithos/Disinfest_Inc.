extends RefCounted
## Reserve one public side room after generation. Never modifies grid, door,
## key, enemy, or stairs; the rack sits against a stretch with no passage.
const SPAN:=5.15
const SHELF_TOP:=1.04
const FACINGS:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const STOCK:=[
	["ammo_9mm","9mm 手枪弹药",18,"ammo","回收的手枪补给封袋。"],
	["ammo_rifle","狙击步枪弹药",9,"ammo","档案警备用的远程补给。"],
	["ammo_shotgun","霰弹补给",12,"ammo","封存的室内防线补给。"],
	["revolver","警备左轮",1,"tool","短款制式警备用品；可替换当前侧臂。"],
	["katana","武士刀",1,"tool","编号 K-04。左键轮换三式劈砍与投掷；靠近并对准落下或扎住的刀，再点左键取回。"],
	["shotgun","短身霰弹枪",1,"tool","后勤装备库的重型应急用品；可替换当前狙击步枪。"],
]
static func place(bp:FloorBlueprint)->void:
	if bp.theme_id!="ARCHIVE":return
	var chosen:=best_bay(bp)
	if chosen.is_empty():return
	var room:Dictionary=bp.rooms[int(chosen.room)]
	room["name"]="后勤装备室 / EQUIPMENT"
	room["room_type"]="armoury"
	room["armoury"]=chosen
	# Ordinary props in the display room are replaced. Preserve all interactable
	# devices/items and their already-validated positions and progression.
	for i in range(bp.furniture.size()-1,-1,-1):
		if int(bp.furniture[i].room_id)==int(chosen.room):bp.furniture.remove_at(i)
	for station in bp.interactables:
		if int(station.get("room_id",-1))==int(chosen.room) and station.kind=="office_terminal":
			station.data["room"]=room.name
	var orientation:=Basis(Vector3.UP,chosen.yaw)
	for i in STOCK.size():
		var def:Array=STOCK[i]
		var shift:=(float(i)-2.5)*.81
		var at:Vector3=chosen.at+orientation*Vector3(shift,SHELF_TOP,.074)
		bp.items.append({
			"item_id":def[0],"name":def[1],"count":def[2],"category":def[3],"desc":def[4],
			"pos":at,"room_id":chosen.room,"display_support":true,"display_yaw":chosen.yaw,
		})

static func best_bay(bp:FloorBlueprint)->Dictionary:
	var best:Dictionary={}
	var best_score:=-INF
	for room:Dictionary in bp.rooms:
		if room.is_exit or room.is_spawn:continue
		var id:=int(room.id)
		var rect:Rect2i=room.rect
		var center:=Vector2(rect.get_center())*bp.cell_size
		# Use actual geometric center instead of a rounded center tile.
		center=(Vector2(rect.position)+Vector2(rect.size)*.5)*bp.cell_size
		var apertures:=_room_apertures(bp,rect,id)
		if apertures.is_empty():continue
		for outer:Vector2i in FACINGS:
			var direction:=Vector2(outer)
			var front:=-direction
			var along:=Vector2(front.y,-front.x)
			var half:=(Vector2(rect.size)*.5)*bp.cell_size
			var width:=absf(along.dot(half))*2.0
			if width<SPAN+1.40:continue
			var wall_at:=center+direction*(absf(half.dot(direction))-.63)
			for shift:float in [0.0,-1.16,1.16,-2.1,2.1]:
				if absf(shift)+SPAN*.5>width*.5-.48:continue
				var at:=wall_at+along*shift
				var min_clear:=8.0
				for door:Vector2 in apertures:
					min_clear=minf(min_clear,_gap_along(at,along,door))
				if min_clear<1.20:continue
				var good:=true
				for entry:Dictionary in bp.items+bp.interactables+bp.enemies:
					if int(entry.get("room_id",-1))!=id:continue
					var pos:Vector3=entry.get("pos",Vector3.INF)
					if pos.is_finite() and _gap_along(at,along,Vector2(pos.x,pos.z))<1.12:good=false;break
				if not good:continue
				var type_bonus:=2.75 if str(room.room_type)=="storage_room" else 1.85 if str(room.room_type)=="archive_stacks" else 0.0
				var score:=min_clear*.22+type_bonus-absf(shift)*.09-float(room.depth)*.08
				if score>best_score:
					best_score=score
					var doorway:Vector2=apertures.front()
					for opening:Vector2 in apertures:
						if opening.distance_squared_to(at)<doorway.distance_squared_to(at):doorway=opening
					var wall_offset:=doorway-center
					var normal:=Vector2(signf(wall_offset.x),0.) if absf(absf(wall_offset.x)-half.x)<.02 else Vector2(0.,signf(wall_offset.y))
					best={"room":id,"at":Vector3(at.x,0,at.y),"yaw":atan2(front.x,front.y),
						"aisle":Vector3(at.x+front.x*1.82,0,at.y+front.y*1.82),
						"entry_at":Vector3(doorway.x,2.46,doorway.y), "entry_yaw":atan2(normal.x,normal.y)}
	return best

static func _gap_along(center:Vector2,tangent:Vector2,p:Vector2)->float:
	var nearest:=center+tangent*clampf((p-center).dot(tangent),-SPAN*.5,SPAN*.5)
	return p.distance_to(nearest)

static func _room_apertures(bp:FloorBlueprint,room:Rect2i,id:int)->Array[Vector2]:
	var found:Array[Vector2]=[]
	for y in range(room.position.y,room.end.y):
		for x in range(room.position.x,room.end.x):
			var cell:=Vector2i(x,y)
			if bp.get_room_at(x,y)!=id:continue
			for dir:Vector2i in FACINGS:
				var n:=cell+dir
				if room.has_point(n) or not bp.is_walkable(n.x,n.y):continue
				var p:=bp.cell_to_world(cell)
				found.append(Vector2(p.x,p.z)+Vector2(dir)*(bp.cell_size*.5))
	return found
