extends Control

const B = preload("res://battle.gd")
const BLUE = Color("69c9ff")
const RED = Color("ff8872")
const GOLD = Color("f2cb80")
const LIGHT = Color("f6efdb")
const DIM = Color("adc0c5")
const PANEL = Color("10222bef")
const OUTLINE = Color("75694f")
const INK = Color("0b1720")
const SKILL_HIT = [Rect2(534,693,172,79),Rect2(717,693,172,79)]
const PAUSE_BUTTON = Rect2(516,22,154,47)
const DESC = [
	"选择敌人  ·  射程 600  ·  命中 12 点并眩晕 1.5 秒",
	"周围 300  ·  命中 10 点，移速减半 2 秒",
	"射程 800  ·  半径 260  ·  命中 16 点，未中 8 点",
	"召唤水元素  ·  35 生命  ·  可操控 15 秒",
	"周围 350  ·  命中 13 点，未命中无伤害",
	"左键选择落点  ·  最远 600  ·  无需掷骰"
]
var arena
var game
var selected: Array[int] = [0]
var aiming := -1
var attack_mode := false
var dragging := false
var origin := Vector2.ZERO
var pointer := Vector2.ZERO
var chat := LineEdit.new()
var font := SystemFont.new()
var bold := SystemFont.new()
var note := ""
var note_time := 0.0
var effects: Array[Dictionary] = []
var panel_height := 0.0
var row_hits := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei","PingFang SC"])
	bold.font_names = font.font_names
	bold.font_weight = 700
	add_child(chat)
	chat.position = Vector2(28,604)
	chat.size = Vector2(323,40)
	chat.placeholder_text = "-p    -r    -cam    -auto"
	chat.add_theme_font_override("font",font)
	chat.hide()
	chat.text_submitted.connect(submit)

func reset() -> void:
	selected.assign([0])
	aiming = -1
	dragging = false
	attack_mode = false
	note_time = 0
	effects.clear()
	chat.hide()

func say(msg:String) -> void:
	note = msg
	note_time = 2.0

func submit(text:String) -> void:
	chat.hide()
	chat.clear()
	match text.strip_edges().to_lower():
		"-r":
			game.new_round()
			arena.sync(0.0)
		"-p": pause_or_cancel()
		"-cam": arena.center_camera()
		"-auto":
			game.auto_next = not game.auto_next
			say("已开启自动连战" if game.auto_next else "已关闭自动连战")
		_: say("-p 暂停    -r 重开    -cam 回中    -auto 连战")

func pause_or_cancel() -> void:
	if aiming != -1 or attack_mode or dragging:
		aiming = -1
		attack_mode = false
		dragging = false
		return
	game.paused = not game.paused

func pick(pos:Vector2,side:int) -> int:
	var best := 1.0
	var result := -1
	for f in game.units:
		if f.hp == 0 or f.side != side: continue
		var center:Vector2 = arena.screen(f.pos,0.81)
		var scale:float = 14.2/arena.view_size
		var d := ((pos-center)/Vector2(42,58)/scale).length_squared()
		if d <= best:
			best = d
			result = f.id
	return result

func select_one(i:int) -> void:
	if game.units[i].hp <= 0: return
	selected.assign([i])
	aiming = -1
	attack_mode = false

func select_box(pos:Vector2) -> void:
	var box := Rect2(origin,pos-origin).abs()
	if pos.distance_to(origin) < 9:
		var i := pick(pos,0)
		if i != -1: select_one(i)
		return
	var found: Array[int] = []
	for f in game.units:
		if f.side == 0 and f.hp > 0 and (box.has_point(arena.screen(f.pos,0.78)) or box.has_point(arena.screen(f.pos))):
			found.append(f.id)
	if not found.is_empty(): selected = found

func skill_button(slot:int) -> void:
	if selected.is_empty() or game.winner != -1: return
	var f = game.units[selected[0]]
	if f.role == B.WATER: return
	var k:int = f.role*2+slot
	if f.cd[slot] > 0:
		say("%s  ·  冷却还剩 %.1f 秒"%[B.SKILLS[k],f.cd[slot]])
		return
	attack_mode = false
	aiming = -1
	if k in [B.ICE,B.BLINK,B.HAMMER]:
		aiming = k
	elif game.command(f.id,"cast",f.pos,-1,k):
		effect("mark",f.pos,f.id,"")

