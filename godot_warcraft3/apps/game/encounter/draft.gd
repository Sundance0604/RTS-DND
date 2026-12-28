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
const Demo=preload("showcase/catalog.gd")
var teams := Demo.roster()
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
const Kit=preload("loadout.gd")
var preview_key := ""
var options := {}
var equipped := {}
var choosing := ""
var page := 0
var turning := false
var yaw := 3.54
const VIEW:=Rect2(343,174,459,316)
var camera := Camera3D.new()
var saved_path := Demo.SAVE if Demo.active() else B.SAVE

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	font.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei","PingFang SC"])
	bold.font_names=font.font_names
	bold.font_weight=700
	if not pack.setup() or not B.CHARACTERS.all(func(c): return pack.models.has(c[0]) and pack.icons.has(c[1])):
		notice="缺少选人资源。请运行 Build-Encounter.ps1 重新生成本机资源包。"
		pack.ready=false
		return
	preview.size=Vector2i(918,632)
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
	camera.environment.ambient_light_energy=0.58
	preview.msaa_3d=Viewport.MSAA_2X
	Kit.light_metal(camera.environment)
	var base:=preload("art.gd").new()
	base.rod(Vector3.DOWN*0.08,Vector3.DOWN*0.01,0.91,0.88,Color("243f4f"),64)
	base.ring(Vector3.ZERO,0.84,0.012,Color("af9669"),80)
	base.ring(Vector3.ZERO,0.81,0.006,Color("7f877c"),80)
	var stage:=Node3D.new()
	preview.add_child(stage)
	base.bake(stage,"Turntable",false)
	var sun:=DirectionalLight3D.new()
	preview.add_child(sun)
	sun.rotation_degrees=Vector3(-37,-28,0)
	var rim:=DirectionalLight3D.new()
	preview.add_child(rim)
	rim.rotation_degrees=Vector3(-30,160,0)
	rim.light_color=Color("a9d9ff")
	rim.light_energy=1.1
	update_model()

func card() -> Dictionary:
	return teams[side][member_index]

func frame_model() -> void:
	var center:=Vector3.UP*0.97
	camera.position=center+Vector3(0,0.78,6).rotated(Vector3.UP,yaw)
	camera.look_at(center)

