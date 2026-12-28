extends Node3D

const Moves=preload("moves.gd")
const Gear=preload("equipment.gd")
const WeaponMoves=preload("weapon_moves.gd")
const Akali=preload("akali_groups.gd")
const GRIP_KEYS=["","Dual","Heavy","Staff","Ashe"]
const HEROES={Gear.SHIELD:"Leona",Gear.DUAL:"Akali",Gear.STAFF:"Soraka",Gear.HEAVY:"Darius",Gear.BOW:"Ashe"}
const DARIUS=[
	["德莱厄斯   ·   战斧攻击",["Attack1","Attack2","Crit","Spell2"],["普攻一","普攻二","暴击","致残打击"]],
	["德莱厄斯   ·   技能",["Spell1Windup_Upper","Spell1","Spell3","Spell4"],["大杀四方 · 蓄力","大杀四方","无情铁手","断头台"]],
	["德莱厄斯   ·   待机与移动",["Idle1","Idle2","Run","Spell2_Idle","Spell2_Run"],["待机一","待机二","奔跑","强化待机","强化奔跑"]],
	["德莱厄斯   ·   引导与回城",["Channel_Wndup","Channel","Recall","Death"],["引导起手","持续引导","回城","死亡"]],
	["德莱厄斯   ·   表情",["Dance","Joke","Laugh","Taunt"],["舞蹈","玩笑","大笑","嘲讽"]]
]
const SORAKA=[
	["索拉卡   ·   技能",["Spell1","Spell2","Spell3","Spell4"],["流星坠落","星之灌注","星体结界","祈愿"]],
	["索拉卡   ·   攻击与移动",["Attack1","Attack2","Crit","Run","Death"],["普攻一","普攻二","暴击","奔跑","死亡"]],
	["索拉卡   ·   待机",["Idle1","Idle2","Idle3","Idle4"],["待机一","待机二","待机三","待机四"]],
	["索拉卡   ·   引导与回城",["Channel_Wndup","Channel","Recall"],["引导起手","持续引导","回城"]],
	["索拉卡   ·   表情",["Dance","Joke","Laugh","Taunt"],["舞蹈","玩笑","大笑","嘲讽"]]
]
const ASHE=[
	["艾希   ·   攻击",["Attack1","Attack2","Crit","Spell1_In","Spell1"],["普攻一","普攻二","暴击","技能一起手","射手的专注"]],
	["艾希   ·   技能",["Spell2","Spell3","Spell4","Channel_Wndup","Channel"],["万箭齐发","鹰击长空","魔法水晶箭","引导起手","持续引导"]],
	["艾希   ·   移动与待机",["Idle1","Idle2","Idle3","Run","Run2"],["待机一","待机二","待机三","奔跑一","奔跑二"]],
	["艾希   ·   待机与死亡",["Idle4","Idle5","Run3","Dance","Death"],["待机四","待机五","奔跑三","舞蹈","死亡"]],
	["艾希   ·   表情",["Laugh","Taunt","Joke","Taunt_Lissandra","Taunt_Sejuani"],["大笑","嘲讽","玩笑","彩蛋·丽桑卓","彩蛋·瑟庄妮"]]
]
const GRIP_LABELS=[[],["待机","行走","交叉斩","招架","受击"],["持斧","行走","重劈","架斧","受击"],["持杖","行走","施法","护身","受击"],["持弓","行走","拉弓","瞄准","收势"]]
var mode_picker:OptionButton
var pages:Array=[]
var selected_gear={}
const GOLD=Color("edca8b")
const PALE=Color("e1edf0")
const SOFT=Color("96b6c1")
const LABELS=["待机","行走","普攻","格挡","受击"]
const GROUPS=[
	["原版   ·   基础动作",Moves.NAMES,LABELS],
	["蕾欧娜   ·   攻击",["Attack1","Attack2","Attack3","Crit","Spell2_Attack"],["普攻一","普攻二","普攻三","暴击","持盾攻击"]],
	["蕾欧娜   ·   技能",["Spell1","Spell2","Spell3","Spell4"],["盾击","举盾","突进","大招"]],
	["蕾欧娜   ·   移动与防御",["Run","Spell2_Run","Spell2_Idle","Death"],["奔跑","持盾奔跑","持盾待机","死亡"]],
	["蕾欧娜   ·   待机与引导",["Idle1","Idle2","Idle3","Channel_Wndup","Channel"],["待机一","待机二","待机三","引导起手","持续引导"]],
	["蕾欧娜   ·   表情",["Dance","Joke","Laugh","Taunt"],["舞蹈","玩笑","大笑","嘲讽"]]
]
var group_index:=0
var group_picker:OptionButton
var loop_clip:=false
var player:AnimationPlayer
const Himbo=preload("himbo.gd")
var model:PackedScene
var male=false
var body_buttons=[]
var fighter:Node3D
var camera:Camera3D
var ui:Control
var font=SystemFont.new()
var time=0.
var duration=1.
var which=0
var playing=true
var speed=1.
var rest_time=0.
var clock:Label
var stage_label:Label
var pause_button:Button
var speed_button:Button
var marker:ColorRect
var slide:HSlider
var buttons=[]
const FINISHES=[
	["原色","ffffff","ffffff","ffffff","273e58"],
	["青钢","627fa0","eeb461","8d5747","1a3046"],
	["绯红","a34442","fec579","693838","4e1830"],
	["墨绿","437f77","f1cd86","8c5535","14302f"]
]
var finishes=[]
var equipment=preload("equipment.gd").new()
var outfits=preload("outfits.gd").new()
var armor_picker:OptionButton
var skin_picker:OptionButton
var scales_picker:OptionButton
var use_f7=false
var scale_style=0
var face_by_body={}
var skirt_toggle:Button
var selectors={}
var group_hint:Label
var compare:Button
var plain=false
var selected_finish=1
var yaw=3.6
var pitch=.18
var zoom=2.73
var focus=.81
var jump_height:=0.
var selected_clip:=""