func target_click(pos:Vector2) -> void:
	if selected.is_empty(): return
	var t := pick(pos,1)
	if aiming == B.HAMMER and t < 0:
		say("请选择红队目标")
		return
	var f = game.units[selected[0]]
	var point: Vector2 = arena.terrain(pos)
	if game.command(f.id,"cast",point,t if aiming == B.HAMMER else -1,aiming):
		effect("mark",game.units[t].pos if aiming == B.HAMMER else f.dest,f.id,"")
		aiming = -1

func direct(pos:Vector2,advance:bool) -> void:
	if game.winner != -1: return
	var t := pick(pos,1)
	var ally := pick(pos,0)
	var point:Vector2 = arena.terrain(pos).limit_length(B.RADIUS)
	var j := 0
	for i in selected:
		if t != -1: game.command(i,"attack",Vector2.ZERO,t)
		elif ally != -1 and not advance: game.command(i,"follow",Vector2.ZERO,ally)
		else:
			var p := point
			if selected.size() > 1: p += Vector2.from_angle(TAU*j/selected.size())*84
			game.command(i,"advance" if advance else "move",p)
		j += 1
	if not selected.is_empty():
		effect("mark",game.units[t].pos if t >= 0 else point,selected[0],"")

func _input(ev:InputEvent) -> void:
	if chat.visible:
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			chat.hide()
			chat.clear()
			get_viewport().set_input_as_handled()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_ESCAPE: pause_or_cancel()
			KEY_ENTER,KEY_KP_ENTER:
				chat.show()
				chat.grab_focus()
				get_viewport().set_input_as_handled()
			KEY_Q: skill_button(0)
			KEY_W: skill_button(1)
			KEY_F1,KEY_F2,KEY_F3: select_one(ev.keycode-KEY_F1)
			KEY_A:
				aiming = -1
				attack_mode = true
			KEY_S,KEY_H:
				aiming = -1
				attack_mode = false
				for i in selected: game.command(i,"stop" if ev.keycode == KEY_S else "hold")
			KEY_TAB:
				if selected.size() > 1:
					selected.append(selected.pop_front())
					aiming = -1
					get_viewport().set_input_as_handled()
	if ev is InputEventMouseMotion: pointer = ev.position
	if not (ev is InputEventMouseButton): return
	pointer = ev.position
	if not ev.pressed:
		if ev.button_index == MOUSE_BUTTON_LEFT and dragging:
			dragging = false
			select_box(pointer)
		return
	if ev.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		arena.view_size = clampf(arena.view_size+(-0.9 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 0.9),9.0,18.0)
		arena.set_view()
		return
	if ev.button_index == MOUSE_BUTTON_RIGHT:
		if aiming != -1 or attack_mode:
			aiming = -1
			attack_mode = false
		else: direct(pointer,false)
		return
	if ev.button_index != MOUSE_BUTTON_LEFT: return
	if PAUSE_BUTTON.has_point(pointer):
		pause_or_cancel()
		return
	for i in 2:
		if SKILL_HIT[i].has_point(pointer):
			skill_button(i)
			return
	for i in row_hits:
		if row_hits[i].has_point(pointer):
			if aiming == B.HAMMER and game.units[i].side == 1: target_click(arena.screen(game.units[i].pos,0.75))
			elif game.units[i].side == 0: select_one(i)
			return
	if aiming >= 0: target_click(pointer)
	elif attack_mode:
		direct(pointer,true)
		attack_mode = false
	else:
		origin = pointer
		dragging = true

func effect(kind:String,at:Vector2,actor:int,detail:String) -> void:
	var life := 0.58
	if kind in ["hit","miss"]: life = 1.12
	elif kind == "ice": life = 0.84
	effects.append({"kind":kind,"at":at,"actor":actor,"msg":detail,"age":0.0,"life":life})

