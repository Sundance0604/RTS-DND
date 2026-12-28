extends Node3D

const Knight = preload("knight.gd")
var hero := Knight.new()
var camera:Camera3D
var yaw := -.23
var elevation := .12
var focus := 96.0
var zoom := 285.0
var elapsed := 0.0
var action := 0
var paused := false
var spinning := false
var dragging := false
var ui:Control

func _ready() -> void:
	stage()
	hero.build(self)
	hero.pose(action,0)
	frame()
	interface()

func stage() -> void:
	var bg := CanvasLayer.new()
	bg.layer = -1
	add_child(bg)
	var sky := ColorRect.new()
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := ShaderMaterial.new()
	shader.shader = preload("backdrop.gdshader")
	sky.material = shader
	bg.add_child(sky)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d6e4ff")
	env.ambient_light_energy = .48
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = true
	env.ssao_radius = 5.5
	env.ssao_intensity = 2.1
	world.environment = env
	add_child(world)
	light(Vector3(-4,7,4),Color("ffe0ba"),1.42,true)
	light(Vector3(4,2,3),Color("aacffe"),.68)
	light(Vector3(3,3,-5),Color("99eaff"),2.32)
	light(Vector3(-2,2,-5),Color("ffbf7b"),1.3)
	disc(111,5,-6,Color("101a22"),.32)
	disc(109,1,-3.45,Color("b08745"),.72)
	disc(108,3,-1.65,Color("15232a"),.38)
	disc(98,.15,-.14,Color("806942"),.52)
	disc(97,.1,-.04,Color("263640"),.31)
	camera=Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 1500
	camera.near = 1
	add_child(camera)

func disc(r:float,h:float,y:float,color:Color,metal:float) -> void:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius=r
	mesh.bottom_radius=r+.24
	mesh.height=h
	mesh.radial_segments=128
	var mat := StandardMaterial3D.new()
	mat.albedo_color=color
	mat.metallic=metal
	mat.roughness=.92
	mat.metallic_specular=.06
	mesh.material=mat
	node.mesh=mesh
	node.position.y=y
	add_child(node)

func light(at:Vector3,tint:Color,energy:float,shadow:=false) -> void:
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at(-at)
	sun.light_color=tint
	sun.light_energy=energy
	sun.shadow_enabled=shadow
	sun.directional_shadow_max_distance=1000
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL

func frame() -> void:
	var target := Vector3(0,focus,0)
	camera.position=target+Basis(Vector3.UP,yaw)*Vector3(0,sin(elevation),cos(elevation))*520
	camera.look_at(target)
	camera.size=zoom

func _process(dt:float) -> void:
	if not paused:
		elapsed+=dt
		hero.pose(action,elapsed)
	if spinning:
		yaw+=dt*.52
		frame()

