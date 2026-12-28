extends Control

const B = preload("res://encounter/battle.gd")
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
const BACK := Rect2(23,77,193,40)
const LOG_BUTTON := Rect2(23,124,193,33)
const LOG_AREA := Rect2(20,160,515,243)
var show_log := false
const CameraInput = preload("camera_input.gd")
var arena
var game
var selected: Array[int] = [0]
var aiming := -1
var book_row:=B.NONE
var book_owner:=B.NONE
var attack_mode := false
var dragging := false
var origin := Vector2.ZERO
var pointer := Vector2.ZERO
const Tactics = preload("tactics.gd")
const OrderChat = preload("order_chat.gd")
var chat := OrderChat.new()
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
	chat.setup(font)
	if not game.custom: chat.placeholder_text="-p    -r    -cam    -auto"
	chat.text_submitted.connect(submit)
	game.skipped.connect(func(id,reason): chat.add_line("已跳过  蓝%d  %s"%[id+1,reason],GOLD))

func reset() -> void:
	book_owner=B.NONE
	selected.assign([0])
	aiming = -1
	dragging = false
	attack_mode = false
	note_time = 0
	effects.clear()
	chat.close()
	chat.lines.clear()

func say(msg:String) -> void:
	note = msg
	note_time = 2.0

func start_chat() -> void:
	cancel_input()
	chat.open()

func submit(text:String) -> void:
	var line:=text.strip_edges()
	chat.remember(line)
	match line.to_lower():
		"": pass
		"-r":
			game.new_round()
			arena.sync(0.0)
		"-p": toggle_pause()
		"-cam": arena.center_camera()
		"-auto":
			game.auto_next = not game.auto_next
			say("已开启自动连战" if game.auto_next else "已关闭自动连战")
		_:
			if game.custom:
				var result:=Tactics.new().run(game,selected,line,arena.terrain(pointer))
				chat.add_line("我   "+line,BLUE)
				for msg in result.lines: chat.add_line(msg,LIGHT if result.ok else RED)
				if not result.ok and chat.visible:
					chat.grab_focus()
					return
				if not result.ids.is_empty(): selected.assign(result.ids)
			else: say("-p 暂停    -r 重开    -cam 回中    -auto 连战")
	chat.close()

func cancel_input() -> void:
	book_owner=B.NONE
	aiming = -1
	attack_mode = false
	dragging = false

func toggle_pause() -> void:
	game.paused = not game.paused

func pick(pos:Vector2,side:int) -> int:
	var best := 1.0
	var result := -1
	for f in game.units:
		if f.hp == 0 or f.side != side or (f.side==1 and f.hidden()): continue
		var center:Vector2 = arena.screen(f.pos,0.81)
		var scale:float = 14.2/arena.view_size
		var d := ((pos-center)/Vector2(42,58)/scale).length_squared()
		if d <= best:
			best = d
			result = f.id
	return result

func select_one(i:int) -> void:
	if i<0 or i>=game.units.size() or game.units[i].side!=0 or game.units[i].hp <= 0: return
	book_owner=B.NONE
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
	book_owner=B.NONE
	if slot<0 or slot>=f.skills.size(): return
	var k:int = f.skills[slot]
	if f.uses.get(k,1)<=0:
		say(B.SKILLS[k]+"  ·  本战用尽")
		return
	if f.cd[slot] > 0 and not (k==B.HOOK and f.has(k)):
		say("%s  ·  冷却还剩 %.1f 秒"%[B.SKILLS[k],f.cd[slot]])
		return
	attack_mode = false
	aiming = -1
	if k in B.ENEMY or k in B.FRIEND or k in B.GROUND:
		aiming = k
	elif k==B.WIND and f.hp==f.max_hp: say("已满血")
	elif game.command(f.id,"cast",f.pos,-1,k):
		effect("mark",f.pos,f.id,"")
	else: say(game.order_error(f,"cast",-1,k))