func _process(dt:float) -> void:
	note_time -= dt
	for i in range(effects.size()-1,-1,-1):
		var e := effects[i]
		if not game.paused or e.kind == "mark": e.age += dt
		if e.age >= e.life: effects.remove_at(i)
	if not selected.is_empty() and game.units[selected[0]].hp <= 0: aiming = -1
	for i in range(selected.size()-1,-1,-1):
		if game.units[selected[i]].hp == 0: selected.remove_at(i)
	if selected.is_empty():
		for f in game.units:
			if f.side == 0 and f.hp > 0:
				selected.append(f.id)
				break
	if game.winner != -1:
		aiming = -1
		attack_mode = false
	queue_redraw()

func txt(s:String,x:float,y:float,sz:int,c:Color=LIGHT,align:=0,strong:=false,outline:=false) -> void:
	var face := bold if strong else font
	var width := face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	var pos := Vector2(roundf(x-width*align*0.5),roundf(y))
	if outline: draw_string_outline(face,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,4,INK)
	draw_string(face,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,c)

func line(a:Vector2,b:Vector2,c:Color,width:=1.0) -> void:
	draw_line(a,b,c,width,true)

func plate(r:Rect2,color:Color=PANEL,border:Color=OUTLINE,cut:=8.0) -> void:
	var a := r.position
	var b := r.end
	var corners := PackedVector2Array([a+Vector2(cut,0),Vector2(b.x-cut,a.y),Vector2(b.x,a.y+cut),b-Vector2(0,cut),b-Vector2(cut,0),Vector2(a.x+cut,b.y),Vector2(a.x,b.y-cut),a+Vector2(0,cut)])
	draw_colored_polygon(corners,color)
	corners.append(corners[0])
	draw_polyline(corners,border,1.25,true)

func diamond(p:Vector2,r:float,c:Color) -> void:
	draw_colored_polygon(PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r]),c)

func circle(at:Vector2,r:float,c:Color,fill:=0.0,stroke:=2.1) -> void:
	var arc := PackedVector2Array()
	for j in 65: arc.append(arena.screen(at+Vector2.from_angle(TAU*j/64)*r))
	if fill > 0:
		arc.resize(64)
		draw_colored_polygon(arc,Color(c,fill))
		arc.append(arc[0])
	draw_polyline(arc,c,stroke,true)

func aiming_overlay() -> void:
	if selected.is_empty(): return
	var f = game.units[selected[0]]
	var pos: Vector2 = arena.terrain(pointer).limit_length(B.RADIUS)
	if aiming != -1:
		var hue := GOLD if aiming == B.BLINK else BLUE
		circle(f.pos,B.RANGE[aiming],Color(hue,0.78),0.055,1.8)
		if aiming == B.BLINK: pos = game.blink_point(f,pos)
		if aiming == B.HAMMER:
			var t := pick(pointer,1)
			if t != -1: pos = game.units[t].pos
			hue = RED
		var screen: Vector2 = arena.screen(pos)
		draw_dashed_line(arena.screen(f.pos),screen,hue,2.0,7.0,true)
		circle(pos,260 if aiming == B.ICE else 58,hue,0.20,3.0)
		line(screen-Vector2(8,0),screen+Vector2(8,0),LIGHT,2.0)
		line(screen-Vector2(0,8),screen+Vector2(0,8),LIGHT,2.0)
		if aiming == B.ICE:
			for other in game.units:
				if other.side == 1 and other.hp > 0 and other.pos.distance_to(pos) <= 260:
					circle(other.pos,62,RED)
	elif attack_mode: circle(pos,48,RED,0.13)
	if dragging:
		var r := Rect2(origin,pointer-origin).abs()
		draw_rect(r,Color(BLUE,0.12))
		draw_rect(r,BLUE,false,1.5)