func _ready()->void:
	font.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	var layer=CanvasLayer.new()
	add_child(layer)
	ui=Control.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.theme=Theme.new()
	ui.theme.default_font=font
	var path=ProjectSettings.globalize_path("res://../../.local/motion/warrior.scn").simplify_path()
	if not FileAccess.file_exists(path):
		label_at("缺少本地动作资源，请先运行 Build-Motion.ps1",350,340,800,90,26,GOLD)
		return
	model=ResourceLoader.load(path,"PackedScene") as PackedScene
	if not model:
		label_at("动作资源加载失败，请重新运行 Build-Motion.ps1",350,340,800,90,26,GOLD)
		return
	fighter=model.instantiate()
	add_child(fighter)
	fighter.position.y=.012
	player=fighter.get_node("AnimationPlayer")
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	attach_heroes()
	stage()
	interface()
	var args=OS.get_cmdline_user_args()
	if "--darius" in args and player.has_animation_library("Darius") and not mode_picker.is_item_disabled(Gear.HEAVY):
		change_mode(Gear.HEAVY)
		if body_buttons and FileAccess.file_exists(ProjectSettings.globalize_path("res://../../.local/motion/darius_m.res").simplify_path()):switch_body(true)
	elif "--soraka" in args and player.has_animation_library("Soraka") and not mode_picker.is_item_disabled(Gear.STAFF):
		change_mode(Gear.STAFF)
	elif "--akali" in args and player.has_animation_library("Akali") and not mode_picker.is_item_disabled(Gear.DUAL):
		change_mode(Gear.DUAL)
	elif "--ashe" in args and player.has_animation_library("Ashe") and not mode_picker.is_item_disabled(Gear.BOW):
		change_mode(Gear.BOW)
	else:
		change_mode(Gear.SHIELD,1 if "--leona" in args and player.has_animation_library("Leona") else 0)
	if ("--faces" in args or "--body" in args or "--armor" in args) and selectors.has("head") and equipment.choices.head[0].has("face"):
		if selectors.has("shield"):change_gear(0,"shield")
		for i in equipment.choices.head.size():
			if equipment.choices.head[i].name=="Lyssa":
				change_gear(i,"head")
				break
		scrub(.3)
		if "--armor" in args and armor_picker:
			for i in outfits.sets.size():
				if outfits.sets[i].name=="PlateMail_A_2":
					change_armor(i+1)
					break
			zoom=2.4
			focus=.807
			pitch=.055
			yaw=3.44
			frame()
		elif "--body" in args and outfits.body_material:
			change_armor(outfits.sets.size()+1)
			zoom=2.35
			focus=.815
			pitch=.055
			yaw=3.4
			frame()
		else:portrait()

func attach_heroes()->void:
	attach_library("Leona",GROUPS.slice(1))
	attach_library("Akali",Akali.PAGES)
	attach_library("Soraka",SORAKA)
	attach_library("Darius",DARIUS)
	attach_library("Ashe",ASHE)

func attach_library(hero:String,groups:Array)->bool:
	var file=hero.to_lower()+("_m.res" if male else ".res")
	var path=ProjectSettings.globalize_path("res://../../.local/motion/"+file).simplify_path()
	if not FileAccess.file_exists(path):return false
	var lib=load(path) as AnimationLibrary
	if not lib:return false
	for page in groups:
		for k in page[1]:
			if not lib.has_animation(k):return false
	return player.add_animation_library(hero,lib)==OK