func target_click(pos:Vector2,explicit_id:=-1) -> void:
	if selected.is_empty(): return
	var t := -1
	if aiming in B.FRIEND or aiming in B.ENEMY:
		var side := 0 if aiming in B.FRIEND else 1
		t = explicit_id if explicit_id>=0 else pick(pos,side)
		if t<0 or game.units[t].side!=side or game.units[t].hp<=0:
			say("请选择存活的友方" if side==0 else "请选择红队目标")
			return
		if aiming in [B.HEAL,B.LAY_HANDS] and game.units[t].hp==game.units[t].max_hp:
			say("目标已满血")
			return
	var f = game.units[selected[0]]
	var point:Vector2 = arena.terrain(pos) if t<0 else game.units[t].pos
	if aiming==B.SMITE_EVIL and f.marked==t:
		say("已标记该敌人")
		return
	if game.command(f.id,"cast",point,t,aiming):
		effect("mark",f.dest,f.id,"")
		aiming = -1
	else: say(game.order_error(f,"cast",t,aiming))

func direct(pos:Vector2,advance:bool,explicit_id:=-1) -> void:
	if game.winner != -1: return
	var t := pick(pos,1)
	var ally := pick(pos,0)
	if explicit_id>=0:
		var target=game.units[explicit_id]
		if target.hp<=0: return
		t=explicit_id if target.side==1 else -1
		ally=explicit_id if target.side==0 else -1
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
	if ev is InputEventMouseMotion:
		pointer=ev.position
		arena.pointer_inside=true
	if chat.visible:
		if ev is InputEventKey:
			if ev.pressed and chat.navigate(ev.keycode): get_viewport().set_input_as_handled()
			return
		if not (ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]): return
		if chat.get_rect().has_point(ev.position): return
		chat.close()
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if CameraInput.is_camera_key(ev):
			get_viewport().set_input_as_handled()
			return
		if not selected.is_empty():
			var unit=game.units[selected[0]]
			if unit.tree and unit.role==B.MAGE and ev.keycode==KEY_F:
				cancel_input()
				book_owner=unit.id
				book_row=B.NONE
				note_time=0
				return
			if book_owner!=B.NONE and book_owner==unit.id:
				var idx:=B.HOTKEYS.find(OS.get_keycode_string(ev.keycode))
				if idx>=0:
					if book_row==B.NONE:
						if unit.level<B.BOOK_LEVEL[idx]:
							say("%d 级开放该行"%B.BOOK_LEVEL[idx])
							cancel_input()
						else: book_row=idx
					else:
						var slot:int=unit.skills.find(B.BOOK[book_row][idx])
						if slot<0: say("未准备这一列的法术")
						skill_button(slot)
					return
				book_owner=B.NONE
		match ev.keycode:
			KEY_ESCAPE: cancel_input()
			KEY_SPACE: toggle_pause()
			KEY_HOME: arena.center_camera()
			KEY_ENTER,KEY_KP_ENTER:
				start_chat()
				get_viewport().set_input_as_handled()
			KEY_Q,KEY_W,KEY_E,KEY_R:
				if not selected.is_empty():
					var caster=game.units[selected[0]]
					var slot:int=caster.keys().find(OS.get_keycode_string(ev.keycode))
					if slot>=0 and slot<caster.direct_size(): skill_button(slot)
			KEY_L: show_log = not show_log
			KEY_B: arena.back_to_draft.emit()
			KEY_F1,KEY_F2,KEY_F3,KEY_F4,KEY_F5,KEY_F6,KEY_F7,KEY_F8: select_one(ev.keycode-KEY_F1)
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
	if book_owner>=0 and ev.button_index==MOUSE_BUTTON_LEFT and not selected.is_empty() and selected[0]==book_owner:
		var caster=game.units[book_owner]
		for i in 4:
			for j in 4:
				if matrix_cell(i,j).has_point(pointer):
					var slot:int=caster.skills.find(B.BOOK[i][j])
					if slot>=0: skill_button(slot)
					else: say("只能使用已准备且已解锁的法术")
					book_owner=B.NONE
					return
	book_owner=B.NONE
	if ev.button_index == MOUSE_BUTTON_RIGHT:
		if aiming != -1 or attack_mode:
			aiming = -1
			attack_mode = false
			return
		if game.custom and (LOG_BUTTON.has_point(pointer) or (show_log and LOG_AREA.has_point(pointer))): return
		for i in row_hits:
			if row_hits[i].has_point(pointer):
				direct(pointer,false,i)
				return
		direct(pointer,false)
		return
	if ev.button_index != MOUSE_BUTTON_LEFT: return
	if game.custom and OrderChat.BUTTON.has_point(pointer):
		start_chat()
		get_viewport().set_input_as_handled()
		return
	if PAUSE_BUTTON.has_point(pointer):
		toggle_pause()
		return
	if BACK.has_point(pointer):
		arena.back_to_draft.emit()
		return
	if game.custom and LOG_BUTTON.has_point(pointer):
		show_log=not show_log
		return
	if game.custom and show_log and LOG_AREA.has_point(pointer): return
	if selected.is_empty(): return
	for i in game.units[selected[0]].skills.size():
		if slot_rect(i).has_point(pointer):
			skill_button(i)
			return
	for i in row_hits:
		if row_hits[i].has_point(pointer):
			if aiming in B.FRIEND or aiming in B.ENEMY: target_click(pointer,i)
			elif attack_mode and game.units[i].side==1:
				direct(pointer,true,i)
				attack_mode=false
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
	if game.custom and kind in ["buff","control","hit","miss","heal"]:
		# Keep one flash per target and show the full sequence in the combat log.
		for i in range(effects.size()-1,-1,-1):
			var old:=effects[i]
			if old.actor!=actor: continue
			if old.kind==kind or (kind in ["hit","miss","heal"] and old.kind in ["hit","miss","heal"]):
				effects.remove_at(i)
	effects.append({"kind":kind,"at":at,"actor":actor,"msg":detail,"age":0.0,"life":life})

