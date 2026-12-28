extends Node3D

const Battle = preload("res://encounter/battle.gd")
const Actor = preload("res://encounter/actor.gd")
const Field = preload("res://encounter/field.gd")
const HUD = preload("res://encounter/hud.gd")
const CameraInput = preload("camera_input.gd")
const ArtPack = preload("skin.gd")
const Burst = preload("showcase/burst.gd")
const SourceStage = preload("showcase/source_stage.gd")
const SourceLight = preload("showcase/source_light.gd")
var stage:SourceStage
var skin := ArtPack.new()
var yaw := 0.0
var pointer_inside := false
var visuals: Array[Dictionary] = []
var flights := {}
var last_sim_time := 0.0
var previous_positions:=PackedVector2Array()
var draw_time:=0.0
var aftermath:=0.0
signal back_to_draft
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
	if not skin.setup():
		set_process(false)
		set_physics_process(false)
		var label := Label.new()
		label.text = "Local art pack missing. Run Build-Encounter.ps1 or set RTSDND_ART_INDEX."
		add_child(label)
		push_error(label.text)
		return
	get_window().mouse_exited.connect(func(): pointer_inside = false)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("253e3b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e1ecff")
	env.ambient_light_energy = 0.54
	if skin.loadout.demo.enabled and OS.get_environment("RTSDND_PAK_STAGE")=="1":
		stage=SourceStage.new()
		env.background_color=Color("10161b")
	else: preload("loadout.gd").light_metal(env)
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
	var field := Field.new()
	add_child(field)
	field.build(skin,stage!=null)
	if stage:
		stage.attach(field,env)
		game.projectile_arrived.connect(on_projectile_arrived)
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	center_camera()
	for f in game.units:
		var body := Actor.new()
		add_child(body)
		body.build(skin,f.role,f.side,f.face,f.equipment)
		actors.append(body)
	var canvas := CanvasLayer.new()
	add_child(canvas)
	hud = HUD.new()
	hud.arena = self
	hud.game = game
	canvas.add_child(hud)
	if DisplayServer.get_name() != "headless": build_sounds()
	game.cue.connect(on_cue)
	if skin.loadout.demo.enabled: game.skill_released.connect(show_skill)
	sync(0.0)

func center_camera() -> void:
	view_size = 14.2
	yaw = 0.0
	focus = Vector2.ZERO
	set_view()

func set_view() -> void:
	var target := to_world(focus+Vector2(view_size*15.14,0).rotated(yaw))
	cam.size = view_size
	cam.position = target+Vector3(0,26,22).rotated(Vector3.UP,yaw)
	cam.look_at(target)

func to_world(p: Vector2,h:=0.0) -> Vector3:
	return Wc3Coords.wc3_xy_to_godot(p.x,p.y)+Vector3.UP*h

func screen(p: Vector2,h:=0.0) -> Vector2:
	return cam.unproject_position(to_world(p,h))

func terrain(p: Vector2) -> Vector2:
	var origin := cam.project_ray_origin(p)
	var ray := cam.project_ray_normal(p)
	var point := origin-ray*(origin.y/ray.y)
	return Wc3Coords.godot_to_wc3_xy(point)

func _physics_process(dt:float) -> void:
	if not game.paused and game.winner==Battle.NONE:
		previous_positions.resize(game.units.size())
		for i in game.units.size(): previous_positions[i]=game.units[i].pos
	game.tick(dt)

func pan_camera(move:Vector2,turn:float) -> void:
	yaw = wrapf(yaw+turn,-PI,PI)
	focus = (focus+move.rotated(yaw)).limit_length(Battle.RADIUS)
	set_view()