func update_model() -> void:
	var c:=card()
	var face:int=c.face
	var role:int=B.CHARACTERS[face][3]
	if not c.has("equipment"): c.equipment={}
	var key:=str([face,side,c.equipment])
	if preview_key==key: return
	preview_key=key
	var fitted:=pack.loadout.create(face,side,c.equipment)
	if model: model.free()
	options=fitted.get("choices",{})
	equipped=fitted.get("current",{})
	camera.size=2.37
	if fitted.is_empty():
		model=pack.instance(B.CHARACTERS[face][0],side)
		model.rotation.y=2.0
		camera.size=3.0
		notice="本机动作或装备资源缺失，已使用备用模型。"
	else:
		model=fitted.model
		for item in c.equipment.keys():
			if equipped.get(item)!=c.equipment[item]:
				c.equipment.erase(item)
				notice="不适配当前体型的装备已恢复默认。"
	preview.add_child(model)
	frame_model()
	for p in model.find_children("*","AnimationPlayer",true,false):
		for clip in [Kit.LIBRARY[role]+"/Idle1","Stand-1","Stand","Stand1"]:
			if p.has_animation(clip):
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
				elif teams[s].size()<n:
					var face:=((n-1)%4)*4+s
					teams[s].append(B.career_member(face) if c.has("branch") else B.member(face))
			member_index=mini(member_index,n-1)
			slot=0
		"face","look":
			if args[0]=="face" and B.CHARACTERS[value][3]==B.CHARACTERS[c.face][3]: return
			if B.CHARACTERS[value][3]!=B.CHARACTERS[c.face][3]:
				var next:=B.career_member(value) if c.has("branch") else B.member(value)
				next.level=c.level
				teams[side][member_index]=next
				slot=0
			else: c.face=value
		"gear":
			choosing=args[1]
			page=Kit.pick(options[choosing],equipped[choosing],"")/12
		"page": page+=value
		"close": choosing=""
		"equip":
			c.equipment[choosing]=options[choosing][value][0]
			if pack.loadout.demo.enabled and choosing=="armor":
				var match_id:=Demo.SUITS.find(c.equipment.armor)
				if match_id>=0: c.equipment.helmet=Demo.helm_id(match_id)
				elif str(c.equipment.get("helmet","")).begins_with("showcase_helm_"): c.equipment.erase("helmet")
			choosing=""
		"mode":
			var next:=B.member(c.face) if c.has("branch") else B.career_member(c.face)
			next.equipment=c.equipment
			next.level=c.level
			next.scores=c.scores
			teams[side][member_index]=next
			slot=0
		"old":
			teams=B.restore(B.FREE_SAVE)
			member_index=0
			slot=0
			notice="已载入自由配技阵容。保存时写入新存档，旧档保留。"
		"race","prey": c[args[0]]=(c[args[0]]+1)%B.RACES.size()
		"agent": c.agent=(c.agent+1)%3
		"branch":
			if value not in B.PATHS[B.role_of(c)]: return
			c.branch=value
			c.skills=B.PATH_SKILLS[value].duplicate()
		"feat":
			choosing="feat"
			slot=value
		"learn":
			var prev:int=c.feats.find(value)
			if prev>=0: c.feats[prev]=c.feats[slot]
			c.feats[slot]=value
			choosing=""
		"book": choosing="book"
		"prepare": c.book[value]=int(args[2])
		"slot":
			if value<c.skills.size(): slot=value
		"skill":
			if c.has("branch"): return
			if value not in B.POOLS[B.CHARACTERS[c.face][3]]: return
			var old:int=c.skills.find(value)
			if old>=0: c.skills[old]=c.skills[slot]
			c.skills[slot]=value
			slot=(slot+1)%c.skills.size()
		"level":
			c.level=clampi(c.level+value,1,6)
			slot=0
		"minus":
			if c.scores[value]>B.MIN_SCORE: c.scores[value]-=1
		"plus":
			if spare(c)<=0: notice="点数已用完，先从另一项减去 1 点。"
			elif c.scores[value]<B.MAX_SCORE: c.scores[value]+=1
		"mirror":
			teams[1]=teams[0].duplicate(true)
			notice="蓝队已复制给红队，双方可分别编辑。"
		"reset":
			teams[side][member_index]=B.career_member(c.face) if c.has("branch") else B.member(c.face)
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
			else: notice="已保存两队阵容、装备、属性和技能。"
		"classic": enter.emit([])
	update_model()
	queue_redraw()

func spare(c:Dictionary) -> int:
	var free:=B.SCORE_TOTAL
	for score in c.scores: free-=score
	return free