func _process(dt:float) -> void:
	note_time -= dt
	chat.remaining=maxf(0,chat.remaining-dt)
	for i in range(effects.size()-1,-1,-1):
		var e := effects[i]
		if not game.paused or e.kind == "mark": e.age += dt
		if e.age >= e.life: effects.remove_at(i)
	if not selected.is_empty() and game.units[selected[0]].hp <= 0: cancel_input()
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
	if r < 0.75: return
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
		var hue := GOLD if aiming in [B.BLINK,B.DANCE,B.MIST] else BLUE
		circle(f.pos,B.RANGE[aiming],Color(hue,0.78),0.055,1.8)
		if aiming in [B.BLINK,B.DANCE,B.MIST]: pos = game.blink_point(f,pos,B.RANGE[aiming])
		if aiming in B.ENEMY or aiming in B.FRIEND:
			var t := pick(pointer,0 if aiming in B.FRIEND else 1)
			if t != -1: pos = game.units[t].pos
			hue = Color("79f1a6") if aiming in B.FRIEND else RED
		var screen: Vector2 = arena.screen(pos)
		draw_dashed_line(arena.screen(f.pos),screen,hue,2.0,7.0,true)
		circle(pos,B.AREA.get(aiming,58),hue,0.20,3.0)
		line(screen-Vector2(8,0),screen+Vector2(8,0),LIGHT,2.0)
		line(screen-Vector2(0,8),screen+Vector2(0,8),LIGHT,2.0)
		if B.AREA.has(aiming):
			for other in game.units:
				if other.side == (0 if aiming in B.FRIEND else 1) and other.hp > 0 and other.pos.distance_to(pos) <= B.AREA[aiming]:
					circle(other.pos,62,hue)
	elif attack_mode: circle(pos,48,RED,0.13)
	if dragging:
		var r := Rect2(origin,pointer-origin).abs()
		draw_rect(r,Color(BLUE,0.12))
		draw_rect(r,BLUE,false,1.5)

