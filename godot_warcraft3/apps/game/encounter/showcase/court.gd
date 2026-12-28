extends RefCounted
const Art=preload("../art.gd")
var stone:=Art.new()
var metal:=Art.new()
var leaves:=Art.new()
var flames:=Art.new()
var rng:=RandomNumberGenerator.new()
const LIME=Color("b6aa90")
const BASALT=Color("586769")
const GILT=Color("ca9b52")

func pillar(p:Vector3,h:float) -> void:
	var up:=Vector3.UP
	stone.box(p+up*.08,Vector3(1.1,.26,1.1),BASALT)
	stone.box(p+up*.25,Vector3(.91,.15,.91),LIME)
	stone.rod(p+up*.31,p+up*.45,.47,.36,LIME,16)
	stone.rod(p+up*.45,p+up*h,.337,.27,LIME.darkened(.09),20)
	for i in 12:
		var axis:=Vector3.RIGHT.rotated(up,i*TAU/12.)
		stone.rod(p+axis*.307+up*.48,p+axis*.252+up*(h-.09),.038,.027,LIME,6)
	for y in [.45,h-.12]:
		metal.rod(p+up*y,p+up*(y+.06),.355,.355,GILT,16)
	stone.rod(p+up*h,p+up*(h+.18),.325,.49,LIME,16)
	stone.box(p+up*(h+.24),Vector3(1.,.12,1.),LIME)

func arch(p:Vector3,ang:float) -> void:
	var h:=2.8
	var dir:=Vector3.RIGHT.rotated(Vector3.UP,ang)
	for s in [-1,1]: pillar(p+dir*s*1.7,h)
	var mid:=p+Vector3.UP*(h+.3)
	var normal:=dir.cross(Vector3.UP)
	for i in 17:
		var a:=PI*i/17.
		var b:=a+PI/17.-.006
		var u:=dir*cos(a)+Vector3.UP*sin(a)
		var v:=dir*cos(b)+Vector3.UP*sin(b)
		var width:=2.04 if i==8 else 1.93
		var thick:=normal*(.39 if i==8 else .32)
		var color:=LIME.darkened(rng.randf_range(.0,.16))
		for s in [-1,1]:
			var t:Vector3=mid+thick*s
			stone.quad(t+u*1.43,t+u*width,t+v*width,t+v*1.43,color,normal*s)
			var end:=u if s==-1 else v
			stone.quad(t+end*1.43,t+end*width,t+end*width-2.*thick*s,t+end*1.43-2.*thick*s,BASALT,(v-u)*s)
		for rad in [1.43,width]:
			stone.quad(mid+u*rad+thick,mid+u*rad-thick,mid+v*rad-thick,mid+v*rad+thick,color,u*signf(rad-1.5))
		metal.rod(mid+u*1.5+normal*.33,mid+v*1.5+normal*.33,.031,.031,GILT,6)

func cypress(p:Vector3,h:float) -> void:
	stone.rod(p,p+Vector3.UP*h*.57,.13,.08,Color("483932"),7)
	for i in 6:
		var t:=i/6.
		var pos:=p+Vector3.UP*h*(.31+.114*t*6.)
		var size:=h*.137*(1.-t*.77)
		leaves.ball(pos,Vector3(size,h*.24,size),Color("143733").lerp(Color("476949"),t*.86),11,6)
		for j in 10:
			var axis:=Vector3.RIGHT.rotated(Vector3.UP,TAU*j/10.+i)
			var tip:=pos+axis*size*.94+Vector3.UP*h*rng.randf_range(.08,.24)
			leaves.rod(pos+axis*size*.66-Vector3.UP*h*.07,tip,size*.44,.009,Color("21463b").lerp(Color("60804a"),rng.randf_range(.1,.5)+.3*t),6)

func build(parent:Node3D,radius:float) -> void:
	rng.seed=3522
	var floor_mesh:=MeshInstance3D.new()
	floor_mesh.name="SunCourt"
	var ground:=PlaneMesh.new()
	ground.size=Vector2(80,80)
	var paving:=ShaderMaterial.new()
	paving.shader=preload("paving.gdshader")
	paving.set_shader_parameter("radius",radius)
	ground.material=paving
	floor_mesh.mesh=ground
	parent.add_child(floor_mesh)
	# Leave the playing disc empty. Low foreground plinths keep the camera clear.
	for i in 4:
		var angle:=i*PI*.5
		var axis:=Vector3.FORWARD.rotated(Vector3.UP,angle)
		arch(axis*(radius+4.6),angle)
		for s in [-1,1]:
			var right:Vector3=Vector3.RIGHT.rotated(Vector3.UP,angle)*s
			cypress(axis*(radius+3.5)+right*3.4,rng.randf_range(4.3,5.8))
			cypress(axis*(radius+3.9)+right*4.6,rng.randf_range(3.2,4.6))
			var pos:=axis*(radius+1.28)+right*2.15
			stone.box(pos+Vector3.UP*.22,Vector3(.69,.45,.69),BASALT)
			stone.box(pos+Vector3.UP*.47,Vector3(.78,.10,.78),LIME)
			metal.rod(pos+Vector3.UP*.51,pos+Vector3.UP*.73,.21,.42,GILT,16)
			flames.ball(pos+Vector3.UP*.76,Vector3(.28,.13,.28),Color("ffb657"),12)
			for k in 9:
				var base:=pos+Vector3.UP*.76+Vector3.RIGHT.rotated(Vector3.UP,k*2.4)*rng.randf_range(.04,.2)
				flames.rod(base,base+Vector3.UP*rng.randf_range(.18,.44),.095,.005,Color("ffdf8e"),6)
	for i in 80:
		var a:=i*TAU/80.
		if i%20 in [0,1,2,18,19]: continue
		var axis:=Vector3.FORWARD.rotated(Vector3.UP,a)
		var base:=axis*(radius+1.03)
		stone.box(base+Vector3.UP*.11,Vector3(.77,.27,.56),BASALT,Vector3(0,a,0))
		stone.box(base+Vector3.UP*.29,Vector3(.77,.09,.65),LIME,Vector3(0,a,0))
		for j in 4:
			var pos:=axis*rng.randf_range(radius+1.6,radius+3.6)+Vector3(rng.randf_range(-.33,.33),.25,rng.randf_range(-.33,.33))
			leaves.ball(pos,Vector3(.63,rng.randf_range(.47,1.),.72),Color("244d3c").lerp(Color("688345"),rng.randf()),8,4)
		for j in 16:
			var p:=base-axis*rng.randf_range(.39,.72)+axis.cross(Vector3.UP)*rng.randf_range(-.4,.4)
			var tip:=p+Vector3(rng.randf_range(-.12,.12),rng.randf_range(.12,.42),rng.randf_range(-.12,.12))
			leaves.rod(p,tip,.031,.001,Color("779552"),4)
			if j%4==0: leaves.ball(tip,Vector3.ONE*.046,Color("f0c56e") if i%3 else Color("ad9cd7"),5,3)
	stone.bake(parent,"Arcades")
	metal.mat.metallic=.68
	metal.mat.roughness=.31
	metal.bake(parent,"Bronze")
	leaves.bake(parent,"Cypress")
	flames.bake(parent,"Braziers",false)
