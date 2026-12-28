extends Node3D

const Battle = preload("res://battle.gd")
const Actor = preload("res://actor.gd")
const Field = preload("res://field.gd")
const HUD = preload("res://hud.gd")
var game := Battle.new()
var cam := Camera3D.new()
var actors: Array[Node3D] = []
var hud
var focus := Vector2(215,0)
var view_size := 14.2
var viewed_round := 0
var audio := {}
var channels: Array[AudioStreamPlayer] = []
var channel := 0

func _ready() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("253e3b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e1ecff")
	env.ambient_light_energy = 0.54
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-51,-38,0)
	sun.light_color = Color("fff0cc")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	sun.shadow_bias = 0.05
	add_child(sun)
	add_child(Field.new())
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	center_camera()
	for f in game.units:
		var body := Actor.new()
		add_child(body)
		body.build(f.role,f.side)
		actors.append(body)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	hud = HUD.new()
	hud.arena = self
	hud.game = game
	canvas.add_child(hud)
	build_sounds()
	game.cue.connect(on_cue)
	sync(0.0)

func center_camera() -> void:
	view_size = 14.2
	focus = Vector2(215,0)
	set_view()

func set_view() -> void:
	var target := to_world(focus)
	cam.size = view_size
	cam.position = target+Vector3(0,26,22)
	cam.look_at(target)

func to_world(p: Vector2,h:=0.0) -> Vector3:
	return Vector3(p.x/100.0,h,-p.y/100.0)

func screen(p: Vector2,h:=0.0) -> Vector2:
	return cam.unproject_position(to_world(p,h))

func terrain(p: Vector2) -> Vector2:
	var origin := cam.project_ray_origin(p)
	var ray := cam.project_ray_normal(p)
	var point := origin-ray*(origin.y/ray.y)
	return Vector2(point.x,-point.z)*100

func _physics_process(dt:float) -> void:
	game.tick(dt)

func sync(dt:float) -> void:
	if viewed_round != game.bout:
		viewed_round = game.bout
		center_camera()
		hud.reset()
	for i in actors.size():
		actors[i].sync(game.units[i],game.elapsed,0.0 if game.paused or game.winner != -1 else dt)

func _process(dt:float) -> void:
	if not hud.chat.visible:
		var move := Input.get_vector("ui_left","ui_right","ui_down","ui_up")
		if move.length_squared() > 0.0:
			focus = (focus+move*dt*730).limit_length(950)
			set_view()
	sync(dt)

func on_cue(kind:String,at:Vector2,actor:int,detail:String) -> void:
	hud.effect(kind,at,actor,detail)
	if audio.has(kind):
		var player := channels[channel]
		channel = (channel+1)%channels.size()
		player.stream = audio[kind]
		player.play()

# Short, locally synthesized effects. No dependency on a Warcraft installation.
func build_sounds() -> void:
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		p.volume_db = -15
		channels.append(p)
	var rng := RandomNumberGenerator.new()
	rng.seed = 970
	for key in ["hit","clap","ice","fan","blink","water","down"]:
		var s := AudioStreamWAV.new()
		s.format = AudioStreamWAV.FORMAT_16_BITS
		s.mix_rate = 22050
		var seconds := 0.17 if key == "hit" else 0.42
		var data := PackedByteArray()
		data.resize(int(22050*seconds)*2)
		for i in int(22050*seconds):
			var t := float(i)/22050
			var x := t/seconds
			var noise := rng.randf_range(-1,1)
			var v := 0.0
			match key:
				"hit": v = sin(TAU*t*(172-70*x))*0.66+noise*0.28
				"clap","down": v = sin(TAU*t*(110-45*x))*0.64+noise*0.3
				"blink": v = sin(TAU*t*(450+370*x))*0.47
				"ice": v = sin(TAU*t*1130)*0.22+sin(TAU*t*1687)*0.22+noise*0.12
				"water": v = sin(TAU*t*(320+58*sin(x*14)))*0.44
				"fan": v = noise*sin(x*PI)*0.65
			data.encode_s16(i*2,int(30000*v*exp(-4*x)*minf(1,t*220)))
		s.data = data
		audio[key] = s
