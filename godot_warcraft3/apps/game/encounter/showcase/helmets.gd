extends RefCounted
const Art=preload("../art.gd")

# Helmet space is the Mask socket, in metres, looking down -Z.
static func point(a:float,y:float,width:float) -> Vector3:
	return Vector3(sin(a)*.109*width,y,-cos(a)*.128*width+.009)

static func band(batch,lo:float,hi:float,w0:float,w1:float,c:Color,gap:=0.0) -> void:
	for j in 48:
		var a:=lerpf(gap,TAU-gap,j/48.0)
		var b:=lerpf(gap,TAU-gap,(j+1)/48.0)
		batch.quad(point(a,lo,w0),point(b,lo,w0),point(b,hi,w1),point(a,hi,w1),c,Vector3(sin(a),.4,-cos(a)))

static func blade(batch,a:Vector3,b:Vector3,wide:Vector3,c:Color) -> void:
	var mid:=a.lerp(b,.38)
	var ridge:=mid+Vector3(0,.003,-.009)
	for s in [-1,1]:
		var edge:Vector3=mid+wide*s
		batch.tri(a,edge,ridge,c,Vector3.FORWARD)
		batch.tri(edge,b,ridge,c.lightened(.16),Vector3.FORWARD)

static func build(style:int,side:int) -> Node3D:
	var node:=Node3D.new()
	node.name="Crest"
	var shell:=Art.new()
	var edge:=Art.new()
	var gems:=Art.new()
	var gold:=Color("eac078") if style!=2 else Color("a1b7c2")
	var tint:=Color("3972ae" if side==0 else "a03a36")
	var dark:Color=[Color("535f70"),Color("30324c"),Color("263639")][style]
	var glow:=Color("54dbff" if side==0 else "ff7849")
	# Rounded skull, split cheek plates, beaded brow and rolled neck guard.
	for i in 9:
		var a:=PI*.5*i/9
		var b:=PI*.5*(i+1)/9
		band(shell,.034+.124*sin(a),.034+.124*sin(b),cos(a),cos(b),dark.lerp(tint,.24))
	band(shell,-.092,.038,1.05,1.,dark,1.05)
	band(edge,-.096,-.087,1.08,1.06,gold,1.05)
	band(edge,.028,.041,1.036,1.02,gold)
	band(edge,.049,.053,1.012,1.01,gold)
	for i in 16:
		edge.ball(point(i*TAU/16.0,.036,1.04),Vector3.ONE*.004,gold.lightened(.15),6,3)
	for sign_x in [-1,1]:
		var x:=float(sign_x)
		var ear:=Vector3(.093*x,.052,-.066)
		blade(edge,ear,Vector3(.076*x,-.104,-.086),Vector3(.015,0,.014),gold)
		for j in (5 if style==0 else 3):
			var tip:Vector3
			match style:
				0: tip=ear+Vector3(x*(.102-.012*j),.163-.014*j,.08+.043*j)
				1: tip=Vector3(x*(.085+.044*j),.28-.04*j,.056+.045*j)
				_: tip=ear+Vector3(.048*x,.085-.036*j,.238-.023*j)
			blade(edge,ear+Vector3(0,-.015*j,.01*j),tip,Vector3(.012*x,-.005,.026),gold if j%2==0 else tint)
		edge.ball(ear,Vector3(.022,.026,.022),gold,12)
		gems.ball(ear+Vector3(.008*x,0,-.014),Vector3.ONE*.013,glow,8)
	var brow:=Vector3(0,.026,-.128)
	blade(edge,brow,Vector3(0,.175 if style!=1 else .242,-.052),Vector3(.035,0,0),gold)
	blade(gems,brow+Vector3(0,.003,-.014),Vector3(0,.103,-.119),Vector3(.016,0,0),glow)
	for part in [shell,edge]:
		part.mat.metallic=.77
		part.mat.roughness=.33
		part.mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		part.bake(node,"Shell" if part==shell else "Filigree")
	gems.mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	gems.bake(node,"Inlay",false)
	return node