func fx(e:Dictionary) -> void:
	if arena.stage and e.kind not in ["mark","hit","miss","heal"]: return
	var t:float = e.age/e.life
	var fade := 1.0-t
	var c:Vector2 = arena.screen(e.at)
	match e.kind:
		"oath","divine":
			var glow:=Color(GOLD,fade)
			circle(e.at,48+32*t,glow,0.13*fade,2)
			line(c-Vector2(0,140),c,glow,4 if e.kind=="divine" else 2)
			diamond(c-Vector2(0,60),11*fade,glow)
		"cleave": circle(e.at,B.AREA[B.CLEAVE],Color(GOLD,fade),0.12*fade,4)
		"heal","control","buff":
			var hue:= Color("74f6a3") if e.kind=="heal" else GOLD
			if e.kind=="heal" and game.team_size<5:
				txt(e.msg,c.x,c.y-92-48*t,18,Color(hue,fade),1,true,true)
			if not arena.stage: circle(e.at,55+26*t,Color(hue,fade*0.75),0.05*fade)
		"mark": circle(e.at,18+46*t,Color(GOLD,fade),0.06*fade)
		"hit","miss":
			var at:Vector2 = arena.screen(e.at,2.5)
			var ink := LIGHT if e.kind == "miss" else GOLD
			if e.actor%2: at.x += 22
			else: at.x -= 22
			if game.team_size<5:
				txt(e.msg,at.x,at.y-15-49*t,18,Color(ink,minf(1,fade*2)),1,true,true)
			if not arena.stage and e.kind == "hit" and t < 0.18:
				for i in 7:
					var v := Vector2.from_angle(i*TAU/7.0)
					var p := c-Vector2(0,29)+v*121*t
					line(p,p+v*12,Color(GOLD,1-t*5),2.5)
		"blast","wave","illusion","flame":
			var fire:bool=e.kind in ["blast","flame"]
			var radius:float=B.RANGE[B.BURN] if e.kind=="flame" else float(e.msg)
			var hue:=Color("ff712f") if fire else (Color("b990fe") if e.kind=="illusion" else BLUE)
			var spread:=1.0-fade*fade
			if e.kind!="flame":
				circle(e.at,radius*spread,Color(hue,fade),0.26*fade,5)
				circle(e.at,radius*spread*0.72,Color(GOLD if fire else LIGHT,fade),0.18*fade,2)
			for j in 30:
				var angle:=float(e.msg)+(j/29.0-0.5)*1.55 if e.kind=="flame" else TAU*j/30.0
				var dir:=Vector2.from_angle(angle)
				var at:Vector2=e.at+dir*radius*spread*(0.58+0.06*(j%8))
				var top:Vector2=arena.screen(at)-Vector2(0,65*t*fade*(j%4) if fire else 0)
				line(arena.screen(at-dir*radius*0.18),top,Color(hue,fade),3.5)
				diamond(top,5*fade,Color(GOLD if fire else LIGHT,fade))
		"ice":
			circle(e.at,B.ICE_RADIUS,Color(BLUE,fade),0.22*fade)
			for j in 19:
				var q:Vector2 = e.at+Vector2.from_angle(j*2.39996)*sqrt(float(j)/19)*B.ICE_RADIUS*0.95
				var p: Vector2 = arena.screen(q)
				var drop := clampf(1.0-t*2.4+(j%5)*0.17,0,1.7)
				p += Vector2(31,-115)*drop
				line(p,p+Vector2(6,-22*fade),Color(BLUE,fade),5)
				diamond(p,6*fade,Color(LIGHT,fade))
		"fan":
			var radius:float=B.AREA[B.DANCE] if e.msg==B.SKILLS[B.DANCE] else B.RANGE[B.FAN]
			for j in 18:
				var dir := Vector2.from_angle(TAU*j/18)
				var p:Vector2 = arena.screen(e.at+dir*(55+(radius-55)*t))
				line(p,arena.screen(e.at+dir*(12+radius*0.8*t)),Color(LIGHT,fade),3.5)
				diamond(p,5,Color(GOLD,fade))
		"clap","water","blink","down":
			var hue := Color(GOLD if e.kind in ["clap","blink"] else BLUE,fade)
			var r := float(B.RANGE[B.CLAP]) if e.kind == "clap" else 92.0
			circle(e.at,12+r*t,hue,0.18*fade,4.0)
			for j in 9:
				var p:Vector2 = arena.screen(e.at+Vector2.from_angle(j*TAU/9)*r*t)
				diamond(p-Vector2(0,60*t*fade),6*fade,hue)