func change_mode(kind:int,start:=-1)->void:
	if mode_picker.is_item_disabled(kind):return
	# Independent equipment selections per grip. The left wrist socket carries
	# a shield, a second blade, or no item depending on the active stance.
	if equipment.mode!=kind:
		for slot in ["weapon","shield"]:
			if selectors.has(slot):selected_gear[str(equipment.mode)+slot]=selectors[slot].selected
		equipment.configure(kind)
		for slot in ["weapon","shield"]:
			if not selectors.has(slot):continue
			var picker:OptionButton=selectors[slot]
			picker.clear()
			var preset=0
			for row in equipment.choices[slot]:
				picker.add_item(equipment.display_name(row,slot))
				if row.get("name","")==Gear.PRESETS[kind].get(slot,""):preset=picker.item_count-1
			picker.visible=slot=="weapon" or kind in [Gear.DUAL,Gear.SHIELD]
			change_gear(selected_gear.get(str(kind)+slot,preset),slot)
	mode_picker.select(kind)
	prepare_pages()
	if start<0:start=1 if pages.size()>1 and equipment.mode!=Gear.BOW else 0
	set_group(start)

func prepare_pages()->void:
	var kind=equipment.mode
	pages=[GROUPS[0]]
	if kind==Gear.BOW:
		if player.has_animation_library("Ashe"):pages=ASHE
	elif kind==Gear.SHIELD:
		if player.has_animation_library("Leona"):pages=GROUPS
	else:
		if not player.has_animation_library(GRIP_KEYS[kind]):
			player.add_animation_library(GRIP_KEYS[kind],WeaponMoves.new().library(equipment.rig,kind))
		pages=[[Gear.MODES[kind]+"   ·   基础动作",Moves.NAMES,GRIP_LABELS[kind]]]
		if kind==Gear.DUAL and player.has_animation_library("Akali"):pages.append_array(Akali.PAGES)
		if kind==Gear.STAFF and player.has_animation_library("Soraka"):pages.append_array(SORAKA)
		if kind==Gear.HEAVY and player.has_animation_library("Darius"):pages.append_array(DARIUS)
	group_picker.clear()
	for row in pages:group_picker.add_item(row[0])
	group_picker.disabled=pages.size()==1
	group_hint.text="数字键选动作" if group_picker.disabled else "Q / E  切换组    ·    数字键选动作"
	if selectors.has("head") and selectors.has("shield"):
		selectors.head.position.y=267 if selectors.shield.visible else 217
		if selectors.has("helmet"):selectors.helmet.position.y=selectors.head.position.y+50

func set_group(index:int)->void:
	if index<0 or index>=pages.size():return
	player.stop()
	fighter.get_node("Skeleton3D").reset_bone_poses()
	group_index=index
	if group_picker:group_picker.select(index)
	home()
	choose(0)

func stage()->void:
	var backdrop=CanvasLayer.new()
	backdrop.layer=-1
	add_child(backdrop)
	var sky=ColorRect.new()
	sky.mouse_filter=Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.material=ShaderMaterial.new()
	sky.material.shader=preload("background.gdshader")
	var world=WorldEnvironment.new()
	var env=Environment.new()
	env.background_mode=Environment.BG_CANVAS
	env.background_canvas_max_layer=-1
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("e1e6f5")
	env.ambient_light_energy=.207
	env.tonemap_exposure=.82
	var reflection=Sky.new()
	var studio=ShaderMaterial.new()
	studio.shader=preload("studio_sky.gdshader")
	reflection.sky_material=studio
	env.sky=reflection
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	get_viewport().msaa_3d=Viewport.MSAA_4X
	env.tonemap_mode=Environment.TONE_MAPPER_ACES
	env.ssao_enabled=true
	env.ssao_radius=.056
	env.ssao_intensity=1.05
	world.environment=env
	add_child(world)
	# Only the key casts shadows. The two rims separate the silhouette
	# without projecting the weapon's shadow across the character again.
	for row in [[Vector3(-4.4,4.6,-5),"fff2e7",1.19,true],
			[Vector3(4,1,-3),"c7dbff",.238,false],
			[Vector3(4,3,5),"a5dcff",.87,false],
			[Vector3(-2,1,4),"ffd4ad",.52,false]]:
		var lamp=DirectionalLight3D.new()
		add_child(lamp)
		lamp.look_at(-row[0])
		lamp.light_color=Color(row[1])
		lamp.light_energy=row[2]
		lamp.shadow_enabled=row[3]
		if lamp.shadow_enabled:
			# Wide angular shadows stipple at portrait scale in this renderer.
			lamp.shadow_opacity=.61
			lamp.shadow_blur=1.12
		lamp.shadow_bias=.07
		lamp.shadow_normal_bias=1.7
		lamp.directional_shadow_max_distance=11
		lamp.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	for row in [[1.12,-.055,.074,"17242b"],[1.102,-.022,.011,"bc9254"],[1.10,-.009,.018,"16212c"],[.946,.0004,.0006,"a18051"],[.939,.001,.0005,"20303b"]]:
		var obj=MeshInstance3D.new()
		var mesh=CylinderMesh.new()
		mesh.top_radius=row[0]
		mesh.bottom_radius=row[0]
		mesh.height=row[2]
		mesh.radial_segments=128
		var mat=StandardMaterial3D.new()
		mat.albedo_color=Color(row[3])
		mat.metallic_specular=.07
		mat.roughness=.88
		mesh.material=mat
		obj.mesh=mesh
		obj.position.y=row[1]
		add_child(obj)
	camera=Camera3D.new()
	camera.far=12.
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	add_child(camera)
	frame()