func sync(dt:float,interpolate:=false) -> void:
	if viewed_round != game.bout:
		viewed_round = game.bout
		last_sim_time = 0
		draw_time=0
		aftermath=0
		previous_positions.clear()
		center_camera()
		hud.reset()
		for actor in actors: actor.action = ""
		for v in visuals: v.node.queue_free()
		visuals.clear()
		flights.clear()
	var step := maxf(0.0,game.elapsed-last_sim_time)
	last_sim_time = game.elapsed
	# Only the live renderer interpolates between the 60 Hz simulation samples.
	# Pausing freezes this clock too. Let the final follow-through and fall finish.
	var subframe:=0.0
	var fraction:=1.0
	if interpolate and not game.paused and game.winner==Battle.NONE and previous_positions.size()==actors.size():
		fraction=Engine.get_physics_interpolation_fraction()
		subframe=fraction/Engine.physics_ticks_per_second
	if not game.paused and game.winner!=Battle.NONE and step==0.0:
		aftermath+=dt
	var now:=maxf(draw_time,game.elapsed+subframe+aftermath)
	for i in actors.size():
		var f:=game.units[i]
		actors[i].sync(f,now-draw_time,subframe,aftermath)
		if fraction<1.0 and previous_positions[i].distance_to(f.pos)<12.0:
			actors[i].position=to_world(previous_positions[i].lerp(f.pos,fraction))
	draw_time=now
	for shot in flights.keys():
		if not game.shots.has(shot):
			flights[shot].queue_free()
			flights.erase(shot)
	for shot in game.shots:
		if shot.delay>0.00001: continue
		if stage:
			if shot.skill!=Battle.MAGIC or not stage.tracks.has("flight"): continue
			if not flights.has(shot):
				var glow:=stage.make("flight")
				add_child(glow)
				flights[shot]=glow
				play_effect(glow,shot)
			flights[shot].position=to_world(shot.pos,1.0)
			continue
		var effect := "hammer" if shot.skill == Battle.HAMMER else "water" if game.units[shot.a].role == Battle.WATER else ""
		if shot.skill==Battle.NET: effect="net"
		if shot.skill==Battle.DART: effect="dart"
		if skin.loadout.demo.enabled and shot.skill==Battle.MAGIC: effect="magic"
		if effect.is_empty(): continue
		if not flights.has(shot):
			var missile:Node3D
			if effect=="magic":
				missile=Burst.new()
				missile.build(Battle.MAGIC,true)
			else: missile=skin.instance(ArtPack.MISSILES[effect])
			if not missile: continue
			if effect!="magic": missile.scale *= 0.58
			add_child(missile)
			flights[shot] = missile
			play_effect(missile,shot)
		var body:Node3D = flights[shot]
		body.position = to_world(shot.pos,1.0)
		body.rotation.y = shot.pos.angle_to_point(game.units[shot.b].pos)
	for i in range(visuals.size()-1,-1,-1):
		var v := visuals[i]
		if v.shot != null and not flights.has(v.shot):
			visuals.remove_at(i)
			continue
		if v.shot == null and game.elapsed >= v.end:
			v.node.queue_free()
			visuals.remove_at(i)
			continue
		if v.player: v.player.advance(step)
		if step>0 and (v.node is Burst or v.node is SourceLight): v.node.advance_fx(step)
		for particle in v.particles: particle.speed_scale = 1.0 if step>0 else 0.0

func _process(dt:float) -> void:
	CameraInput.sample(self,dt)
	sync(dt,true)

func spawn_fx(key:String,at:Vector2) -> void:
	var node := skin.instance(key)
	if not node: return
	node.position = to_world(at,0.05)
	if key=="ice": node.scale *= 0.54
	add_child(node)
	play_effect(node)

func show_skill(id:int,origin:Vector2,point:Vector2) -> void:
	if stage:
		if id in [Battle.BLINK,Battle.MIST]:
			source_flash("depart",origin)
			source_flash("arrive",point)
		elif id==Battle.FIREBALL: source_flash("fireball",point)
		return
	var at:=origin
	if id in Battle.GROUND or id in Battle.FRIEND or id in Battle.ENEMY: at=point
	if id in [Battle.NET,Battle.DART,Battle.MAGIC,Battle.HAMMER,Battle.BURN]: at=origin
	if id in [Battle.BLINK,Battle.MIST,Battle.DANCE]: skill_burst(id,origin)
	skill_burst(id,at)

func on_projectile_arrived(id:int,point:Vector2) -> void:
	if id==Battle.MAGIC: source_flash("impact",point)

func source_flash(phase:String,point:Vector2) -> void:
	var node:=stage.make(phase)
	if not node: return
	node.position=to_world(point)
	add_child(node)
	play_effect(node)

func skill_burst(id:int,at:Vector2) -> void:
	var node:Node3D=skin.loadout.demo.instantiate_slot("fx/"+Battle.SKILLS[id])
	if not node:
		node=Burst.new()
		node.build(id)
	node.position=to_world(at,.049)
	add_child(node)
	play_effect(node,null,true)

func play_effect(node:Node3D,shot=null,showcase:=false) -> void:
	var players := node.find_children("*","AnimationPlayer",true,false)
	var player:AnimationPlayer = players[0] if players else null
	if player:
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		var clips:=["Birth","Birth-1","Stand"]
		if showcase: clips.append_array(player.get_animation_list())
		for clip in clips:
			if clip=="RESET": continue
			if player.has_animation(clip):
				player.play(clip)
				player.advance(0)
				break
	var duration:=.85
	if node is Burst or node is SourceLight: duration=node.duration
	elif showcase and player and player.is_playing(): duration=clampf(player.current_animation_length,.1,6.)
	visuals.append({"node":node,"player":player,"particles":node.find_children("*","GPUParticles3D",true,false),"end":game.elapsed+duration,"shot":shot})

func on_cue(kind:String,at:Vector2,actor:int,detail:String) -> void:
	hud.effect(kind,at,actor,detail)
	if ArtPack.EFFECT.has(kind) and not skin.loadout.demo.enabled:
		spawn_fx(ArtPack.EFFECT[kind],at)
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