func _input(ev:InputEvent) -> void:
	if ev is InputEventMouse:
		pointer=ev.position
		queue_redraw()
	if ev is InputEventMouseMotion and turning:
		yaw-=ev.relative.x*0.012
		frame_model()
	if ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT:
		turning=ev.pressed and choosing=="" and VIEW.has_point(pointer)
		if not ev.pressed: return
		for id in buttons:
			if buttons[id].has_point(pointer):
				choose(id)
				get_viewport().set_input_as_handled()
				return
	if ev is InputEventKey and ev.pressed and not ev.echo and not ev.alt_pressed:
		if choosing!="":
			if ev.keycode==KEY_ESCAPE: choose("close")
			return
		if ev.keycode==KEY_F and card().has("branch") and B.role_of(card())==B.MAGE: choose("book")
		var key:=B.keys(B.CHARACTERS[card().face][3]).find(OS.get_keycode_string(ev.keycode))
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
	if button("mode",Rect2(345,25,123,41),"职业树" if c.has("branch") else "自由配技",true,hue,16): tip="点击切换当前角色的职业树 / 自由配技，保留等级、属性和装备。技能和专长恢复默认。"
	button("old",Rect2(848,25,98,41),"旧阵容",false,GOLD,15)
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
		icon(pack.portrait(row.face),Rect2(74,y+6,40,40),hue)
		label(meta[2],124,y+22,15,INK,false,true)
		label("%s  Lv.%d"%[B.ROLES[B.role_of(row)],row.level],124,y+42,13,DIM)
		for j in mini(4,B.active_skills(row).size()):
			icon(pack.icon(4+row.skills[j]),Rect2(228+(j%2)*26,y+3+int(j/2)*23,22,22))
		if spare(row)>0: label("!",285,y+33,18,GOLD,true,true)
	if n<8:
		label("点选队员，再选择职业",168,211+n*56,14,DIM,true)
	button("mirror",Rect2(44,644,251,44),"复制蓝队  →  红队")
	panel(Rect2(327,112,491,593))
	var group:=int(c.face/4)
	for i in 4:
		button("face:"+str(i*4),Rect2(343+i*116,126,111,39),B.ROLES[B.CAREERS[i] if c.has("branch") else B.PLAYABLE[i]],i==group,hue)
	draw_texture_rect(preview.get_texture(),VIEW,false)
	label("拖动旋转",357,478,13,DIM)
	label(Kit.Gear.MODES[Kit.GRIP[st.role]],750,478,14,GOLD,true)
	var row_y:=503
	for item in B.GEAR_SLOTS:
		if not options.has(item): continue
		var caption:String={"armor":"护甲","helmet":"头盔","weapon":"主手","shield":"副手"}[item]
		var name:String=options[item][Kit.pick(options[item],equipped[item],"")][1]
		if button("gear:"+item,Rect2(343,row_y,459,40),""): tip="点击选择装备。装备只改变外观，职业决定武器类型和战斗属性。"
		label(caption,358,row_y+26,15,GOLD)
		label(name.left(30),432,row_y+26,16,INK)
		label("›",780,row_y+27,22,hue,true)
		row_y+=47
	if row_y<680: label("外观装备不改变战斗属性",358,row_y+23,14,DIM)
	panel(Rect2(836,112,574,593))
	label("选择形象",858,145,17,GOLD,false,true)
	label("职业等级",1138,144,14,DIM)
	button("level:-1",Rect2(1213,121,36,32),"−",false,hue,18)
	label("%d / 6"%c.level,1297,144,16,INK,true,true)
	button("level:1",Rect2(1348,121,36,32),"+",false,hue,18)
	for i in 4:
		var id:=4*group+i
		var x:=857+i*135
		var face:Array=B.CHARACTERS[id]
		var hot:=button("look:"+str(id),Rect2(x,158,126,62),"",c.face==id,hue)
		icon(pack.portrait(id),Rect2(x+5,163,52,52),GOLD if hot else LINE)
		label(face[2],x+90,185,16,hue if id==c.face else INK,true,true)
		label("男" if face[4].ends_with("Masc") else "女",x+90,206,13,DIM,true)
	for i in 5:
		var x:=858+i*108
		label(["生命","AC","BAB","命中","普攻"][i],x,252,14,DIM)
		label([str(st.hp),str(st.ac),"%+d"%st.bab,"%+d"%st.bonus,"1d%d%+d"%[B.WEAPON[st.role],st.mod_main]][i],x+65,253,16,INK,true,true)
		if Rect2(x,226,103,36).has_point(pointer):
			tip="命中 = BAB %+d + %s调整值 %+d。普攻伤害使用%s调整值。AC 随敏捷变化，生命随体质变化。"%[st.bab,B.ABILITY_NAMES[st.attack_stat],st.mods[st.attack_stat],B.MAIN_STAT[st.role]]
	label("六维属性",858,285,17,GOLD,false,true)
	label("剩余 %d 点"%spare(c),955,285,15,hue)
	label("每项 8–18，括号内为调整值",1062,285,13,DIM)
	button("reset",Rect2(1282,263,106,29),"重置角色",false,GOLD,14)
	for i in 6:
		var x:int=857+i*90
		var accent:Color=hue if i==B.PRIMARY[st.role] else INK
		label("%s (%+d)"%[B.ABILITY_NAMES[i],st.mods[i]],x+41,314,14,accent,true)
		button("minus:"+str(i),Rect2(x,321,24,30),"−",false,hue,16)
		label(str(c.scores[i]),x+42,342,16,accent,true,true)
		button("plus:"+str(i),Rect2(x+59,321,24,30),"+",false,hue,16)
		if Rect2(x,295,84,58).has_point(pointer):
			tip=["力量影响近战武器与战士、圣武士的技能。","敏捷影响 AC、反射、远程命中、盗贼和游侠的攻击。","体质影响强韧和生命。调整值每提高 1 点，生命 +8。","智力影响法师的法术难度和伤害。","感知影响意志豁免。","圣武士的正魅力调整值同时加到三项豁免。"][i]
	for i in 3:
		var x:=857+i*180
		var box:=Rect2(x,361,172,30)
		panel(box,Color("132939"))
		label(B.SAVE_NAMES[i],x+12,382,14,INK)
		var ability:int=B.SAVE_ABILITIES[i]
		label(B.ABILITY_NAMES[ability],x+59,382,13,DIM)
		label("%+d"%st.saves[i],x+142,383,16,hue,true,true)
		if box.has_point(pointer):
			var grace:="   魅力 %+d"%st.grace if st.role==B.PALADIN else ""
			if B.FORTITUDE+i in st.feats: grace+="   专长 +2"
			tip="%s = 职业基础 %+d   %s %+d%s   ·   d20 + 豁免值达到 DC 即成功，天然 1 失败，20 成功。"%[B.SAVE_NAMES[i],B.base_save(st.role,c.level,i),B.ABILITY_NAMES[ability],st.mods[ability],grace]
	if c.has("branch"): draw_tree(c,st,hue)
	else: draw_free(c,st,hue)
	draw_rect(Rect2(0,727,1440,83),Color("0f222c"))
	label("规则说明" if tip else "部署提示",39,776,16,GOLD,false,true)
	label(tip if tip else (notice if notice else "选择职业和形象，点击装备行换装。按空格开战或暂停。"),148,776,16,INK)
	var start:=Rect2(1142,740,266,56)
	buttons["play"]=start
	panel(start,Color("ffe3a4") if start.has_point(pointer) else GOLD,Color("fbe7bb"))
	label("进入战场    ↵",1275,777,21,BG,true,true)
	if choosing in ["book","feat"]: draw_choices(c,st,hue)
	elif choosing!="": draw_options()