func frame()->void:
	# Frame the whole arc once per clip so the camera stays still during jumps.
	var extra=jump_height*smoothstep(1.4,3.,zoom)
	var bottom=.17*extra if selected_clip=="Darius/Spell4" else 0.
	var centre=Vector3(0,focus+(extra-bottom)*.5,0)
	camera.position=centre+Basis(Vector3.UP,yaw)*Vector3(0,sin(pitch),cos(pitch))*5.
	camera.look_at(centre)
	camera.size=zoom+extra+bottom

func place(c:Control,x:float,y:float,w:float,h:float)->void:
	ui.add_child(c)
	c.position=Vector2(x,y)
	c.size=Vector2(w,h)

func label_at(caption:String,x:float,y:float,w:float,h:float,px:int,col:Color)->Label:
	var l=Label.new()
	l.text=caption
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",col)
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	place(l,x,y,w,h)
	return l

func style(fill:Color,border:Color)->StyleBoxFlat:
	var st=StyleBoxFlat.new()
	st.bg_color=fill
	st.set_corner_radius_all(5)
	st.border_color=border
	st.set_border_width_all(1)
	return st

func button(text:String,x:int,y:int,w:int,callback:Callable)->Button:
	var b=Button.new()
	b.text=text
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_stylebox_override("normal",style(Color("10212b"),Color("2b414b")))
	b.add_theme_stylebox_override("hover",style(Color("213b46"),GOLD))
	b.add_theme_stylebox_override("pressed",style(Color("443826"),GOLD))
	b.pressed.connect(callback)
	place(b,x,y,w,46)
	return b

func interface()->void:
	label_at("D 2 0     /     M O T I O N",65,24,315,32,14,GOLD)
	mode_picker=make_picker(65,64,282)
	group_picker=make_picker(65,114,282)
	group_picker.item_selected.connect(set_group)
	group_picker.tooltip_text="动作组    Q / E 切换"
	equipment.preview_hair_enabled=true
	var has_gear=equipment.setup(fighter.get_node("Skeleton3D"))
	for kind in Gear.MODES.size():
		var title="战斧（单双手）" if kind==Gear.HEAVY and player.has_animation_library("Darius") else Gear.MODES[kind]
		if kind==Gear.BOW and player.has_animation_library("Ashe"):title="长弓（艾希）"
		mode_picker.add_item("持武   ·   "+title)
		var unavailable=kind!=Gear.SHIELD and equipment.options(kind).is_empty()
		if kind==Gear.BOW:unavailable=unavailable or not player.has_animation_library("Ashe")
		mode_picker.set_item_disabled(kind,unavailable)
	mode_picker.item_selected.connect(change_mode)
	if has_gear:
		if not equipment.choices.head.is_empty():add_picker("head",267)
		if equipment.choices.helmet.size()>1:add_picker("helmet",317)
		if equipment.choices.shield.size()>1 or not equipment.options(Gear.DUAL).is_empty():add_picker("shield",217)
		if not equipment.choices.weapon.is_empty():add_picker("weapon",167)
	else:
		label_at("人类战士   ·   剑盾",65,157,280,37,18,SOFT)
	for i in 5:
		buttons.append(button("0%d       %s       "%[i+1,LABELS[i]],65,378+53*i,195,choose.bind(i)))
	group_hint=label_at("",66,647,320,32,15,SOFT)
	group_hint.add_theme_constant_override("outline_size",4)
	if FileAccess.file_exists(ProjectSettings.globalize_path(Himbo.PATH).simplify_path()) and has_gear and selectors.has("head"):
		body_buttons=[button("女性",1164,52,94,switch_body.bind(false)),button("男性",1270,52,94,switch_body.bind(true))]
		body_buttons[0].add_theme_color_override("font_color",GOLD)
	else:
		label_at("B C B     /     8 2   骨骼",1164,64,264,30,15,GOLD)
	label_at("左键旋转   /   右键平移   /   滚轮缩放   /   R 复位   /   Tab 隐藏界面",660,748,620,31,14,SOFT).add_theme_constant_override("outline_size",4)
	if selectors.has("head"):
		skin_picker=make_picker(1164,114,232)
		skin_picker.add_item("脸部   ·   原配贴图")
		if equipment.overlays.has("f7"):skin_picker.add_item("脸部   ·   半精灵 F7")
		skin_picker.item_selected.connect(func(i):set_complexion(i==1,scale_style))
		scales_picker=make_picker(1164,169,232)
		scales_picker.add_item("龙鳞   ·   无")
		if equipment.overlays.has("dragon"):
			for title in ["星屑","冠冕","翼纹","弧月"]:scales_picker.add_item("龙鳞   ·   "+title)
		scales_picker.item_selected.connect(func(i):set_complexion(use_f7,i))
		set_complexion(false,0)
	outfits.preview_sets=true
	if outfits.setup(fighter.get_node("Skeleton3D")):
		armor_picker=make_picker(1164,224,232)
		populate_armor()
		armor_picker.item_selected.connect(change_armor)
		armor_picker.tooltip_text="选择护甲"
		skirt_toggle=button("显示裙甲",1164,630,150,toggle_skirt)
		skirt_toggle.visible=false
	else:
		label_at("ElfPally    /    护甲染色",1164,237,246,30,16,GOLD)
	for i in FINISHES.size():
		finishes.append(button(FINISHES[i][0],1164+106*(i%2),279+56*(i/2),94,apply_finish.bind(i)))
	compare=button("素模",1164,403,94,toggle_material)
	compare.tooltip_text="M  切换护甲材质"
	button("特写",1270,403,94,detail)
	if equipment.choices.head.any(func(row):return row.has("face")):
		button("面部特写   F",1164,581,200,portrait)
	apply_finish(selected_finish)
	stage_label=label_at("",1164,482,262,45,23,GOLD)
	clock=label_at("",1164,534,260,38,21,PALE)
	button("重播",65,701,92,replay)
	pause_button=button("暂停",170,701,92,toggle)
	pause_button.tooltip_text="空格键"
	slide=HSlider.new()
	slide.step=.001
	slide.focus_mode=Control.FOCUS_NONE
	slide.add_theme_stylebox_override("slider",style(Color("263d46"),Color("324451")))
	slide.add_theme_stylebox_override("grabber_area",style(GOLD,GOLD))
	place(slide,301,703,825,42)
	slide.value_changed.connect(scrub)
	marker=ColorRect.new()
	marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	marker.color=GOLD
	place(marker,301+8+809*Moves.B.DAMAGE_POINT/Moves.B.ATTACK_DURATION,697,2,14)
	speed_button=button("1.0 ×",1164,701,93,change_speed)
	button("复位",1270,701,94,home)
	label_at("空格 暂停    /    ←  → 单帧",301,748,320,31,14,SOFT).add_theme_constant_override("outline_size",4)

