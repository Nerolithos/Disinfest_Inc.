extends Control
## No layout dependency on the HUD inventory. Hides on dry floors and modals.
const AIR:=Color("#9ecac6")
const PALE:=Color("#e2eee1")
const LOW:=Color("#e39779")
const INK:=Color("#10222a")
var oxygen:=20.0
var total:=20.0
var pressing:=false
var display_hud:=false
func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if OS.has_feature("web"):
		_typeface = preload("res://src/ui/ShiftTypography.gd").ui_font()
		return
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(["Avenir Next","PingFang SC","Noto Sans CJK SC"])
	_typeface=font
var _typeface:Font
func update_air(seconds:float, maximum:float, submerged:bool, in_water:bool) -> void:
	oxygen=seconds
	total=maximum
	pressing=submerged
	display_hud=in_water or seconds<maximum
	visible=display_hud
	queue_redraw()
func _draw() -> void:
	if not display_hud or _typeface==null:
		return
	var p:=Vector2(maxf(18.0,size.x-224.0),106.0)
	var tint:=LOW if oxygen<5 else AIR
	draw_rect(Rect2(p+Vector2(2,3),Vector2(200,49)),Color(0.02,.04,.06,.46))
	draw_rect(Rect2(p,Vector2(200,49)),Color(INK,.93))
	draw_arc(p+Vector2(15,14),4,0,TAU,14,tint,1.2,true)
	draw_arc(p+Vector2(21,9),2,0,TAU,12,tint,1.,true)
	draw_string(_typeface,p+Vector2(29,17),"氧气 / O₂",HORIZONTAL_ALIGNMENT_LEFT,-1,13,PALE)
	draw_string(_typeface,p+Vector2(142,17),"%04.1fs"%oxygen,HORIZONTAL_ALIGNMENT_LEFT,-1,13,tint)
	for i in 20:
		var remaining:=clampf((oxygen/total)*20.-i,0.0,1.0)
		var at:=p+Vector2(10+i*9.1,23)
		draw_rect(Rect2(at,Vector2(7,5)),Color("#344951"))
		if remaining>0.0:
			draw_rect(Rect2(at,Vector2(7.*remaining,5)),tint)
	var caption:="SPACE 上浮  ·  C / Ctrl 下潜" if pressing else "水面空气 · 正在恢复" if oxygen<total else "SPACE 上浮  ·  C / Ctrl 下潜"
	draw_string(_typeface,p+Vector2(10,42),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,12,tint)