func fx(e:Dictionary) -> void:
	var t:float = e.age/e.life
	var fade := 1.0-t
	var c:Vector2 = arena.screen(e.at)
	match e.kind:
		"mark": circle(e.at,18+46*t,Color(GOLD,fade),0.06*fade)
		"hit","miss":
			var at:Vector2 = arena.screen(e.at,2.5)
			var ink := LIGHT if e.kind == "miss" else GOLD
			if e.actor%2: at.x += 22
			else: at.x -= 22
			txt(e.msg,at.x,at.y-15-49*t,18,Color(ink,minf(1,fade*2)),1,true,true)
			if e.kind == "hit" and t < 0.18:
				for i in 7:
					var v := Vector2.from_angle(i*TAU/7.0)
					var p := c-Vector2(0,29)+v*121*t
					line(p,p+v*12,Color(GOLD,1-t*5),2.5)
		"ice":
			circle(e.at,260,Color(BLUE,fade),0.22*fade)
			for j in 19:
				var q:Vector2 = e.at+Vector2.from_angle(j*2.39996)*sqrt(float(j)/19)*246
				var p: Vector2 = arena.screen(q)
				var drop := clampf(1.0-t*2.4+(j%5)*0.17,0,1.7)
				p += Vector2(31,-115)*drop
				line(p,p+Vector2(6,-22*fade),Color(BLUE,fade),5)
				diamond(p,6*fade,Color(LIGHT,fade))
		"fan":
			for j in 18:
				var dir := Vector2.from_angle(TAU*j/18)
				var p:Vector2 = arena.screen(e.at+dir*(55+295*t))
				line(p,arena.screen(e.at+dir*(12+280*t)),Color(LIGHT,fade),3.5)
				diamond(p,5,Color(GOLD,fade))
		"clap","water","blink","down":
			var hue := Color(GOLD if e.kind in ["clap","blink"] else BLUE,fade)
			var r := 300.0 if e.kind == "clap" else 92.0
			circle(e.at,12+r*t,hue,0.18*fade,4.0)
			for j in 9:
				var p:Vector2 = arena.screen(e.at+Vector2.from_angle(j*TAU/9)*r*t)
				diamond(p-Vector2(0,60*t*fade),6*fade,hue)

func bars() -> void:
	for f in game.units:
		if f.hp <= 0: continue
		var p: Vector2 = arena.screen(f.pos,2.33 if f.role == B.MAGE else 2.09)
		var hue := BLUE if f.side == 0 else RED
		var title: String = B.ROLES[f.role]
		if f.stun > 0: title = "眩晕"
		elif f.slow > 0: title = "减速"
		if f.flash > 0: hue = LIGHT
		if f.id in selected: circle(f.pos,69,Color("fff3b4"),0.08,2.6)
		if f.stun > 0:
			for i in 3:
				var a:float = game.elapsed*5.0+i*TAU/3
				diamond(p+Vector2(cos(a)*24,sin(a)*6+14),4,GOLD)
		txt(title,p.x,p.y-11,15,GOLD if f.stun>0 or f.slow>0 else LIGHT,1,true,true)
		draw_rect(Rect2(p.x-33,p.y-5,66,9),INK)
		draw_rect(Rect2(p.x-31,p.y-3,62.0*f.hp/B.HP[f.role],5),hue)
		if f.queued:
			txt(f.describe(),p.x,p.y+81,14,GOLD,1,true,true)
	for m in game.shots:
		var p:Vector2 = arena.screen(m.pos,1.0)
		var v:Vector2 = (arena.screen(game.units[m.b].pos,1)-p).normalized()
		if m.skill == B.HAMMER:
			line(p-16*v,p+7*v,GOLD,5)
			line(p-v.orthogonal()*9,p+v.orthogonal()*9,LIGHT,9)
		else:
			var c := BLUE if game.units[m.a].side == 0 else RED
			line(p-18*v,p,c,5)
			draw_circle(p,9,Color(c,0.47))
			draw_circle(p,4,LIGHT)