func switch_body(to_male:bool)->void:
	if male==to_male or not armor_picker:return
	var next=model.instantiate()
	var gear=preload("equipment.gd").new()
	gear.preview_hair_enabled=true
	var wardrobe=preload("outfits.gd").new()
	wardrobe.preview_sets=true
	var skeleton=next.get_node("Skeleton3D")
	if to_male and not Himbo.prepare(next,gear):
		next.free()
		stage_label.text="男性模型加载失败"
		return
	if not gear.setup(skeleton) or not wardrobe.setup(skeleton) or gear.choices.head.is_empty():
		next.free()
		stage_label.text="缺少适配装备"
		return
	var target=1 if to_male else 0
	if outfits.selected:
		var key=outfits.sets[outfits.selected-1].name
		for j in wardrobe.sets.size():
			if wardrobe.sets[j].name==key:target=j+1
	if not wardrobe.equip(target):
		next.free()
		stage_label.text="护甲加载失败"
		return
	var was_playing=playing
	var old_time=time
	face_by_body[male]=equipment.choices.head[selectors.head.selected].name
	var old_helmet=equipment.choices.helmet[selectors.helmet.selected].get("name","") if selectors.has("helmet") else ""
	var previous=fighter
	gear.configure(equipment.mode)
	male=to_male
	equipment=gear
	outfits=wardrobe
	fighter=next
	fighter.position.y=.012
	player=fighter.get_node("AnimationPlayer")
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	attach_heroes()
	prepare_pages()
	if group_index>=pages.size():
		group_index=0
		which=0
		old_time=0.
	add_child(fighter)
	previous.free()
	for slot in selectors:
		var picker=selectors[slot]
		var pick=picker.selected
		picker.clear()
		if slot in ["head","helmet"]:pick=0
		for row in equipment.choices[slot]:
			picker.add_item(equipment.display_name(row,slot))
			if slot=="head" and row.name==face_by_body.get(male,""):pick=picker.item_count-1
			if slot=="helmet" and row.get("name","")==old_helmet:pick=picker.item_count-1
		change_gear(clampi(pick,0,picker.item_count-1),slot)
	populate_armor()
	armor_picker.select(target-int(male))
	armor_picker.tooltip_text=armor_picker.get_item_text(armor_picker.selected)
	skirt_toggle.visible=false
	for j in body_buttons.size():body_buttons[j].add_theme_color_override("font_color",GOLD if int(male)==j else PALE)
	update_materials()
	choose(which)
	show_time(minf(old_time,duration))
	if not was_playing:toggle()
	focus+=.09 if male else -.09
	frame()