func draw_tree(c:Dictionary,st:Dictionary,hue:Color) -> void:
	var feature:String={B.WARRIOR:"武器训练",B.PALADIN:"神恩",B.RANGER:"敏代力",B.MAGE:"准备充分"}[st.role]
	label("本职 · "+feature,858,418,15,GOLD,false,true)
	if Rect2(857,395,166,31).has_point(pointer):
		tip={B.WARRIOR:"连续普攻同一敌人，每次命中加值递增 1，最多为力量调整值。",B.PALADIN:"正魅力调整值同时加到三项豁免。",B.RANGER:"近战命中和伤害均用敏捷调整值。",B.MAGE:"每战每种法术第一次施放免读条。"}[st.role]
	label("重击 %s ×2"%B.DamageRules.interval(st.crit),1024,418,15,hue)
	if Rect2(1020,395,172,31).has_point(pointer): tip="武器命中且天然骰落入重击范围时，所有伤害分量翻倍，再分别计算抗性。仅天然 20 自动命中。"
	if button("race",Rect2(1248,397,141,29),"种族 · "+B.RACES[c.race],false,hue,14): tip="点击切换种族。屠魔游侠对选定的宿敌种族命中和伤害 +2。"
	label("2 级分支",858,453,14,DIM)
	for i in B.PATHS[st.role].size():
		var path:int=B.PATHS[st.role][i]
		if button("branch:"+str(path),Rect2(936+i*143,428,135,34),B.BRANCHES[path],c.branch==path,hue,15): tip=B.TRAITS[path]
	if c.branch==B.MUTANT: button("agent",Rect2(1222,428,167,34),"突变剂 · "+B.ABILITY_NAMES[c.agent],false,hue,14)
	elif c.branch==B.SLAYER: button("prey",Rect2(1222,428,167,34),"宿敌 · "+B.RACES[c.prey],false,hue,14)
	label(("预选 · " if c.level<2 else "")+B.TRAITS[c.branch],858,484,14,DIM if c.level<2 else INK)
	for i in 4:
		var x:=857+i*135
		var k:int=c.skills[i]
		var level:int=([1,1,3,5] if st.role==B.MAGE else [3,3,5,5])[i]
		var on:bool=c.level>=level
		var box:=Rect2(x,495,126,52)
		panel(box,Color("142c39"),LINE)
		if box.has_point(pointer): tip=B.describe_skill(k,c.level,st.mod_main)
		icon(pack.icon(4+k),Rect2(x+6,503,36,36))
		label(B.HOTKEYS[i]+"   "+("%ds"%B.CD[k] if on else "%d 级"%level),x+49,515,14,GOLD if on else DIM)
		label(B.SKILLS[k],x+49,536,14,INK if on else DIM)
		if not on: draw_rect(Rect2(x+6,503,36,36),Color(0.04,0.08,0.12,0.64))
	label("通用专长",858,574,15,GOLD,false,true)
	label("抗性   "+B.DamageRules.summary(st.resists),1009,574,14,DIM)
	for i in 3:
		var lv:=2+2*i
		var feat:int=c.feats[i]
		if button("feat:"+str(i),Rect2(857+180*i,584,172,40),"%d 级   %s"%[lv,B.FEATS[feat]],lv<=c.level,hue,15): tip=B.FEAT_HINTS[feat]+"  点击更换专长。"
	if st.role==B.MAGE:
		button("book",Rect2(857,642,125,45),"F   法术矩阵",false,GOLD,15)
		for i in 4:
			var k:int=B.BOOK[i][c.book[i]]
			if button("book:"+str(i),Rect2(989+i*101,642,96,45),B.SKILLS[k],c.level>=B.BOOK_LEVEL[i],hue,14): tip=B.describe_skill(k,c.level,st.mod_main)
	else:
		label("3 级解锁 Q W     ·     5 级解锁 E R     ·     灰色项目可提前规划",858,668,15,DIM)