func bars() -> void:
	var labels: Array[Rect2] = []
	var compact:bool=game.team_size>=5 and game.elapsed>0
	var latest:={}
	if compact:
		for e in effects:
			if e.kind in ["hit","miss","heal"]: latest[e.actor]=e
	for f in game.units:
		if f.hp <= 0 or (f.side==1 and f.hidden()): continue
		var p: Vector2 = arena.screen(f.pos,2.18 if f.role == B.MAGE else 1.94)
		# Keep bars readable in close combat without changing the pick target.
		var label := Rect2(p-Vector2(35,29),Vector2(70,37))
		for j in labels.size():
			if not labels.any(func(other): return other.intersects(label)): break
			label.position.y -= 38
			p.y -= 38
		labels.append(label)
		var hue := BLUE if f.side == 0 else RED
		var title: String = B.ROLES[f.role]
		if game.custom: title = str(f.id%game.team_size+1)+" "+title
		if f.status()!="": title=f.status()
		elif f.stun > 0: title = "眩晕"
		elif f.slow > 0: title = "减速"
		if f.flash > 0: hue = LIGHT
		if not selected.is_empty() and game.units[selected[0]].marked==f.id:
			circle(f.pos,64,GOLD,0.07,2)
			diamond(p+Vector2(41,0),7,GOLD)
		if f.id in selected: circle(f.pos,69,Color("fff3b4"),0.08,2.6)
		if f.stun > 0:
			for i in 3:
				var a:float = game.elapsed*5.0+i*TAU/3
				diamond(p+Vector2(cos(a)*24,sin(a)*6+14),4,GOLD)
		if compact:
			var num:=str(f.id%game.team_size+1)
			txt(num,p.x-24,p.y-10,15,BLUE if f.side==0 else RED,1,true,true)
			var status:String=f.status()
			var color:=LIGHT
			if status in ["定身","网缚"]: color=GOLD
			elif latest.has(f.id):
				var e:Dictionary=latest[f.id]
				status=str(e.msg).get_slice(" ",str(e.msg).count(" "))
				color=Color("74f6a3") if e.kind=="heal" else GOLD
			else: status=B.ROLES[f.role]
			txt(status,p.x+8,p.y-10,14,color,1,true,true)
		else:
			txt(title,p.x,p.y-11,15,GOLD if f.stun>0 or f.slow>0 else LIGHT,1,true,true)
		draw_rect(Rect2(p.x-33,p.y-5,66,9),INK)
		draw_rect(Rect2(p.x-31,p.y-3,62.0*f.hp/f.max_hp,5),hue)
		if f.queued:
			txt(f.describe(),p.x,p.y+81,14,GOLD,1,true,true)
	if arena.stage: return
	for m in game.shots:
		if arena.flights.has(m) or m.delay>0.00001: continue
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
	var image:Texture2D = arena.skin.icon(id)
	if image != null:
		var frame := Rect2(p-Vector2.ONE*18*scale_factor,Vector2.ONE*36*scale_factor)
		draw_texture_rect(image,frame,false)
		draw_rect(frame,c,false,1.4)
		return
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

func portrait(f,p:Vector2,scale_factor:float) -> void:
	if f.role==B.WATER:
		emblem(p,f.role,BLUE if f.side==0 else RED,scale_factor)
		return
	var icon:Texture2D=arena.skin.portrait(f.face if f.face>=0 else 4*f.role+f.side)
	var rect:=Rect2(p-Vector2.ONE*18*scale_factor,Vector2.ONE*36*scale_factor)
	if icon: draw_texture_rect(icon,rect,false,Color.WHITE if f.hp>0 else Color("666666"))
	draw_rect(rect,BLUE if f.side==0 else RED,false,1.2)