const ARMOR_NAMES={
	"Bandit":"匪徒甲","Breastplate":"胸甲","ChainMail":"锁子甲","ChainShirt":"链衫",
	"DrowLeather":"卓尔皮甲","Elven_ChainShirt":"精灵链衫","HalfPlate":"半身板甲",
	"Hide":"兽皮甲","Leather":"皮甲","Magic_Monk":"秘法武僧服","Monk":"武僧服",
	"Padded":"衬甲","PlateMail":"板甲","Platemail":"板甲","RingMail":"环甲",
	"Robe":"长袍","Scalemail":"鳞甲","Splint":"条板甲","StuddedLeather":"镶钉皮甲"
}

func armor_name(key:String)->String:
	if equipment.ELEMENTS.has(key):return equipment.ELEMENTS[key]
	for prefix in ARMOR_NAMES:
		if key==prefix or key.begins_with(prefix+"_"):
			return ARMOR_NAMES[prefix]+key.trim_prefix(prefix).replace("_"," ")
	return key.replace("_"," ")

func populate_armor()->void:
	armor_picker.clear()
	if not male:armor_picker.add_item("护甲   ·   ElfPally")
	for row in outfits.sets:
		var prefix="替代材质 · " if row.get("preview",false) else "护甲   ·   "
		armor_picker.add_item(prefix+armor_name(row.name))
		armor_picker.set_item_tooltip(armor_picker.item_count-1,row.name)
	if outfits.body_material:armor_picker.add_item("基础内衣   ·   4K 皮肤")

func change_armor(index:int)->void:
	var selected=index+int(male)
	if outfits.equip(selected):
		armor_picker.select(index)
		armor_picker.tooltip_text=armor_picker.get_item_text(index)
		armor_picker.tooltip_text+="\n[ / ] 切换护甲"
		skirt_toggle.visible=outfits.fabrics.any(func(pair):return pair[2])
		skirt_toggle.text="隐藏裙甲" if outfits.show_skirt else "显示裙甲"
		# A matching helmet replaces only the hood, never the selected face.
		if outfits.base_layer and selectors.has("helmet"):change_gear(0,"helmet")
		elif selected>0 and selectors.has("helmet"):
			var key=outfits.sets[selected-1].name
			if equipment.ELEMENTS.has(key):
				for j in equipment.choices.helmet.size():
					if equipment.choices.helmet[j].get("name")==key:
						if selectors.helmet.selected!=j:change_gear(j,"helmet")
						break
	else:
		armor_picker.select(outfits.sets.size()+1 if outfits.base_layer else outfits.selected-int(male))
		armor_picker.tooltip_text="加载失败，已保留原来的护甲"

func toggle_skirt()->void:
	outfits.toggle_skirt(not outfits.show_skirt)
	skirt_toggle.text="隐藏裙甲" if outfits.show_skirt else "显示裙甲"

func make_picker(x:int,y:int,width:int)->OptionButton:
	var picker=OptionButton.new()
	picker.fit_to_longest_item=false
	picker.clip_text=true
	picker.focus_mode=Control.FOCUS_NONE
	picker.get_popup().max_size=Vector2i(560,480)
	picker.add_theme_font_size_override("font_size",16)
	for state in ["normal","hover","pressed","disabled"]:
		var background=style(Color("10212b"),Color("38515c")) if state in ["normal","disabled"] else style(Color("213b46"),GOLD)
		background.content_margin_left=12
		background.content_margin_right=10
		picker.add_theme_stylebox_override(state,background)
	place(picker,x,y,width,41)
	return picker

func add_picker(slot:String,y:int)->void:
	var picker=make_picker(65,y,282)
	var selected=0
	for row in equipment.choices[slot]:
		picker.add_item(equipment.caption(row))
		if row.get("name")==equipment.DEFAULTS[slot]:selected=picker.item_count-1
	selectors[slot]=picker
	picker.item_selected.connect(change_gear.bind(slot))
	change_gear(selected,slot)

func change_gear(index:int,slot:String)->void:
	var picker:OptionButton=selectors[slot]
	if not equipment.equip(slot,index):
		picker.select(picker.get_meta("last",0))
		picker.tooltip_text="加载失败，请重新导入装备"
		return
	picker.select(index)
	picker.set_meta("last",index)
	picker.tooltip_text=picker.get_item_text(index)
	# The arrow is carried by the bow's string controller; re-fit it whenever
	# the bow appearance changes. Only the equipment mesh changes.
	if slot=="weapon" and equipment.mode==Gear.BOW and not equipment.arrows.is_empty():
		equipment.equip("arrow",0)
		# While paused there may be no further seek after replacing the bow.
		if selected_clip.begins_with("Ashe/") and player.has_animation(selected_clip):
			equipment.active.weapon.get_node("BowString").pose_at(player.get_animation(selected_clip),time)
	if slot=="head" and skin_picker:set_complexion(use_f7,scale_style)