# Compact glyphs shared by the roster, bottom panel and the skill buttons.
func emblem(p:Vector2,id:int,c:Color,scale_factor:=1.0) -> void:
	draw_set_transform(p,0,Vector2.ONE*scale_factor)
	draw_circle(Vector2.ZERO,19,Color(c,0.09))
	draw_arc(Vector2.ZERO,19,0,TAU,36,Color(c,0.58),1.25,true)
	match id:
		0,5:
			var a := PackedVector2Array([Vector2(0,-12),Vector2(11,-8),Vector2(9,5),Vector2(0,13),Vector2(-9,5),Vector2(-11,-8),Vector2(0,-12)])
			draw_polyline(a,c,2.3,true)
			diamond(Vector2.ZERO,6,c)
			if id == 5:
				line(Vector2(-16,8),Vector2(-13,12),c,2)
				line(Vector2(16,8),Vector2(13,12),c,2)
		1,6:
			for i in 6:
				var v := Vector2.from_angle(i*TAU/6-PI/2)
				line(v*2,v*14,c,2)
				for s in [-1,1]: line(v*8,v*11+v.orthogonal()*4*s,c,1.6)
			diamond(Vector2.ZERO,4,LIGHT)
		2,8:
			for s in [-1,1]:
				var v := Vector2(s,-1)
				line(-v*9,v*10,c,2.5)
				line(-v*5-v.orthogonal()*3,-v*5+v.orthogonal()*3,c,2)
				diamond(v*9,3,c)
			if id == 8: line(Vector2(0,4),Vector2(0,-14),c,2)
		3,7:
			draw_circle(Vector2(0,4),8,c)
			draw_colored_polygon(PackedVector2Array([Vector2(-8,3),Vector2(8,3),Vector2(0,-14)]),c)
			draw_circle(Vector2(2,4),4,INK)
		4:
			line(Vector2(-9,10),Vector2(5,-4),c,4)
			line(Vector2(-4,-12),Vector2(12,4),c,10)
			line(Vector2(-7,-9),Vector2(9,7),LIGHT,1)
		9:
			for i in [-1,1]:
				var x:float = i*5
				draw_polyline(PackedVector2Array([Vector2(x-6,-10),Vector2(x+4,0),Vector2(x-6,10)]),c,3,true)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)

func roster() -> void:
	row_hits.clear()
	var x := 1120
	var y := 25
	for side in 2:
		var hue := BLUE if side == 0 else RED
		var ids := [0,1,2] if side == 0 else [3,4,5]
		if game.units[6+side].hp > 0: ids.append(6+side)
		var height := 58+ids.size()*54
		plate(Rect2(x,y,295,height),PANEL,Color(hue,0.52))
		diamond(Vector2(x+18,y+23),5,hue)
		txt("蓝队" if side == 0 else "红队",x+31,y+30,19,hue,0,true)
		txt("生命",x+108,y+29,13,DIM,1)
		txt("AC",x+151,y+29,13,DIM,1)
		txt("Q / W",x+191,y+29,13,DIM,1)
		txt("行动",x+254,y+29,13,DIM,1)
		y += 44
		for i in ids:
			var f = game.units[i]
			var row := Rect2(x+6,y,283,52)
			row_hits[i] = row
			var ink := LIGHT if f.hp>0 else DIM
			if i in selected or row.has_point(pointer):
				draw_rect(row,Color(hue,0.14))
				draw_rect(Rect2(x+6,y,3,52),hue)
			line(Vector2(x+14,y),Vector2(x+281,y),Color("36464a"))
			emblem(Vector2(x+26,y+21),f.role,hue if f.hp>0 else DIM,0.65)
			txt(B.ROLES[f.role],x+43,y+27,15 if i < 6 else 12,ink)
			txt("%d"%f.hp,x+108,y+27,16,ink,1,true)
			txt("%d"%B.AC[f.role],x+151,y+27,14,DIM,1)
			var cd := ""
			if i < 6:
				for j in 2:
					if j: cd += " / "
					cd += str(ceili(f.cd[j])) if f.cd[j]>0 else "好"
			else: cd = "%ds"%ceili(f.life)
			txt(cd if f.hp>0 else "—",x+191,y+27,13,DIM,1)
			txt(f.describe(),x+256,y+27,13,GOLD if f.queued else ink,1)
			draw_rect(Rect2(x+17,y+39,261,4),INK)
			draw_rect(Rect2(x+17,y+39,261.0*f.hp/B.HP[f.role],4),hue)
			y += 54
		y += 28
	panel_height = y