func roster() -> void:
	row_hits.clear()
	var x:=1116
	var y:=20
	var h:=mini(54, int(258.0/game.team_size))
	for side in 2:
		var hue := BLUE if side==0 else RED
		var ids:=range(side*game.team_size,(side+1)*game.team_size)
		if not game.custom and game.units[6+side].hp>0: ids.append(6+side)
		plate(Rect2(x,y,305,47+ids.size()*h),PANEL,Color(hue,0.56))
		txt("蓝队" if side==0 else "红队",x+14,y+25,17,hue,0,true)
		txt("HP   AC",x+110,y+24,13,DIM,1)
		txt("直发冷却" if game.custom else "冷却",x+183,y+24,13,DIM,1)
		txt("行动",x+261,y+24,13,DIM,1)
		y+=34
		for i in ids:
			var f=game.units[i]
			var row:=Rect2(x+5,y,295,h)
			row_hits[i]=row
			var ink:=LIGHT if f.hp>0 else DIM
			if i in selected or row.has_point(pointer):
				draw_rect(row,Color(hue,0.16))
				draw_rect(Rect2(x+5,y,3,h),hue)
			var mid:=float(y)+h*0.45
			portrait(f,Vector2(x+24,mid),minf(0.77,h/49.0))
			txt(str(i%game.team_size+1)+B.ROLES[f.role] if f.role!=B.WATER else "水元素",x+40,mid+5,12,ink)
			txt("%d"%f.hp,x+98,mid+5,14,ink,1,true)
			txt("%d"%f.ac(),x+126,mid+5,13,DIM,1)
			var cd:=PackedStringArray()
			for value in f.cd.slice(0,f.direct_size()):
				cd.append(str(ceili(value)) if value>0 else "·")
			txt((" ".join(cd) if f.role!=B.WATER else "%ds"%ceili(f.life)) if f.hp>0 else "—",x+181,mid+5,13,DIM,1)
			var state:String=f.describe()
			if not f.pending.is_empty(): state=state.left(3)+" +"+str(f.pending.size())
			txt(state,x+262,mid+5,12,GOLD if f.queued or not f.pending.is_empty() else ink,1)
			draw_rect(Rect2(x+12,y+h-5,281,3),INK)
			draw_rect(Rect2(x+12,y+h-5,281.0*f.hp/f.max_hp,3),hue)
			y+=h
		y+=25

func slot_rect(i:int) -> Rect2:
	if not game.custom: return SKILL_HIT[i]
	var main:int=game.units[selected[0]].direct_size()
	if i>=main: return Rect2(389+(i-main)*178,616,168,62)
	return Rect2(389+i*178,693,168,79)

func describe_skill(k:int) -> String:
	if game.custom:
		var caster=game.units[selected[0]]
		var instant:="  ·  首次瞬发" if caster.role==B.MAGE and not caster.used_spells.has(k) else ""
		if caster.tree: return B.describe_skill(k,caster.level,caster.main)+instant
		return B.skill_hint(k,caster.level,caster.main)+instant
	match k:
		B.HAMMER: return "选择敌人  ·  射程 %d  ·  命中 %d 点并眩晕 %s 秒"%[B.RANGE[k],B.POWER[k],B.STUN_TIME]
		B.CLAP: return "周围 %d  ·  命中 %d 点，移速降低 %d%% 持续 %s 秒"%[B.RANGE[k],B.POWER[k],roundi((1-B.SLOW_FACTOR)*100),B.SLOW_TIME]
		B.ICE: return "射程 %d  ·  半径 %d  ·  命中 %d 点，未中 %d 点"%[B.RANGE[k],B.ICE_RADIUS,B.POWER[k],floori(B.POWER[k]*B.ON_MISS[k])]
		B.SUMMON: return "召唤水元素  ·  %d 生命  ·  可操控 %s 秒"%[B.HP[B.WATER],B.WATER_LIFE]
		B.FAN: return "周围 %d  ·  命中 %d 点，未中 %d 点"%[B.RANGE[k],B.POWER[k],floori(B.POWER[k]*B.ON_MISS[k])]
		B.BLINK: return "左键选择落点  ·  最远 %d  ·  无需掷骰"%B.RANGE[k]
	return ""

func matrix_cell(row:int,col:int) -> Rect2:
	return Rect2(416+col*167,335+row*56,161,50)

