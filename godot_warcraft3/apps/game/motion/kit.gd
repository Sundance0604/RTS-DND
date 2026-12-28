extends RefCounted
## Simple fittings for the slots absent in the uploaded pack, rigid bone attachments.
const FITTINGS=preload("fittings.gdshader")
const INK="283242"
const BLUE="526378"
const GOLD="c49353"
const SILVER="b8d1df"
const LIGHT="319599"
const X=Vector3.RIGHT
const Y=Vector3.UP
const Z=Vector3.BACK

static func part(parent:Node3D,mesh:Mesh,at:Vector3,color:String,rot:=Vector3.ZERO)->MeshInstance3D:
	var node=MeshInstance3D.new()
	var m=ShaderMaterial.new()
	m.shader=FITTINGS
	m.set_shader_parameter("finish",Color(color))
	m.set_shader_parameter("enamel",color==LIGHT)
	node.mesh=mesh
	node.material_override=m
	node.position=at
	node.rotation=rot
	parent.add_child(node)
	return node

static func oval(p:Node3D,at:Vector3,r:Vector3,c:String,tilt:=0.)->MeshInstance3D:
	var ball=SphereMesh.new()
	ball.radius=1.
	ball.height=2.
	var piece=part(p,ball,at,c,Z*tilt)
	piece.scale=r
	return piece

static func cylinder(p:Node3D,y:float,h:float,r:float,top:float,c:String)->MeshInstance3D:
	var shape=CylinderMesh.new()
	shape.height=h
	shape.bottom_radius=r
	shape.top_radius=top
	return part(p,shape,Y*y,c)

static func block(p:Node3D,at:Vector3,size:Vector3,c:String,tilt:=0.)->void:
	var box=BoxMesh.new()
	box.size=size
	part(p,box,at,c,Z*tilt)

static func mount(s:Skeleton3D,bone:String,offset:Transform3D,label:String)->Node3D:
	var joint=BoneAttachment3D.new()
	s.add_child(joint)
	joint.bone_name=bone
	joint.name=label+"Mount"
	var p=Node3D.new()
	p.name=label
	p.transform=offset
	joint.add_child(p)
	return p

static func dress(s:Skeleton3D,moves)->void:
	var head=mount(s,"Head_M",moves.rest.Head_M.affine_inverse()*Transform3D(Basis.IDENTITY,Vector3(0,1.688,-.025)),"Mask")
	oval(head,Vector3.ZERO,Vector3(.099,.137,.107),INK)
	var visor=oval(head,Vector3(0,-.027,-.074),Vector3(.091,.081,.052),BLUE)
	visor.material_override.set_shader_parameter("visor",true)
	for signum in [-1.,1.]:
		oval(head,Vector3(.03*signum,.022,-.105),Vector3(.026,.003,.007),LIGHT,signum*.22)
		block(head,Vector3(.034*signum,.041,-.103),Vector3(.070,.005,.007),GOLD,signum*.28)
		for j in 3:
			block(head,Vector3(signum*(.016+j*.011),-.042,-.122+j*.005),Vector3(.004,.05-j*.007,.005),INK,-signum*.13)
	oval(head,Vector3(0,-.019,-.121),Vector3(.004,.08,.007),GOLD)
	var sword=mount(s,"Wrist_R",moves.socket("_R"),"Sword")
	cylinder(sword,.015,.26,.018,.018,INK)
	oval(sword,Y*-.12,Vector3(.029,.038,.029),GOLD)
	for j in 5: cylinder(sword,-.076+j*.04,.005,.019,.019,GOLD)
	for k in [-1.,1.]:
		block(sword,Vector3(k*.072,.124,0),Vector3(.135,.019,.031),GOLD,k*.20)
	oval(sword,Y*.115,Vector3(.05,.044,.032),BLUE)
	oval(sword,Y*.115,Vector3(.021,.029,.037),LIGHT)
	var blade=CylinderMesh.new()
	blade.height=.83
	blade.radial_segments=4
	blade.bottom_radius=.049
	blade.top_radius=.017
	part(sword,blade,Y*.561,SILVER).scale.z=.33
	var point=cylinder(sword,1.025,.102,.017,0,SILVER)
	point.scale.z=.33
	block(sword,Y*.42,Vector3(.004,.55,.034),GOLD)
	var shield=mount(s,"Wrist_L",moves.socket("_L"),"Shield")
	cylinder(shield,0,.222,.016,.016,INK)
	var face=Node3D.new()
	shield.add_child(face)
	face.rotation.x=-PI*.5
	for row in [[.093,.039,.277,.283,GOLD],[.116,.024,.277,.271,BLUE],[.131,.009,.226,.226,GOLD],[.139,.012,.215,.205,INK]]:
		var plate=cylinder(face,row[0],row[1],row[2],row[3],row[4])
		if row[4]==INK: plate.material_override.set_shader_parameter("shield_face",true)
	oval(face,Y*.143,Vector3(.071,.053,.071),GOLD)
	oval(face,Y*.182,Vector3(.033,.022,.033),LIGHT)
	for j in 12:
		var a=TAU*j/12
		var d=Vector3(cos(a),0,sin(a))
		oval(face,d*.25+Y*.128,Vector3.ONE*.009,GOLD)
	var steel=s.get_node("ElfPally").material_override.get_shader_parameter("bm")
	for socket in [head,sword,shield]:
		for piece in socket.find_children("*","MeshInstance3D",true,false):
			piece.material_override.set_shader_parameter("wear",steel)