func draw_choices(c:Dictionary,st:Dictionary,hue:Color) -> void:
	buttons.clear()
	draw_rect(Rect2(0,0,1440,810),Color(0.01,0.04,0.07,0.82))
	panel(Rect2(286,158,868,494),PANEL,GOLD)
	button("close",Rect2(1028,180,98,40),"完成")
	if choosing=="feat":
		label("选择通用专长   /   %d 级"%(2+2*slot),318,209,22,GOLD,false,true)
		label("同一专长只能选择一次，选择已装备的专长会交换位置。",318,249,15,DIM)
		for i in B.FEATS.size():
			var x:=317+(i%2)*407
			var y:=275+int(i/2)*86
			var pos:int=c.feats.find(i)
			button("learn:"+str(i),Rect2(x,y,399,77),"",pos==slot,hue)
			label(B.FEATS[i],x+16,y+30,17,INK,false,true)
			if pos>=0: label("%d 级"%(2+2*pos),x+330,y+30,15,hue)
			label(B.FEAT_HINTS[i],x+16,y+58,15,DIM)
	else:
		label("法术矩阵   /   每行准备一项",318,209,22,GOLD,false,true)
		label("战斗中按 F → 行 → 列，或点击已准备的法术。",318,242,15,DIM)
		var info:=""
		for i in 4:
			label(B.HOTKEYS[i],503+178*i,281,17,GOLD,true,true)
			var y:=296+i*72
			label("%s   %d 级"%[B.HOTKEYS[i],B.BOOK_LEVEL[i]],319,y+38,16,hue if c.level>=B.BOOK_LEVEL[i] else DIM)
			for j in 4:
				var x:=418+j*178
				var k:int=B.BOOK[i][j]
				if button("prepare:%d:%d"%[i,j],Rect2(x,y,171,62),"",c.book[i]==j,hue): info=B.describe_skill(k,c.level,st.mod_main)
				icon(pack.icon(4+k),Rect2(x+10,y+12,38,38))
				label(B.SKILLS[k],x+58,y+37,16,INK)
		label(info,319,621,14,INK)

