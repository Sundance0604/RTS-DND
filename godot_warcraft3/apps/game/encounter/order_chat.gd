extends LineEdit
## Single-line chat. The HUD paints the fading, non-interactive messages.
const BUTTON := Rect2(22,681,116,106)
const VISIBLE_LINES := 3
const MAX_WIDTH := 855.0
var history:Array[String]=[]
var index:=0
var draft:=""
var lines:Array[Dictionary]=[]
var scroll:=0
var remaining:=0.0

func setup(face:Font) -> void:
	position=Vector2(108,628)
	size=Vector2(668,40)
	max_length=768
	placeholder_text="all | attack enemy.lowest_hp     ·     help 查看指令     ↑ 历史"
	add_theme_font_override("font",face)
	add_theme_font_size_override("font_size",17)
	add_theme_color_override("font_color",Color("f6efdb"))
	add_theme_color_override("font_placeholder_color",Color("a6bdc9"))
	add_theme_color_override("caret_color",Color("f2cb80"))
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("10222bea")
	style.set_border_width_all(1)
	style.border_color=Color("57899d")
	style.set_content_margin_all(9)
	style.set_corner_radius_all(4)
	add_theme_stylebox_override("normal",style)
	add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	hide()

func open() -> void:
	index=history.size()
	scroll=0
	draft=""
	show()
	grab_focus()

func close() -> void:
	release_focus()
	hide()
	clear()
	scroll=0

func remember(s:String) -> void:
	if s!="" and (history.is_empty() or history.back()!=s):
		history.append(s)
		if history.size()>40: history.pop_front()
	index=history.size()
	draft=""

func navigate(key:Key) -> bool:
	match key:
		KEY_ESCAPE: close()
		KEY_UP,KEY_DOWN:
			if index==history.size(): draft=text
			index=clampi(index+(-1 if key==KEY_UP else 1),0,history.size())
			text=history[index] if index<history.size() else draft
			caret_column=text.length()
		KEY_PAGEUP,KEY_PAGEDOWN:
			scroll=clampi(scroll+(VISIBLE_LINES if key==KEY_PAGEUP else -VISIBLE_LINES),0,maxi(0,lines.size()-VISIBLE_LINES))
		_: return false
	return true

func add_line(message:String,hue:Color) -> void:
	var face:=get_theme_font("font")
	while not message.is_empty():
		var end:=mini(160,message.length())
		while end>1 and face.get_string_size(message.left(end),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x>MAX_WIDTH:
			end=maxi(1,int(end*0.9))
		lines.append({"text":message.left(end),"color":hue})
		message=message.substr(end)
	while lines.size()>64: lines.pop_front()
	scroll=0
	remaining=7.0

func render(hud) -> void:
	hud.plate(BUTTON,hud.PANEL,hud.BLUE if visible or BUTTON.has_point(hud.pointer) else hud.OUTLINE)
	hud.txt("战术指令",80,708,16,hud.LIGHT,1,true)
	hud.plate(Rect2(46,718,68,27),Color("213947"),Color("557787"),4)
	hud.txt("Enter",80,737,15,hud.GOLD,1,true)
	var pending:=0
	for id in hud.selected: pending+=hud.game.units[id].pending.size()
	hud.txt("后续 +%d"%pending if pending else "输入 help",80,768,13,hud.BLUE if pending else hud.DIM,1)
	if visible:
		hud.plate(Rect2(22,position.y,81,40),hud.PANEL,hud.BLUE,5)
		hud.txt("战术",62,position.y+26,17,hud.BLUE,1,true)
		var p:Vector2=hud.arena.terrain(hud.pointer).limit_length(hud.B.RADIUS)
		hud.plate(Rect2(782,position.y,192,40),hud.PANEL,hud.OUTLINE,5)
		hud.txt("here   %d, %d"%[p.x,p.y],878,position.y+25,15,hud.GOLD,1,true)
	if remaining<=0 and not visible: return
	var alpha:=1.0 if visible else minf(1.0,remaining)
	var bottom:=position.y-9
	for row in mini(VISIBLE_LINES,lines.size()-scroll):
		var item:=lines[lines.size()-1-scroll-row]
		var w:float=hud.font.get_string_size(item.text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		var y:=bottom-row*28
		hud.draw_rect(Rect2(22,y-23,w+25,26),Color(0.04,0.10,0.14,0.81*alpha))
		hud.draw_rect(Rect2(22,y-23,3,26),Color(item.color,alpha))
		hud.txt(item.text,34,y-4,16,Color(item.color,alpha))
	if visible and lines.size()>VISIBLE_LINES:
		hud.txt("PgUp / PgDn",1038,position.y+15,13,hud.LIGHT,1,true,true)
		hud.txt("%d–%d / %d"%[maxi(1,lines.size()-scroll-VISIBLE_LINES+1),lines.size()-scroll,lines.size()],1038,position.y+33,13,hud.LIGHT,1,false,true)