func draw_matrix(f:B.Fighter) -> void:
	plate(Rect2(349,280,752,285),PANEL,GOLD)
	txt("F",380,315,19,GOLD,1,true)
	for i in 4:
		txt(B.HOTKEYS[i],496+i*167,315,17,GOLD,1,true)
		txt(B.HOTKEYS[i],380,366+i*56,17,GOLD if i==book_row else LIGHT,1,true)
		for j in 4:
			var box:=matrix_cell(i,j)
			var k:int=B.BOOK[i][j]
			var slot:=f.skills.find(k)
			var tint:=DIM
			if slot>=0 and f.uses.get(k,1)>0 and f.cd[slot]<=0:
				tint=GOLD if box.has_point(pointer) or i==book_row else BLUE
			plate(box,Color("25485d") if slot>=0 else INK,tint if slot>=0 else OUTLINE,4)
			if slot>=0: emblem(box.position+Vector2(25,25),4+k,tint,0.75)
			txt(B.SKILLS[k],box.position.x+48,box.position.y+31,15,tint,0,slot>=0)

func footer() -> void:
	if selected.is_empty(): return
	var f = game.units[selected[0]]
	var left:=151 if game.custom else 296
	plate(Rect2(left,681,238+178*f.direct_size() if game.custom else 606,106))
	portrait(f,Vector2(left+43,734),1.42)
	txt(B.CHARACTERS[f.face][2] if f.face>=0 else B.ROLES[f.role],left+87,719,19,LIGHT,0,true)
	txt("%d / %d  ·  AC %d"%[f.hp,f.max_hp,f.ac()],left+87,745,15,DIM)
	if selected.size()>1: txt("已选 %d 人    Tab 切换"%selected.size(),left+87,770,13,BLUE)
	elif f.marked>=0: txt("对红%d  命中 +%d  伤害 +%d"%[f.marked%game.team_size+1,f.bonus+f.main,B.SMITE_DAMAGE],left+87,770,12,GOLD)
	elif game.custom: txt("命中 %+d   重击 %s"%[f.bonus+f.training,B.DamageRules.interval(f.crit_min)],left+87,770,13,BLUE)
	if f.role == B.WATER:
		txt("水元素    剩余 %d 秒"%ceili(f.life),713,742,19,BLUE,1,true)
		return
	var hint := ""
	for i in f.skills.size():
		var k:int = f.skills[i]
		var rect:Rect2 = slot_rect(i)
		var x := rect.position.x
		var hover := rect.has_point(pointer)
		var row:int=i-f.direct_size()
		var key:String
		if row>=0: key="F"+B.HOTKEYS[row]+B.HOTKEYS[B.BOOK[row].find(k)]
		else: key=f.keys()[i]
		var follow:bool=k==B.HOOK and f.has(k)
		var empty:bool=f.uses.get(k,1)<=0
		var highlight:bool=aiming==k or hover or (row>=0 and book_owner==f.id and book_row==row)
		var hue:=GOLD if highlight else (BLUE if (f.cd[i]<=0 or follow) and not empty else DIM)
		plate(rect,Color("28404e") if highlight else Color("1a303b"),hue,5)
		var y:=rect.get_center().y
		emblem(Vector2(x+28,y),4+k,hue,1.0)
		txt(key,x+54,y-7,14,GOLD,0,true)
		var ready:="瞬发" if game.custom and f.role==B.MAGE and not f.used_spells.has(k) else "就绪"
		if k in f.uses: ready+=" ×%d"%f.uses[k]
		if f.cd[i]>0: ready="%.1f 秒"%f.cd[i]
		if follow: ready="追击"
		if empty: ready="本战用尽"
		txt(ready,x+101,y-7,13,hue)
		txt(B.SKILLS[k],x+54,y+19,17,DIM if empty else LIGHT,0,true)
		if empty: draw_rect(rect,Color(0,0,0,0.23))
		elif f.cd[i]>0 and not follow: draw_rect(Rect2(x+5,rect.end.y-6,(rect.size.x-10)*f.cd[i]/B.CD[k],3),GOLD)
		if hover: hint = describe_skill(k)
	if aiming>=0: hint = describe_skill(aiming)+"    Esc 取消"
	if attack_mode: hint = "选择攻击目标或地点    Esc 取消"
	if note_time > 0: hint = note
	if book_owner==f.id:
		draw_matrix(f)
		hint="法术矩阵    F → 选择行 Q / W / E / R" if book_row<0 else "法术矩阵    F → "+B.HOTKEYS[book_row]+" → 选择已准备的列"
	if hint != "" and not chat.visible:
		var top:=569 if f.direct_size()<f.skills.size() else 630
		plate(Rect2(123,top,986,39),PANEL,GOLD)
		txt(hint,616,top+26,15,LIGHT,1)
	if game.custom and Rect2(left,681,238,106).has_point(pointer) and not chat.visible:
		plate(Rect2(151,485,568,122),PANEL,GOLD)
		txt("等级 %d     BAB %+d     强韧 %+d     反射 %+d     意志 %+d"%[f.level,f.bab,f.saves[0],f.saves[1],f.saves[2]],171,519,16,GOLD)
		for i in 6: txt("%s %d"%[B.ABILITY_NAMES[i],f.scores[i]],171+88*i,554,15,LIGHT)
		txt("重击 %s ×2    临时生命 %d    抗性  %s"%[B.DamageRules.interval(f.crit_min),f.buffer,B.DamageRules.summary(f.resists)],171,587,15,BLUE)