func _unhandled_input(event:InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT or event.button_index==MOUSE_BUTTON_RIGHT:
			dragging=event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var old := zoom
			zoom=clampf(zoom*(.87 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),60,390)
			focus=clampf(focus+(old-zoom)*(.5-event.position.y/810.),10,195)
			frame()
	elif event is InputEventMouseMotion and dragging:
		if event.button_mask==0:
			dragging=false
			return
		yaw-=event.relative.x*.008
		if event.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			focus=clampf(focus+event.relative.y*zoom/810,10,195)
		else:
			elevation=clampf(elevation+event.relative.y*.006,-.15,1.31)
		frame()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_SPACE: toggle_pause()
		if event.keycode==KEY_R: home()
		if event.keycode==KEY_TAB: ui.visible=not ui.visible






const GOLD := Color("e7c186")
const IVORY := Color("e7ebec")
const QUIET := Color("97afb7")
const RULE := Color("32474f")
const PANEL := Color("101e26")
const LABELS = ["铠甲","镶边","皮革","织物","晶石"]
const PARAMS = ["steel","edging","leather","cloth","stone"]
const PALETTES = [
	["536a80","d39b49","66382a","106173","45e3f9"],
	["342e3d","daac63","603127","8c2134","ff835e"],
	["7d8989","ddc482","563323","235843","b3f281"],
	["353d55","b1bed5","372939","43367a","c396ff"]
]
const PRESETS = [
	[1,1,1,1,1,1,1,1,1,1],
	[2,2,2,2,2,2,2,2,2,2],
	[0,0,0,0,0,0,0,0,0,0]
]
const SAVE_PATH = "user://warrior_atelier.cfg"
var selectors:Array[Button] = []
var swatches:Array[ColorPickerButton] = []
var transport:Array[Button] = []
var pause_button:Button
var spin_button:Button
var gloss:HSlider
var feedback:Label
var save_path:=SAVE_PATH
var preset_buttons:Array[Button] = []
var body_size:HSlider

func rect(c:Control,x:float,y:float,w:float,h:float) -> void:
	ui.add_child(c)
	c.position=Vector2(x,y)
	c.size=Vector2(w,h)

func label_at(word:String,x:float,y:float,w:float,h:float,px:int,color:Color,centered:=false) -> Label:
	var l:=Label.new()
	l.text=word
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if centered: l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",px)
	rect(l,x,y,w,h)
	return l

func rule(x:float,y:float,w:float,color:=RULE) -> void:
	var l:=ColorRect.new()
	l.color=color
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rect(l,x,y,w,1)

func surface(c:Color,border:Color) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=c
	box.border_color=border
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	box.content_margin_left=3
	box.content_margin_right=3
	return box

func button_at(title:String,x:float,y:float,w:float,h:float,cb:Callable,plain:=false,px:=17) -> Button:
	var b:=Button.new()
	b.text=title
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",px)
	b.add_theme_color_override("font_color",IVORY)
	b.add_theme_color_override("font_hover_color",GOLD)
	b.add_theme_color_override("font_pressed_color",Color("ffe2a4"))
	b.add_theme_stylebox_override("normal",surface(Color.TRANSPARENT,Color.TRANSPARENT) if plain else surface(PANEL,RULE))
	b.add_theme_stylebox_override("hover",surface(Color("243844"),Color("90805e")))
	b.add_theme_stylebox_override("pressed",surface(Color("453b2a"),GOLD))
	b.pressed.connect(cb)
	rect(b,x,y,w,h)
	return b

func active(b:Button,on:bool) -> void:
	b.add_theme_color_override("font_color",GOLD if on else IVORY)
	b.add_theme_stylebox_override("normal",surface(Color("302d28"),Color("a98855")) if on else surface(PANEL,RULE))

func slider(y:int,caption:String,initial:float,cb:Callable) -> HSlider:
	label_at(caption,1114,y,82,31,16,QUIET)
	var control := HSlider.new()
	control.min_value=0
	control.max_value=100
	control.value=initial
	control.focus_mode=Control.FOCUS_NONE
	control.add_theme_stylebox_override("slider",surface(RULE,RULE))
	control.add_theme_stylebox_override("grabber_area",surface(GOLD,GOLD))
	control.value_changed.connect(cb)
	rect(control,1196,y,188,31)
	return control

func interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui=Control.new()
	layer.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var theme_font:=SystemFont.new()
	theme_font.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","PingFang SC"])
	ui.theme=Theme.new()
	ui.theme.default_font=theme_font
	# Keep text legible when inspecting a close-up or swinging a weapon.
	for x in [34,1092]:
		var backdrop:=Panel.new()
		backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
		backdrop.add_theme_stylebox_override("panel",surface(Color("09131cce"),Color("273b4677")))
		rect(backdrop,x,28,314,752)
	label_at("D 2 0    /    A R M O R Y",54,40,300,22,14,GOLD)
	label_at("战士武备",51,65,290,56,37,IVORY)
	rule(54,141,273,Color("927957"))
	label_at("装  备",54,151,120,32,16,GOLD)
	label_at("点击名称切换",207,151,125,32,14,QUIET,true)
	for i in Knight.SLOTS.size():
		var y := 194+i*50
		label_at(Knight.SLOTS[i],54,y,66,40,17,QUIET)
		button_at("‹",128,y,34,40,cycle.bind(i,-1),true,24)
		selectors.append(button_at("",163,y,130,40,cycle.bind(i,1),true,17))
		button_at("›",293,y,34,40,cycle.bind(i,1),true,24)
		rule(54,y+45,273)
	for i in 3:
		preset_buttons.append(button_at(["重装","游骑","卸装"][i],54+94*i,721,85,40,apply_preset.bind(i)))
	label_at("H U M A N     /     0 1",551,26,338,20,13,GOLD,true)
	label_at("拖动旋转   ·   滚轮缩放   ·   右键平移   ·   Tab 隐藏界面",440,50,560,26,15,QUIET,true)
	label_at("材质与染色",1112,58,280,50,26,IVORY)
	rule(1114,119,270,Color("927957"))
	for i in 4:
		var x:=1114+70*i
		var b:=button_at("",x,142,60,42,palette.bind(i))
		b.tooltip_text=["晨星","赤焰","林卫","暮影"][i]
		for j in 3:
			var chip:=ColorRect.new()
			chip.mouse_filter=Control.MOUSE_FILTER_IGNORE
			chip.color=Color(PALETTES[i][[0,1,3][j]])
			rect(chip,x+7+j*16,150,15,26)
	for i in PARAMS.size():
		var y:=206+i*46
		label_at(LABELS[i],1114,y,72,34,17,QUIET)
		var swatch := ColorPickerButton.new()
		swatch.focus_mode=Control.FOCUS_NONE
		swatch.edit_alpha=false
		swatch.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		swatch.add_theme_stylebox_override("normal",surface(PANEL,RULE))
		swatch.color_changed.connect(tint.bind(i))
		rect(swatch,1196,y,188,33)
		swatches.append(swatch)
	gloss=slider(445,"抛光度",48,set_gloss)
	body_size=slider(489,"体格",50,set_size)
	rule(1114,546,270)
	label_at("观察",1114,561,100,36,17,GOLD)
	button_at("全身",1114,611,84,38,home)
	button_at("特写",1207,611,84,38,closeup)
	spin_button=button_at("旋转",1300,611,84,38,spin)
	feedback=label_at("仅保存到本机",1114,667,270,36,15,QUIET)
	button_at("保存搭配",1114,721,128,40,save_outfit)
	button_at("读取搭配",1256,721,128,40,load_outfit)
	for i in Knight.ACTIONS.size():
		transport.append(button_at(Knight.ACTIONS[i],425+i*82,738,74,39,select_action.bind(i)))
	pause_button=button_at("暂停",927,738,85,39,toggle_pause)
	pause_button.tooltip_text="空格键"
	palette(0)
	set_gloss(gloss.value)
	refresh()
	select_action(0)

func refresh() -> void:
	for i in selectors.size():
		selectors[i].text=Knight.OPTIONS[i][hero.outfit[i]]
	for i in preset_buttons.size():
		active(preset_buttons[i],hero.outfit==PRESETS[i])

func cycle(i:int,step:int) -> void:
	hero.equip(i,wrapi(hero.outfit[i]+step,0,Knight.OPTIONS[i].size()))
	refresh()

func apply_preset(i:int) -> void:
	hero.equip_all(PRESETS[i])
	refresh()

func tint(c:Color,i:int) -> void:
	hero.material.set_shader_parameter(PARAMS[i],c)

func palette(index:int) -> void:
	for i in swatches.size():
		var c:=Color(PALETTES[index][i])
		swatches[i].color=c
		tint(c,i)

func set_gloss(v:float) -> void:
	hero.material.set_shader_parameter("polish",v/100.)

func set_size(v:float) -> void:
	# Scale armour and body together. Keep weapon dimensions independent.
	var size:=lerpf(.86,1.14,v*.01)
	var depth:=lerpf(.91,1.09,v*.01)
	hero.skeleton.set_bone_pose_scale(0,Vector3(size,1,depth))
	for k in ["Head","Grip1","Grip-1"]:
		hero.skeleton.set_bone_pose_scale(hero.skeleton.find_bone(k),Vector3(1./size,1,1./depth))

func select_action(i:int) -> void:
	action=i
	elapsed=0
	if paused: toggle_pause()
	for j in transport.size(): active(transport[j],j==i)
	hero.pose(i,elapsed)

func toggle_pause() -> void:
	paused=not paused
	pause_button.text="继续" if paused else "暂停"
	active(pause_button,paused)

func spin() -> void:
	spinning=not spinning
	active(spin_button,spinning)

func home() -> void:
	if spinning: spin()
	focus=96
	elevation=.12
	zoom=285
	yaw=-.23
	frame()

func closeup() -> void:
	if spinning: spin()
	focus=154
	elevation=.03
	zoom=146
	frame()

func save_outfit() -> void:
	var cfg:=ConfigFile.new()
	cfg.set_value("warrior","slots",hero.outfit)
	for i in swatches.size(): cfg.set_value("color",PARAMS[i],swatches[i].color)
	cfg.set_value("warrior","gloss",gloss.value)
	cfg.set_value("warrior","size",body_size.value)
	feedback.text="本机搭配已保存" if cfg.save(save_path)==OK else "保存失败"

func load_outfit() -> void:
	var cfg:=ConfigFile.new()
	feedback.text="暂无可用的本机搭配"
	if cfg.load(save_path)!=OK: return
	var slots=cfg.get_value("warrior","slots",[])
	if not slots is Array or slots.size()!=Knight.SLOTS.size(): return
	for i in slots.size():
		if typeof(slots[i])!=TYPE_INT or slots[i]<0 or slots[i]>=Knight.OPTIONS[i].size(): return
	hero.equip_all(slots)
	for i in swatches.size():
		var c=cfg.get_value("color",PARAMS[i],swatches[i].color)
		if c is Color:
			swatches[i].color=c
			tint(c,i)
	gloss.value=clampf(float(cfg.get_value("warrior","gloss",48)),0,100)
	body_size.value=clampf(float(cfg.get_value("warrior","size",50)),0,100)
	feedback.text="已载入上次保存的搭配"
	refresh()
