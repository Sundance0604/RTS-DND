extends Node3D

const ArtPack = preload("skin.gd")
const B = preload("battle.gd")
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

func build(skin:ArtPack,kind:int,side:int,face:=-1) -> void:
	role = kind
	var key:String = B.CHARACTERS[face][0] if face>=0 else ArtPack.MODELS[kind]
	body = skin.instance(key,side)
	model_scale = body.scale * float(B.CHARACTERS[face][4] if face>=0 else ArtPack.SCALE[role])
	body.scale = model_scale
	body.rotation.y = ArtPack.YAW[role]
	add_child(body)
	var players := body.find_children("*","AnimationPlayer",true,false)
	if not players.is_empty():
		player = players[0]
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	particles = body.find_children("*","GPUParticles3D",true,false)
	if face>=0 and player:
		for clip in ["Stand-1","Stand1","Stand","StandReady"]:
			if player.has_animation(clip):
				idle=clip
				break
		for clip in ["Attack-1","Attack","SpellAttack"]:
			if player.has_animation(clip):
				attack=clip
				break
	if idle=="": idle=ArtPack.IDLE[role]
	if attack=="": attack=ArtPack.ATTACK[role]
	if face>=0:
		mesh_net=skin.instance("net_fx")
		if mesh_net:
			add_child(mesh_net)
			mesh_net.hide()
	var shape := Art.new()
	shape.ring(Vector3.ZERO,0.52,0.045,Color("65c5ff" if side==0 else "ff6556"),48)
	ring = shape.bake(self,"Team",false)
	ring.position.y = 0.035

func sync(f,dt:float) -> void:
	visible = f.hp>0 or f.dead_time<1.25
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
	var clip:String = idle
	var duration := 0.0
	if f.hp <= 0:
		clip = "Death"
	elif f.pose > 0:
		clip = attack if f.casting == B.NONE else ArtPack.CAST[f.casting]
		duration = B.ATTACK_DURATION if f.casting == B.NONE else 0.38
	elif f.velocity.length_squared()>1:
		clip = "Walk"
	if not player.has_animation(clip): clip = "Spell" if player.has_animation("Spell") else attack
	if clip != action and player.has_animation(clip):
		action = clip
		var length := player.get_animation(clip).length
		player.play(clip,0.0,length/duration if duration>0 else 1.0)
		player.advance(0.0)
	if dt>0 and f.stun<=0 and not f.has(B.HOLD):
		if not player.is_playing() and f.hp>0 and duration==0: player.play(clip)
		player.advance(dt)
	for p in particles: p.speed_scale = 1.0 if dt>0 else 0.0