func _draw() -> void:
	if game == null: return
	for zone in game.zones:
		if zone.kind==B.MINE and zone.side==1: continue
		var fill:Color={B.WEB:Color("c7dbdc"),B.DARK:Color("53276f"),B.SLEET:Color("63c8ea"),B.MINE:RED}.get(zone.kind,Color("c69644"))
		circle(zone.pos,90 if zone.kind==B.MINE else B.AREA[zone.kind],fill,0.35,3)
		var mark:Vector2 = arena.screen(zone.pos)
		txt("%s %.1f"%[B.SKILLS[zone.kind],zone.end-game.elapsed],mark.x,mark.y,15,GOLD,1,true,true)
	for f in game.units:
		if f.preparing==B.CLEAVE:
			circle(f.pos,B.AREA[B.CLEAVE],GOLD,0.10)
			circle(f.pos,150,RED)
	aiming_overlay()
	for e in effects: fx(e)
	bars()
	# Score and the Space action.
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
	txt("空格   "+status,593,53,19,GOLD,1,true)
	var phase := "已暂停" if on else "交战中"
	if game.winner >= 0: phase = "已结束"
	elif game.elapsed == 0.0 and on: phase = "部署中"
	txt("第 %d 局  ·  "%game.bout+phase,593,104,17,LIGHT,1,true,true)
	plate(Rect2(23,22,193,46),PANEL,OUTLINE)
	diamond(Vector2(49,45),13,GOLD)
	diamond(Vector2(49,45),9,PANEL)
	txt("D20",70,52,20,GOLD,0,true)
	txt("战术暂停",124,51,17,LIGHT,0,true)
	plate(BACK,PANEL,OUTLINE)
	txt("B   重新配队",119,104,16,GOLD,1,true)
	if game.custom:
		plate(LOG_BUTTON,PANEL,GOLD if show_log else OUTLINE)
		txt("L   战斗记录",118,146,15,LIGHT,1,true,true)
		if show_log:
			plate(LOG_AREA,PANEL)
			for j in mini(9,game.history.size()):
				var entry:String=game.history[j]
				var size:=13
				while size>10 and font.get_string_size(entry,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>LOG_AREA.size.x-24: size-=1
				txt(entry,34,185+j*25,size,LIGHT if j==0 else DIM)
	roster()
	footer()
	if game.custom: chat.render(self)
	plate(Rect2(1120,664,295,123))
	txt("左键选人 / 框选    右键移动 / 攻击",1137,694,15,LIGHT)
	txt("QWER 技能    空格 暂停    Esc 取消",1137,720,15,LIGHT)
	txt("方向键 / 贴边 / Alt + WASD  移镜",1137,747,14,DIM)
	txt("Alt + Q/E 旋转    Home 回中    Enter 指令",1137,772,13,GOLD)
	if game.winner != -1:
		plate(Rect2(392,321,402,141),Color("101e28f7"),GOLD,14)
		txt("平局" if game.winner==2 else ("蓝队胜利" if game.winner==0 else "红队胜利"),593,380,34,BLUE if game.winner==0 else RED,1,true)
		var summary := "输入 -r 重开"
		if game.auto_next: summary = ("已暂停  ·  " if on else "")+"%d 秒后下一局"%ceili(game.restart)
		txt(summary,593,425,19,LIGHT,1)