func footer() -> void:
	if selected.is_empty(): return
	var f = game.units[selected[0]]
	plate(Rect2(296,681,606,106))
	emblem(Vector2(345,734),f.role,BLUE,1.35)
	txt(B.ROLES[f.role],389,720,22,LIGHT,0,true)
	txt("%d / %d  ·  AC %d"%[f.hp,B.HP[f.role],B.AC[f.role]],389,749,16,DIM)
	if selected.size()>1: txt("已选 %d 人    Tab 切换"%selected.size(),389,773,13,BLUE)
	if f.role == B.WATER:
		txt("水元素    剩余 %d 秒"%ceili(f.life),713,742,19,BLUE,1,true)
		return
	var hint := ""
	for i in 2:
		var k:int = 2*f.role+i
		var rect:Rect2 = SKILL_HIT[i]
		var x := rect.position.x
		var hover := rect.has_point(pointer)
		var hue := GOLD if aiming == k or hover else (BLUE if f.cd[i]<=0 else DIM)
		plate(rect,Color("28404e") if hover or aiming == k else Color("1a303b"),hue,5)
		emblem(Vector2(x+31,733),4+k,hue,1.16)
		txt("Q" if i==0 else "W",x+60,722,17,GOLD,0,true)
		txt("就绪" if f.cd[i] <= 0 else "%.1f 秒"%f.cd[i],x+87,721,14,hue)
		txt(B.SKILLS[k],x+60,752,18,LIGHT,0,true)
		if f.cd[i]>0: draw_rect(Rect2(x+5,765,(rect.size.x-10)*f.cd[i]/B.CD[k],3),GOLD)
		if hover: hint = DESC[k]
	if aiming>=0: hint = DESC[aiming]+"    Esc 取消"
	if attack_mode: hint = "选择攻击目标或地点    Esc 取消"
	if note_time > 0: hint = note
	if hint != "":
		plate(Rect2(330,630,538,39),PANEL,GOLD)
		txt(hint,599,656,16,LIGHT,1)

func _draw() -> void:
	if game == null: return
	aiming_overlay()
	bars()
	for e in effects: fx(e)
	# Score and the existing Esc action.
	plate(Rect2(372,15,442,63))
	txt("蓝队",396,54,17,BLUE,0,true)
	txt(str(game.scores[0]),476,56,24,LIGHT,1,true)
	txt("红队",790,54,17,RED,2,true)
	txt(str(game.scores[1]),710,56,24,LIGHT,1,true)
	var on:bool = game.paused
	plate(PAUSE_BUTTON,Color("524329") if on else Color("253845"),GOLD)
	var status := "继续" if on else "暂停"
	if on and game.elapsed==0: status = "开战"
	if game.winner != -1: status = "继续" if on else "暂停"
	txt("Esc   "+status,593,53,19,GOLD,1,true)
	var phase := "已暂停" if on else "交战中"
	if game.winner >= 0: phase = "已结束"
	elif game.elapsed == 0.0 and on: phase = "部署中"
	txt("第 %d 局  ·  "%game.bout+phase,593,104,17,LIGHT,1,true,true)
	plate(Rect2(23,22,193,46),PANEL,OUTLINE)
	diamond(Vector2(49,45),13,GOLD)
	diamond(Vector2(49,45),9,PANEL)
	txt("D20",70,52,20,GOLD,0,true)
	txt("战术暂停",124,51,17,LIGHT,0,true)
	roster()
	footer()
	plate(Rect2(1120,664,295,123))
	txt("左键选人 / 框选    右键移动 / 攻击",1137,694,15,LIGHT)
	txt("Q / W   技能           Esc   暂停 / 继续",1137,720,15,LIGHT)
	txt("Enter   -r 重开    -cam 回中    -p 暂停",1137,747,14,DIM)
	txt("-auto   自动连战  ·  "+("开" if game.auto_next else "关"),1137,772,14,GOLD)
	if game.winner != -1:
		plate(Rect2(392,321,402,141),Color("101e28f7"),GOLD,14)
		txt("蓝队胜利" if game.winner==0 else "红队胜利",593,380,34,BLUE if game.winner==0 else RED,1,true)
		var summary := "输入 -r 重开"
		if game.auto_next: summary = ("已暂停  ·  " if on else "")+"%d 秒后下一局"%ceili(game.restart)
		txt(summary,593,425,19,LIGHT,1)