func set_complexion(f7:bool,pattern:int)->void:
	var row=equipment.choices.head[selectors.head.selected]
	var face=row.has("face")
	var can_f7=row.get("family")=="Hearts" and equipment.overlays.has("f7")
	skin_picker.disabled=not can_f7
	scales_picker.disabled=not face or not equipment.overlays.has("dragon")
	skin_picker.tooltip_text="切换面部贴图" if can_f7 else "半精灵 F7 适用于 Hearts 女脸"
	scales_picker.tooltip_text="选择脸部龙鳞纹样" if face else "先选择脸型"
	if face:
		var material=equipment.active.head.mesh.surface_get_material(0)
		if Gear.Faces.apply_skin(equipment,material,row,f7 and can_f7,pattern):
			if can_f7:use_f7=f7
			scale_style=pattern
		else:
			skin_picker.tooltip_text="贴图加载失败，请检查素材目录"
	skin_picker.select(int(use_f7 and can_f7))
	scales_picker.select(scale_style if face else 0)

func apply_finish(index:int)->void:
	selected_finish=index
	plain=false
	update_materials()

func toggle_material()->void:
	plain=not plain
	update_materials()

func update_materials()->void:
	var colors=FINISHES[selected_finish]
	if selected_finish:
		outfits.tint(Color(colors[1]),Color(colors[2]),Color(colors[3]),plain)
	else:
		outfits.tint(Color.WHITE,Color.WHITE,Color.WHITE,plain)
	equipment.tint(Color(colors[1]) if selected_finish else Color("939aa1"),Color(colors[2]))
	for part in ["ElfPally","ElfPallyArms","ElfPallyLegs"]:
		var mat:ShaderMaterial=fighter.get_node("Skeleton3D/"+part).material_override
		mat.set_shader_parameter("preview_untextured",plain)
		mat.set_shader_parameter("dye_amount",0. if selected_finish==0 else 1.)
		mat.set_shader_parameter("steel",Color(colors[1]))
		mat.set_shader_parameter("accent",Color(colors[2]))
		mat.set_shader_parameter("leather",Color(colors[3]))
	fighter.get_node("Skeleton3D/hood").material_override.set_shader_parameter("fabric",Color(colors[4]))
	if outfits.body_material:
		outfits.body_material.set_shader_parameter("fabric",Color(colors[4]))
		outfits.body_material.set_shader_parameter("trim",Color(colors[2]) if selected_finish else Color("bc9254"))
	for i in finishes.size():
		var active=(i==selected_finish and not plain)
		finishes[i].add_theme_color_override("font_color",GOLD if active else PALE)
		finishes[i].add_theme_stylebox_override("normal",style(Color("332d23"),Color("ad8c58")) if active else style(Color("10212b"),Color("2b414b")))
	compare.text="恢复贴图" if plain else "素模"

func portrait()->void:
	yaw=3.30
	pitch=.054
	zoom=.435
	focus=1.745 if male else 1.655
	frame()

func detail()->void:
	yaw=3.41
	pitch=.106
	zoom=1.31
	focus=1.405 if male else 1.315
	frame()

func choose(index:int)->void:
	var row=pages[group_index]
	if index<0 or index>=row[1].size():return
	group_picker.select(group_index)
	which=index
	for i in buttons.size():
		buttons[i].visible=i<row[1].size()
		if not buttons[i].visible:continue
		buttons[i].text="0%d       %s       "%[i+1,row[2][i]]
		buttons[i].tooltip_text=row[1][i]
		buttons[i].add_theme_color_override("font_color",GOLD if i==which else PALE)
		buttons[i].add_theme_stylebox_override("normal",style(Color("332d23"),Color("ad8c58")) if i==which else style(Color("10212b"),Color("2b414b")))
	var library=GRIP_KEYS[equipment.mode]
	if group_index:library=HEROES[equipment.mode]
	var key=(library+"/" if library!="" else "")+row[1][which]
	selected_clip=key
	if equipment.axe_grip:equipment.axe_grip.transform=Transform3D.IDENTITY
	player.play(key)
	var anim=player.get_animation(key)
	duration=anim.length
	loop_clip=anim.loop_mode!=Animation.LOOP_NONE
	# The fourth staff idle raises the finial well above the head.
	jump_height=.43 if key=="Soraka/Idle4" else 0.
	if library in ["Akali","Soraka","Darius","Ashe"]:
		var root_track=anim.find_track("Skeleton3D:Root_M",Animation.TYPE_POSITION_3D)
		if root_track>=0:
			for i in anim.track_get_key_count(root_track):
				var point:Vector3=anim.track_get_key_value(root_track,i)
				jump_height=maxf(jump_height,point.y-(1.29 if male else 1.2))
	frame()
	slide.set_block_signals(true)
	slide.max_value=duration
	slide.set_block_signals(false)
	marker.visible=group_index==0 and which==2 and equipment.mode!=Gear.BOW
	replay()

func replay()->void:
	playing=true
	rest_time=0.
	pause_button.text="暂停"
	show_time(0.)

