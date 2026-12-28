extends Node3D
## Analytic particles use the same simulation clock as the order queue.
const B=preload("../balance.gd")
enum { AURA, SLASH, FROZEN, GATE, BURST, FLIGHT }
var kind:=AURA
var radius:=.74
var duration:=.79
var elapsed:=0.0
var dust:MultiMesh
var halo:ShaderMaterial

func build(id:int,flight:=false) -> void:
	var color:=Color("ffbb61")
	radius=float(B.AREA.get(id,74))*.01
	match id:
		B.ICE,B.SLEET,B.FROST:
			color=Color("6bddff")
			kind=FROZEN
			duration=1.08
		B.BLINK,B.MIST,B.VEIL,B.MIRROR,B.INVIS,B.DANCE:
			color=Color("57efff")
			kind=GATE
			duration=.53
		B.MAGIC,B.ARMOR,B.SHIELD,B.COUNTER,B.DISPEL:
			color=Color("96a2ff")
		B.HEAL,B.LAY_HANDS,B.WIND,B.BLESS,B.QUICKEN:
			color=Color("70ffb2")
		B.DART,B.MUTAGEN,B.OVERLOAD,B.GREASE:
			color=Color("bbf347")
		B.FAN,B.CLEAVE,B.DIVINE_SMITE,B.CHARGE,B.HOOK:
			color=Color("95eeff") if id==B.FAN else Color("ffd28e")
			kind=SLASH
			duration=.46
		B.FIREBALL,B.BURN,B.MINE,B.CLAP,B.THUNDER:
			kind=BURST
			color=Color("ff7234") if id in [B.FIREBALL,B.BURN,B.MINE] else Color("63ccff")
		B.WEB,B.HOLD,B.DARK,B.PHANTASM,B.SLEEP,B.DECOY,B.FALSE_LIFE:
			color=Color("dc89ff")
		B.SUMMON,B.NET: color=Color("5ccdeb")
	if flight: kind=FLIGHT
	if kind!=FLIGHT:
		var ground:=MeshInstance3D.new()
		var plane:=PlaneMesh.new()
		plane.size=Vector2.ONE*radius*2.14
		ground.mesh=plane
		ground.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo=ShaderMaterial.new()
		halo.shader=preload("halo.gdshader")
		halo.set_shader_parameter("hue",color)
		halo.set_shader_parameter("slash",kind==SLASH)
		ground.material_override=halo
		add_child(ground)
	dust=MultiMesh.new()
	dust.transform_format=MultiMesh.TRANSFORM_3D
	dust.use_colors=true
	var shard:=SphereMesh.new()
	shard.radial_segments=6
	shard.rings=2
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	shard.material=mat
	dust.mesh=shard
	dust.instance_count=20 if flight else (56 if radius>1. else 27)
	for i in dust.instance_count:
		dust.set_instance_color(i,color.lerp(Color.WHITE,.65 if i%3==0 else .08))
	var node:=MultiMeshInstance3D.new()
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh=dust
	add_child(node)
	advance_fx(0.)

func advance_fx(dt:float) -> void:
	elapsed+=dt
	var t:=minf(elapsed/duration,1.)
	if halo: halo.set_shader_parameter("age",t)
	for i in dust.instance_count:
		var f:=(float(i)+.5)/dust.instance_count
		var seed_angle:=i*2.39996
		var q:=fmod(i*.61803,.99)
		var u:=clampf((t-q*.32)*1.5,0.,1.)
		var h:=sin(PI*u)
		var pos:Vector3
		var w:=.055*h
		var length:=w*2.8
		var rot:=Basis.IDENTITY
		var outward:=Vector3.RIGHT.rotated(Vector3.UP,seed_angle)
		match kind:
			FLIGHT:
				var angle:=seed_angle+elapsed*9.
				pos=Vector3(-f*.93,sin(angle)*f*.11,cos(angle)*f*.11)
				w=.12*(1.-f)
				length=w*2.2
				rot=Basis(Vector3.FORWARD,PI*.5)
			FROZEN:
				pos=outward*radius*sqrt(f)+Vector3(.25,2.9,.16)*(1.-u)
				length=w*6.
				rot=Basis(Vector3.FORWARD,.085)
			GATE:
				pos=outward.rotated(Vector3.UP,u*3.)*(.22+.35*h)+Vector3.UP*(1.94*u)
				length=w*4.
			SLASH:
				var angle:=f*TAU+3.1*t
				pos=Vector3.RIGHT.rotated(Vector3.UP,angle)*radius*(.22+.77*(1.-pow(1.-u,2.)))
				pos.y=.63+.22*sin(2.*angle)
				rot=Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,PI*.5)
				length=.48*h
			BURST:
				pos=outward*radius*u*(.45+.55*f)+Vector3.UP*h*(.48+q*1.2)
				rot=Basis(Vector3.UP,seed_angle)*Basis(Vector3.FORWARD,u*PI)
			_:
				pos=outward.rotated(Vector3.UP,u*1.6)*radius*sqrt(f)*(.72+.19*h)+Vector3.UP*(1.55*u)
		dust.set_instance_transform(i,Transform3D(rot.scaled_local(Vector3(w,length,w)),pos))