func draw_free(c:Dictionary,st:Dictionary,hue:Color) -> void:
	label("技能槽",858,416,17,GOLD,false,true)
	var feature:String={B.PALADIN:"神恩",B.WARRIOR:"武器训练",B.MAGE:"准备充分"}.get(st.role,"")
	if feature!="":
		label("被动 · "+feature,1384-font.get_string_size("被动 · "+feature,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x,416,14,hue)
		if Rect2(1260,395,130,30).has_point(pointer):
			tip={B.PALADIN:"魅力调整值为正时，额外加到强韧、反射、意志。",B.WARRIOR:"连续普攻同一敌人，每次命中加值递增 1，最多为力量调整值。",B.MAGE:"每场战斗每种法术第一次施放无需读条，保留冷却和弹道。"}[st.role]
	var unlocked:=B.active_skills(c).size()
	label("3 级解锁主动技能，可提前配装" if unlocked==0 else ("灰色槽位 5 级解锁" if unlocked<c.skills.size() else "先选槽位，再点技能替换或交换"),963,416,14,DIM)
	for i in c.skills.size():
		var x:int=857+i*135
		var k:int=c.skills[i]
		if button("slot:"+str(i),Rect2(x,429,126,53),"",slot==i): tip=B.skill_hint(k,c.level,st.mod_main)
		icon(pack.icon(4+k),Rect2(x+6,437,37,37))
		label(B.keys(st.role)[i],x+53,449,14,GOLD,false,true)
		label(B.SKILLS[k],x+51,471,14,INK)
		if i>=unlocked: draw_rect(Rect2(x,429,126,53),Color(0.04,0.08,0.12,0.55))
	label("圣武士技能    可调整顺序" if st.role==B.PALADIN else "可选技能    %d 选 %d"%[B.POOLS[st.role].size(),c.skills.size()],858,513,16,GOLD,false,true)
	for j in B.POOLS[st.role].size():
		var k:int=B.POOLS[st.role][j]
		var x:int=857+j%2*272
		var y:=524+int(j/2)*42
		var at:int=c.skills.find(k)
		if button("skill:"+str(k),Rect2(x,y,261,38),"",at>=0,hue): tip=B.skill_hint(k,c.level,st.mod_main)
		icon(pack.icon(4+k),Rect2(x+4,y+3,32,32))
		label(B.SKILLS[k],x+45,y+25,15)
		label(B.targeting(k),x+140,y+25,13,DIM)
		label("%ds"%B.CD[k],x+192,y+25,14,DIM)
		if at>=0: label(B.keys(st.role)[at],x+241,y+25,15,hue,true,true)

func draw_options() -> void:
	buttons.clear()
	var rows:Array=options[choosing]
	var total:=ceili(rows.size()/12.0)
	draw_rect(Rect2(0,0,1440,810),Color(0.01,0.04,0.07,0.8))
	var height:=160+57*mini(6,ceili(rows.size()/2.0))
	var top:=int((810-height)/2)
	panel(Rect2(338,top,764,height),PANEL,GOLD)
	label("选择装备",366,top+45,22,GOLD,false,true)
	label("仅改变外观",486,top+44,15,DIM)
	button("close",Rect2(994,top+17,82,38),"关闭")
	for i in range(page*12,mini(rows.size(),page*12+12)):
		var x:=364+(i%2)*359
		var y:=top+75+int((i%12)/2)*57
		var name:String=rows[i][1]
		var hot:=button("equip:"+str(i),Rect2(x,y,350,49),name.left(31),rows[i][0]==equipped[choosing],GOLD,15)
		if hot and name.length()>31: label(name,365,top+height-67,14,INK)
	if total==1: return
	if page>0: button("page:-1",Rect2(562,top+height-58,95,38),"上一页")
	label("%d / %d"%[page+1,total],720,top+height-32,16,DIM,true)
	if page+1<total: button("page:1",Rect2(782,top+height-58,95,38),"下一页")