func toggle()->void:
	playing=not playing
	pause_button.text="暂停" if playing else "继续"

func scrub(t:float)->void:
	if playing: toggle()
	rest_time=0.
	show_time(clampf(t,0.,duration))

func show_time(t:float)->void:
	time=t
	player.seek(time,true)
	# Keep the final fall centred on the small display platform.
	var shift=0.
	if selected_clip=="Akali/Death":shift=.85*smoothstep(.55,2.,t)
	elif selected_clip=="Soraka/Death":shift=.56*smoothstep(1.15,1.8,t)
	elif selected_clip=="Darius/Death":shift=-1.98*smoothstep(.05,.62,t)
	elif selected_clip=="Ashe/Death":shift=-1.37*smoothstep(.02,1.26,t)
	fighter.position=Vector3(0,.012,shift)
	if equipment.mode==Gear.BOW and equipment.active.has("weapon"):
		var string_node=equipment.active.weapon.get_node_or_null("BowString")
		if string_node:string_node.pose_at(player.get_animation(selected_clip),time)
	slide.set_value_no_signal(time)
	clock.text="%.3f   /   %.2f s"%[time,duration]
	stage_label.text=pages[group_index][2][which]
	if group_index==0 and which==2 and equipment.mode!=Gear.BOW:
		stage_label.text="前摇" if time<Moves.B.DAMAGE_POINT else "后摇"
		if absf(time-Moves.B.DAMAGE_POINT)<.009: stage_label.text="命中时点"
		if stage_label.text=="命中时点": stage_label.text+="   ·   %.2f s"%Moves.B.DAMAGE_POINT

func change_speed()->void:
	speed=.5 if speed==1. else (.25 if speed==.5 else 1.)
	speed_button.text="%.2f ×"%speed

func home()->void:
	yaw=3.76 if group_index else 3.6
	pitch=.12 if group_index else .18
	var overhead=group_index in [1,2,5]
	zoom=3.62 if overhead else 3.22
	focus=1.22 if overhead else 1.03
	if group_index==0:
		zoom=2.73
		focus=.81
	if equipment.mode==Gear.BOW:
		yaw=2.06
		pitch=.12
		zoom=3.62
		focus=1.22
	if equipment.mode==Gear.DUAL and group_index>0:
		yaw=3.43
		zoom=3.08
		focus=.94
	elif equipment.mode==Gear.HEAVY:
		yaw=2.53 if group_index else 4.
		zoom=3.62 if group_index else 3.32
		focus=1.22 if group_index else 1.09
	elif equipment.mode==Gear.STAFF:
		yaw=3.95 if group_index==4 else 2.65
		zoom=3.65 if group_index in [1,4] else 3.15
		focus=1.26 if group_index in [1,4] else .98
	if male:focus+=.09
	frame()

func _process(dt:float)->void:
	if playing and player:
		if rest_time>0.:
			rest_time=maxf(0.,rest_time-dt)
			return
		var next=time+dt*speed
		if not loop_clip and next>=duration:
			if time<duration:
				show_time(duration)
				rest_time=.8 if player.current_animation.ends_with("/Death") else .38
			else:show_time(0.)
		else:
			show_time(fmod(next,duration))

func _unhandled_input(e:InputEvent)->void:
	if not player:return
	if e is InputEventMouseMotion:
		if e.button_mask&MOUSE_BUTTON_MASK_LEFT:
			yaw-=e.relative.x*.008
			pitch=clampf(pitch+e.relative.y*.006,-.12,1.22)
		elif e.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			focus=clampf(focus+e.relative.y*zoom/810,.15,1.78)
		frame()
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:
			var old=zoom
			zoom=clampf(zoom*(.9 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.11),.38,4.8)
			focus=clampf(focus+(old-zoom)*(.5-e.position.y/810.),.15,1.78)
			frame()
	elif e is InputEventKey and e.pressed:
		if e.keycode in [KEY_LEFT,KEY_RIGHT]:
			scrub(time+(1. if e.keycode==KEY_RIGHT else -1.)/60.)
		elif not e.echo:
			if armor_picker and e.keycode in [KEY_BRACKETLEFT,KEY_BRACKETRIGHT]:
				change_armor(posmod(armor_picker.selected+(1 if e.keycode==KEY_BRACKETRIGHT else -1),armor_picker.item_count))
			if e.keycode in [KEY_Q,KEY_E] and pages.size()>1:
				set_group(posmod(group_index+(1 if e.keycode==KEY_E else -1),pages.size()))
			if e.keycode>=KEY_1 and e.keycode<=KEY_5: choose(e.keycode-KEY_1)
			if e.keycode==KEY_SPACE: toggle()
			if e.keycode==KEY_M: toggle_material()
			if e.keycode==KEY_F and selectors.has("head") and equipment.choices.head[0].has("face"): portrait()
			if e.keycode==KEY_R: home()
			if e.keycode==KEY_TAB: ui.visible=not ui.visible
