extends Node3D

const ArtPack = preload("skin.gd")
const B = preload("battle.gd")
const Motion = preload("combat_motion.gd")
const Kit = preload("loadout.gd")
const Art = preload("art.gd")
var player: AnimationPlayer
var ring: MeshInstance3D
var action := ""
var generation := -1
var body: Node3D
var role: int
var particles: Array[Node] = []

var model_scale := Vector3.ONE
var mesh_net:Node3D
var idle := ""
var attack := ""

var motion:Motion
var death_time:=1.25
var library := ""
var shown_equipment := {}

func build(skin:ArtPack,kind:int,side:int,face:=-1,equipment:Dictionary={}) -> void:
	role = kind
	if role!=B.WATER:
		var id:=face if face>=0 else 4*role+side
		var fitted:=skin.loadout.create(id,side,equipment)
		if not fitted.is_empty():
			body=fitted.model
			shown_equipment=fitted.current
			library=Kit.LIBRARY[role]+"/"
			body.rotation.y=-PI*0.5
			idle=library+"Idle1"
			attack=library+"Attack1"
	if not body:
		var key:String = B.CHARACTERS[face][0] if face>=0 else ArtPack.MODELS[kind]
		body = skin.instance(key,side)
		var legacy:=B.WARRIOR if role==B.PALADIN else (B.ROGUE if role==B.RANGER else role)
		body.scale *= ArtPack.SCALE[legacy]
		body.rotation.y = ArtPack.YAW[legacy]
		idle=ArtPack.IDLE[legacy]
		attack=ArtPack.ATTACK[legacy]
	model_scale=body.scale
	add_child(body)
	var players := body.find_children("*","AnimationPlayer",true,false)
	if not players.is_empty():
		player = players[0]
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if not library.is_empty():
			motion=Motion.new(player,library)
			death_time=player.get_animation(library+"Death").length+0.15
		elif face>=0:
			for clip in ["Stand-1","Stand1","Stand","StandReady"]:
				if player.has_animation(clip):
					idle=clip
					break
			for clip in ["Attack-1","Attack","SpellAttack"]:
				if player.has_animation(clip):
					attack=clip
					break
	particles = body.find_children("*","GPUParticles3D",true,false)
	if face>=0:
		mesh_net=skin.instance("net_fx")
		if mesh_net:
			add_child(mesh_net)
			mesh_net.hide()
	var shape := Art.new()
	shape.ring(Vector3.ZERO,0.52,0.045,Color("65c5ff" if side==0 else "ff6556"),48)
	ring = shape.bake(self,"Team",false)
	ring.position.y = 0.035

func sync(f,dt:float,subframe:=0.0,after_battle:=0.0) -> void:
	visible = (f.hp>0 or f.dead_time+after_battle<death_time) and not (f.side==1 and f.hidden())
	if not visible: return
	body.scale = model_scale*(1.3 if f.has(B.ENLARGE) else 1.0)
	if mesh_net:
		mesh_net.visible=f.has(B.NET)
		for anim in mesh_net.find_children("*","AnimationPlayer",true,false):
			anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			if mesh_net.visible and not anim.is_playing() and anim.has_animation("Stand"): anim.play("Stand")
			if mesh_net.visible: anim.advance(dt)
	position = Wc3Coords.wc3_xy_to_godot(f.pos.x,f.pos.y)
	rotation.y = f.facing.angle()
	ring.visible = f.hp>0
	if player == null: return
	if f.generation != generation:
		generation = f.generation
		action = ""
	if motion:
		if action=="": motion.reset(f)
		motion.update(f,dt,subframe,after_battle>0.0)
		body.rotation.y=motion.yaw-rotation.y-PI*0.5
		action=library+motion.clip
	else:
		fallback(f,dt)
	for p in particles: p.speed_scale = 1.0 if dt>0 else 0.0

func fallback(f:B.Fighter,dt:float) -> void:
	var clip:=idle
	if f.hp<=0:
		clip="Death"
	elif f.pose>0:
		clip=attack if f.casting==B.NONE else ArtPack.CAST[f.casting]
	elif f.velocity.length_squared()>1:
		clip="Walk"
	if not player.has_animation(clip): clip="Spell" if player.has_animation("Spell") else attack
	if clip!=action and player.has_animation(clip):
		action=clip
		player.play(clip)
		player.advance(0.0)
	if dt>0 and (f.hp<=0 or (f.stun<=0 and not f.has(B.HOLD))):
		if not player.is_playing() and f.hp>0 and f.pose<=0: player.play(clip)
		player.advance(dt)
