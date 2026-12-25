extends Control
## Local pre-match editor. The match receives a deep copy and owns all combat state.
signal enter(data:Array)
const B = preload("teams.gd")
const Pack = preload("skin.gd")
const BG := Color("08141d")
const PANEL := Color("102331f4")
const LINE := Color("335061")
const INK := Color("f8f2df")
const DIM := Color("a2b8bf")
const GOLD := Color("f5cb7c")
const BLUE := Color("74d4fa")
const RED := Color("ff9981")
var teams := B.restore()
var side := 0
var member_index := 0
var slot := 0
var pack := Pack.new()
var font := SystemFont.new()
var bold := SystemFont.new()
var pointer := Vector2(-1,-1)
var buttons := {}
var tip := ""
var notice := ""
var preview := SubViewport.new()
var model:Node3D
var preview_key := -1
var camera := Camera3D.new()
var saved_path := B.SAVE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	font.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei","PingFang SC"])
	bold.font_names=font.font_names
	bold.font_weight=700
	if not pack.setup() or not B.CHARACTERS.all(func(c): return pack.models.has(c[0]) and pack.icons.has(c[1])):
		notice="缺少选人资源。请运行 Build-Encounter.ps1 重新生成本机资源包。"
		pack.ready=false
		return
	preview.size=Vector2i(420,360)
	preview.transparent_bg=false
	preview.own_world_3d=true
	preview.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(preview)
	preview.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.environment=Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.background_color=Color("132f3b")
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color=Color("f5edda")
	camera.environment.ambient_light_energy=0.88
	var sun:=DirectionalLight3D.new()
	preview.add_child(sun)
	sun.rotation_degrees=Vector3(-44,-36,0)
	update_model()

func card() -> Dictionary:
	return teams[side][member_index]

func update_model() -> void:
	var face:int=card().face
	if preview_key==face+side*100: return
	preview_key=face+side*100
	if model: model.queue_free()
	model=pack.instance(B.CHARACTERS[face][0],side)
	preview.add_child(model)
	model.rotation.y=-1.03
	var height:float=[1.20,1.38,1.13,1.60,1.83,1.34,1.26,2.04,1.88,1.96,2.02,1.25][face]
	camera.size=height*1.35
	var center:=Vector3.UP*height*0.50
	camera.position=center+Vector3(0,1.6,7)
	camera.look_at(center)
	for p in model.find_children("*","AnimationPlayer",true,false):
		for clip in ["Stand-1","Stand","Stand1"]:
			if p.has_animation(clip):
				p.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
				p.play(clip)
				break

func choose(action:String) -> void:
	if not pack.ready: return
	var args:=action.split(":")
	var value:=int(args[1]) if args.size()>1 else 0
	var c:=card()
	notice=""
	match args[0]:
		"side":
			side=value
			slot=0
		"member":
			if value>=teams[side].size(): return
			member_index=value
			slot=0
		"count":
			var n:=clampi(teams[0].size()+value,1,B.MAX_N)
			for s in 2:
				if teams[s].size()>n: teams[s].pop_back()
				elif teams[s].size()<n: teams[s].append(B.member(((n-1)%3)*4+s))
			member_index=mini(member_index,n-1)
			slot=0
		"face":
			if B.CHARACTERS[value][3]!=B.CHARACTERS[c.face][3]:
				teams[side][member_index]=B.member(value)
				slot=0
			else: c.face=value
		"slot":
			if value<c.skills.size(): slot=value
		"skill":
			if value not in B.POOLS[B.CHARACTERS[c.face][3]]: return
			var old:int=c.skills.find(value)
			if old>=0: c.skills[old]=c.skills[slot]
			c.skills[slot]=value
			slot=(slot+1)%c.skills.size()
		"minus":
			if c.points[value]>0: c.points[value]-=1
		"plus":
			if spare(c)<=0: notice="点数已用完，先从另一项减去 1 点。"
			elif c.points[value]<2: c.points[value]+=1
		"mirror":
			teams[1]=teams[0].duplicate(true)
			notice="蓝队已复制给红队，双方可分别编辑。"
		"reset":
			teams[side][member_index]=B.member(c.face)
			slot=0
		"load":
			teams=B.restore(saved_path)
			member_index=0
			slot=0
			notice="已载入上次保存的阵容。"
		"save","play":
			if not B.valid(teams):
				for s in 2:
					for i in teams[s].size():
						if spare(teams[s][i])>0:
							side=s
							member_index=i
							slot=0
							notice="请分配完当前角色的剩余点数。"
							update_model()
							queue_redraw()
							return
				notice="阵容无效，请检查点数和技能。"
			elif not B.save_teams(teams,saved_path): notice="保存失败，请检查存档目录。"
			elif action=="play": enter.emit(teams.duplicate(true))
			else: notice="已保存两队阵容、属性和技能顺序。"
		"classic": enter.emit([])
	update_model()
	queue_redraw()

func spare(c:Dictionary) -> int:
	return 3-c.points[0]-c.points[1]-c.points[2]

func _input(ev:InputEvent) -> void:
	if ev is InputEventMouse:
		pointer=ev.position
		queue_redraw()
	if ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT and ev.pressed:
		for id in buttons:
			if buttons[id].has_point(pointer):
				choose(id)
				get_viewport().set_input_as_handled()
				return
	if ev is InputEventKey and ev.pressed and not ev.echo and not ev.alt_pressed:
		var key:=[KEY_Q,KEY_W,KEY_E,KEY_R].find(ev.keycode)
		if key>=0 and key<card().skills.size(): choose("slot:"+str(key))
		if ev.keycode in [KEY_ENTER,KEY_KP_ENTER]: choose("play")

func label(s:String,x:float,y:float,sz:=16,color:=INK,centered:=false,strong:=false) -> void:
	var f:=bold if strong else font
	if centered: x-=0.5*f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	draw_string(f,Vector2(roundf(x),y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,color)

func panel(r:Rect2,fill:=PANEL,stroke:=LINE) -> void:
	draw_rect(r,fill)
	draw_rect(r,stroke,false,1.2)
	draw_line(r.position,r.position+Vector2(r.size.x,0),Color(stroke,0.8),2.0)

func button(id:String,r:Rect2,title:String,active:=false,tint:=GOLD,sz:=16) -> bool:
	buttons[id]=r
	var hot:=r.has_point(pointer)
	panel(r,Color("284454") if hot else (BG.lerp(tint,0.15) if active else Color("142c39")),tint if hot or active else LINE)
	if title!="": label(title,r.get_center().x,r.get_center().y+sz*0.35,sz,tint if active or hot else INK,true,true)
	return hot

func icon(tex:Texture2D,r:Rect2,tint:=LINE) -> void:
	if tex: draw_texture_rect(tex,r,false)
	draw_rect(r,tint,false,1.2)

func _draw() -> void:
	draw_rect(Rect2(0,0,1440,810),BG)
	if not pack.ready:
		label(notice,720,400,20,GOLD,true)
		return
	buttons.clear()
	tip=""
	var c:=card()
	var st:=B.stats(c)
	var hue:=BLUE if side==0 else RED
	var n:int=teams[0].size()
	draw_rect(Rect2(0,0,1440,91),Color("0e202b"))
	draw_line(Vector2(0,90),Vector2(1440,90),LINE,1.5)
	label("D20",34,56,29,GOLD,false,true)
	label("遭遇战",116,55,26,INK,false,true)
	label("战前构筑",231,54,17,DIM)
	button("count:-1",Rect2(495,24,44,43),"−",false,GOLD,24)
	label("%d   v   %d"%[n,n],613,55,26,INK,true,true)
	button("count:1",Rect2(686,24,44,43),"+",false,GOLD,23)
	label("每队 1–8 人",750,53,15,DIM)
	button("classic",Rect2(960,25,147,41),"经典 3v3")
	button("load",Rect2(1121,25,132,41),"载入阵容")
	button("save",Rect2(1267,25,140,41),"保存阵容")
	panel(Rect2(30,112,279,593))
	button("side:0",Rect2(44,128,123,40),"蓝队 · 玩家",side==0,BLUE)
	button("side:1",Rect2(172,128,123,40),"红队 · 电脑",side==1,RED)
	for i in n:
		var y:=181+i*56
		var row:Dictionary=teams[side][i]
		var meta:Array=B.CHARACTERS[row.face]
		button("member:"+str(i),Rect2(44,y,251,52),"",member_index==i,hue)
		label(str(i+1),59,y+32,14,hue,true,true)
		icon(pack.icons[meta[1]],Rect2(74,y+6,40,40),hue)
		label(meta[2],124,y+22,15,INK,false,true)
		label(B.ROLES[meta[3]],124,y+42,13,DIM)
		for j in row.skills.size():
			icon(pack.icon(4+row.skills[j]),Rect2(228+(j%2)*26,y+3+int(j/2)*23,22,22))
		if spare(row)>0: label("!",285,y+33,18,GOLD,true,true)
	if n<8:
		label("点击队员，再选择角色",168,211+n*56,14,DIM,true)
	button("mirror",Rect2(44,644,251,44),"复制蓝队  →  红队")
	panel(Rect2(327,112,491,593))
	label("选择角色",350,151,21,INK,false,true)
	label("同职业换头像保留配点与技能",585,150,14,DIM)
	for role in 3:
		var y:=174+role*174
		label(B.ROLES[role],352,y+15,17,GOLD,false,true)
		draw_line(Vector2(401,y+9),Vector2(791,y+9),LINE)
		for i in 4:
			var id:=4*role+i
			var face:Array=B.CHARACTERS[id]
			var x:=348+i*114
			var hot:=button("face:"+str(id),Rect2(x,y+29,106,132),"",c.face==id,hue)
			icon(pack.icons[face[1]],Rect2(x+7,y+36,92,92),GOLD if hot else LINE)
			label(face[2],x+53,y+151,15,hue if id==c.face else INK,true,id==c.face)
			if c.face==id:
				draw_rect(Rect2(x+1,y+30,25,24),hue)
				label("✓",x+14,y+48,16,BG,true,true)
	panel(Rect2(836,112,574,593))
	var face:Array=B.CHARACTERS[c.face]
	draw_rect(Rect2(854,127,169,149),Color("0b1c26"))
	draw_circle(Vector2(939,200),68,Color(hue,0.07))
	draw_arc(Vector2(939,200),68,0,TAU,64,Color(hue,0.32),1.3,true)
	draw_texture_rect(preview.get_texture(),Rect2(853,126,172,148),false)
	label(face[2],1042,159,24,INK,false,true)
	label("%s  ·  %s %d"%[B.ROLES[st.role],"蓝队" if side==0 else "红队",member_index+1],1043,187,16,hue)
	for i in 4:
		var x:=1070+i*89
		label(["生命","AC","命中","普攻"][i],x,223,14,DIM,true)
		label([str(st.hp),str(st.ac),"+%d"%st.bonus,"1d%d+%d"%[B.WEAPON[st.role],st.mod_main]][i],x,252,19,INK,true,true)
	label("属性分配",858,305,17,GOLD,false,true)
	label("剩余 %d / 3"%spare(c),963,305,15,hue)
	button("reset",Rect2(1282,282,106,32),"重置角色",false,GOLD,14)
	for i in 3:
		var x:int=857+i*181
		label([B.MAIN_STAT[st.role],"体质","防御训练"][i],x,341,14,DIM)
		label([str(st.main),str(st.con),"%+d AC"%(c.points[2]-1)][i],x+120,341,15,INK,true,true)
		button("minus:"+str(i),Rect2(x,351,40,32),"−")
		button("plus:"+str(i),Rect2(x+121,351,40,32),"+")
		for p in 2: draw_rect(Rect2(x+48+35*p,362,29,10),hue if p<c.points[i] else LINE)
	label("技能槽",858,416,17,GOLD,false,true)
	label("先选槽位，再点技能替换或交换",963,416,14,DIM)
	for i in c.skills.size():
		var x:int=857+i*135
		var k:int=c.skills[i]
		if button("slot:"+str(i),Rect2(x,429,126,53),"",slot==i): tip=B.hint(k)
		icon(pack.icon(4+k),Rect2(x+6,437,37,37))
		label(B.HOTKEYS[i],x+53,449,14,GOLD,false,true)
		label(B.SKILLS[k],x+51,471,14,INK)
	label("可选技能    %d 选 %d"%[B.POOLS[st.role].size(),c.skills.size()],858,513,16,GOLD,false,true)
	for j in B.POOLS[st.role].size():
		var k:int=B.POOLS[st.role][j]
		var x:int=857+j%2*272
		var y:=524+int(j/2)*42
		var at:int=c.skills.find(k)
		if button("skill:"+str(k),Rect2(x,y,261,38),"",at>=0,hue): tip=B.hint(k)
		icon(pack.icon(4+k),Rect2(x+4,y+3,32,32))
		label(B.SKILLS[k],x+45,y+25,15)
		label(B.targeting(k),x+140,y+25,13,DIM)
		label("%ds"%B.CD[k],x+192,y+25,14,DIM)
		if at>=0: label(B.HOTKEYS[at],x+241,y+25,15,hue,true,true)
	draw_rect(Rect2(0,727,1440,83),Color("0f222c"))
	label("技能说明" if tip else "部署提示",39,776,16,GOLD,false,true)
	label(tip if tip else (notice if notice else "点头像替换当前队员。进入战场后可暂停部署，按空格开战。"),148,776,16,INK)
	var start:=Rect2(1142,740,266,56)
	buttons["play"]=start
	panel(start,Color("ffe3a4") if start.has_point(pointer) else GOLD,Color("fbe7bb"))
	label("进入战场    ↵",1275,777,21,BG,true,true)
