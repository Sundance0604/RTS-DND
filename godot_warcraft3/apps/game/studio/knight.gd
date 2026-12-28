extends "forge.gd"

const SLOTS = ["头盔","肩甲","胸甲","护臂","腰带","腿甲","战靴","披风","主手","副手"]
const OPTIONS = [
	["露面","星冠盔","巡林兜帽"],["无","狮鹫肩铠","鳞片肩甲"],["无","曙光板甲","皮革胸衣"],
	["无","骑士臂铠","皮质护腕"],["无","远征束带","双扣皮带"],["无","覆膝腿铠","轻型胫甲"],
	["软鞋","铁靴","长筒皮靴"],["无","长披风","短斗篷"],["空手","黎明长剑","战锤"],["空手","星芒鸢盾","圆盾"]
]

const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
const STEEL=0
const GOLD=1
const IRON=2
const HIDE=3
const CLOTH=4
const LINEN=5
const SKIN=6
const HAIR=7
const BLACK=8
const JEWEL=9
const EDGE=10
const LIP=11

var parts := {}
var outfit := []
var hair_mesh:MeshInstance3D
var face_mesh:MeshInstance3D

func bone(label:String, parent:String, location:Vector3) -> void:
	var id := skeleton.add_bone(label)
	if not parent.is_empty():
		var root := skeleton.find_bone(parent)
		skeleton.set_bone_parent(id,root)
		location -= skeleton.get_bone_global_rest(root).origin
	skeleton.set_bone_rest(id,Transform3D(Basis.IDENTITY,location))
	skeleton.reset_bone_pose(id)

func build(parent: Node3D) -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Warrior"
	parent.add_child(skeleton)
	bone("Hip","",Vector3(0,100,0))
	bone("Chest","Hip",Vector3(0,120,0))
	bone("Head","Chest",Vector3(0,165,0))
	bone("Cloak","Chest",Vector3(0,157,-12))
	for s in [-1,1]:
		var k := str(s)
		bone("Arm"+k,"Chest",Vector3(s*26,153,0))
		bone("Elbow"+k,"Arm"+k,Vector3(s*28,123,0))
		bone("Grip"+k,"Elbow"+k,Vector3(s*28,95,0))
		bone("Leg"+k,"Hip",Vector3(s*11,99,0))
		bone("Knee"+k,"Leg"+k,Vector3(s*11,54,0))
		bone("Foot"+k,"Knee"+k,Vector3(s*11,10,0))
	skin = skeleton.create_skin_from_rest_transforms()
	material = ShaderMaterial.new()
	material.shader = preload("finish.gdshader")
	underlayer()
	finish("Body")
	face()
	face_mesh = finish("Face")
	hair()
	hair_mesh = finish("Hair")
	for i in SLOTS.size():
		outfit.append(0)
		for variant in [1,2]:
			match i:
				0: helmet(variant)
				1: shoulders(variant)
				2: cuirass(variant)
				3: arms(variant)
				4: belt(variant)
				5: leggings(variant)
				6: boots(variant)
				7: cape(variant)
				8: weapon(variant)
				9: shield(variant)
			var node := finish(SLOTS[i]+str(variant))
			parts[Vector2i(i,variant)] = node
			node.hide()
	equip_all([1,1,1,1,1,1,1,1,1,1])

func equip(i:int,variant:int) -> void:
	assert(i>=0 and i<SLOTS.size() and variant>=0 and variant<OPTIONS[i].size())
	outfit[i] = variant
	for n in range(1,OPTIONS[i].size()):
		parts[Vector2i(i,n)].visible = n==variant
	if i==0:
		hair_mesh.visible = variant==0
		face_mesh.visible = variant!=1

func equip_all(values:Array) -> void:
	for i in SLOTS.size():
		equip(i,values[i])

func underlayer() -> void:
	bind("Chest")
	blend("Hip",119,13)
	loft(LINEN,[[89,18,11],[96,21,14],[107,19,12],[118,16,11],[128,18,12],[143,24,15,1],[151,25,14],[156,23,12],[160,11,9],[162,8,8]])
	loft(SKIN,[[156,9,8],[162,7,7],[171,6.5,7,1]])
	loft(HIDE,[[98,21.5,14],[102,21.6,14.3],[105,20.5,14]])
	gem(GOLD,Vector3(0,102,14.5),3,2.6,.8)
	loft(CLOTH,[[154,15,12],[159,13,11],[164,10,10],[165,9,9]])
	for j in 4:
		line(HIDE,[Vector3(-2,151-j*2,15),Vector3(2,149-j*2,16)],.35)
		line(HIDE,[Vector3(2,151-j*2,15),Vector3(-2,149-j*2,16)],.35)
	for s in [-1,1]:
		var k := str(s)
		bind("Arm"+k,X*s*28)
		blend("Elbow"+k,123,9)
		loft(LINEN,[[103,5,5],[111,7,7],[118,7.5,8],[123,6,6.5],[128,7,7.5],[134,8,8],[145,9,9,0,-s],[152,10,10,0,-s*3],[158,7,7,0,-s*4],[160,4,5,0,-s*5]])
		loft(HIDE,[[99,5,5],[103,5.5,5.5],[108,7,7],[110,7,7]])
		loft(HIDE,[[132,8,8.5],[134,8.6,9],[136,8.6,9]])
		bind("Elbow"+k,X*s*28)
		loft(SKIN,[[92,4,4],[100,4.5,4.5],[104,5.5,5]])
		bind("Grip"+k,X*s*28)
		oval(HIDE,Vector3(0,92,0),Vector3(5.4,6.3,5.8))
		for j in 4:
			oval(HIDE,Vector3(-s*2,90,-4+j*2.7),Vector3(4.0,3.4,1.6))
		oval(HIDE,Vector3(-s*4,94,3),Vector3(2.6,3.4,3.2))
		bind("Leg"+k,X*s*11)
		blend("Knee"+k,54,10)
		loft(LINEN,[[9,5,6],[21,6,6.5],[33,7.7,8.5,-1],[42,7,8,-1],[49,6.5,7],[54,7,7.5],[59,7.5,8],[69,9,10],[82,10.5,12],[94,11,13],[101,9,11]])
		bind("Foot"+k,X*s*11)
		loft(HIDE,[[.35,6.8,13.5,6],[3,7,14,6],[6,7,13,5],[10,6,9,1],[14,5.5,6.5],[17,5.7,6.6]])
		loft(BLACK,[[0,7,14,6],[1.8,7,14,6]])

func face() -> void:
	bind("Head")
	loft(SKIN,[[164,4,4,5],[166,6.5,7,3],[170,8,9,1.7],[175,9,10,1],[178,8.7,9.6,.7],[182,9,10,.5],[187,8,9],[190,5,6],[191,2,4]])
	for s in [-1,1]:
		oval(SKIN,Vector3(s*8.9,174,0),Vector3(1.7,3.4,2))
		oval(LIP,Vector3(s*9.4,174,1),Vector3(.8,2,1.4))

		bind("Head",Vector3(s*3.6,176.7,9.7),Basis(Y,.36*s)*Basis(Z,.12*s))
		oval(HAIR,Vector3.ZERO,Vector3(2.27,.81,.52))
		oval(EDGE,Z*.18,Vector3(1.86,.52,.5))
		oval(BLACK,Z*.62,Vector3(.68,.66,.26))
		oval(STEEL,Z*.83,Vector3(.39,.47,.11))
		oval(HAIR,Vector3(0,1.5,.37),Vector3(3.05,.58,.73),Basis(Z,.09*s))
		bind("Head")
	line(SKIN,[Vector3(0,178,9.9),Vector3(0,175,11),Vector3(0,173.3,12)],1.12)
	oval(SKIN,Vector3(0,173,11.4),Vector3(1.62,.89,1.3))
	loft(HAIR,[[161,2,2,8],[163,5,4,7],[167,7.5,6.3,5.5],[170,8.3,8,3.4],[171,8.4,8.5,2.2,0,1.4],[174,8.7,8.6,1.8,0,5]])
	oval(LIP,Vector3(0,169,11.45),Vector3(2.4,.52,.29))
	for s in [-1,1]:
		oval(HAIR,Vector3(s*2,170.5,11.1),Vector3(2.8,.85,1),Basis(Z,-s*.28))
		line(HAIR,[Vector3(s*8,178,3),Vector3(s*7.8,171,4),Vector3(s*5.8,167,7)],1.12)

func hair() -> void:
	bind("Head")
	loft(HAIR,[[178,9.4,9.8,0,0,-4],[183,10,11],[188,10,11,-1],[191,8,9,-1],[193,4,6,-1]])
	oval(HAIR,Vector3(0,177,-6),Vector3(9.1,11,6.8))
	for j in range(-5,6):
		var x := j*1.7
		var sweep := .4+sin(j*3.4)*.16
		oval(HAIR,Vector3(x,187+sin(j*2.1)*.85-absf(x)*.41,6-x*x*.06),Vector3(2.6,6.4,5.5),Basis(Z,-sweep)*Basis(X,-.94))
	for s in [-1,1]:
		oval(HAIR,Vector3(s*8.2,181,3),Vector3(1.7,6,4),Basis(X,-.52))


func helmet(n:int) -> void:
	bind("Head")
	if n==2:
		oval(CLOTH,Vector3(0,178,-6),Vector3(12,18,10))
		loft(CLOTH,[[180,13,14,-1,0,-4],[188,12,14],[195,8,10,-2],[198,2,4,-4]])
		for s in [-1,1]:
			oval(CLOTH,Vector3(s*9.9,176,1),Vector3(3.6,14,10),Basis(Z,s*.08))
			line(GOLD,[Vector3(s*10,162,9),Vector3(s*7,174,11.5),Vector3(s*8,181,11),Vector3(0,184,13)],.35)
		return
	loft(BLACK,[[162,8,8,1],[169,10,11,1],[179,10.7,11.7,.5],[185,10,10]])
	loft(STEEL,[[179,12,13,0,0,1],[184,12,13,0],[189,11,12],[194,8,9,-1],[197,4,6,-2],[198,1,3,-2]])
	loft(GOLD,[[178.5,12.2,13.4,0,0,1.5],[179.5,12.5,13.7,0,0,1.5],[181,12.1,13.6,0,0,1.5]])
	loft(IRON,[[162,8,9,1,0,2],[168,10.5,12,1],[174,11.1,12.5,.5,0,1.5]])
	for s in [-1,1]:
		var u:Vector3 = X*s
		var edge := [Vector3(0,174,15),Vector3(s*10,176,6),Vector3(s*10,167,4),Vector3(0,160,12)]
		relief(STEEL,edge,Vector3(s*4,169,14))
		line(GOLD,[edge[0],edge[1],edge[2],edge[3]],.65)
		line(JEWEL,[Vector3(s*2,175.2,12.45),Vector3(s*6.3,176.5,10.3)],.36)
		for j in 3:
			line(BLACK,[Vector3(s*(2+j*1.65),171,14.82-j*.67),Vector3(s*(2+j*1.65),166+j*.7,13.75-j*.7)],.43)
		bind("Head",u*11+Y*180,Basis(Y,s*1.18))
		oval(IRON,Vector3.ZERO,Vector3(4.6,4.6,1.6))
		oval(GOLD,Z,Vector3(3.4,3.4,1.3))
		oval(JEWEL,Z*2,Vector3(1.9,1.9,.9))
		for j in 3:
			relief(GOLD,[Vector3(0,1,2),Vector3(s*3,7-j*3,3),Vector3(s*(8+j*3),19-j*5,5),Vector3(s*8,5-j*3,4)],Vector3(s*5,7-j*3,5))
		bind("Head")
		line(GOLD,[Vector3(0,180,14),Vector3(s*6,184,11.9),Vector3(s*10,190,6)],.53)
	gem(GOLD,Vector3(0,180,14),2.25,8,1.4)
	gem(JEWEL,Vector3(0,182,15.45),1.12,2.4,.65)
	line(GOLD,[Vector3(0,184,13),Vector3(0,193,9),Vector3(0,198,2),Vector3(0,198,-7),Vector3(0,194,-11)],.82)
	for i in 4:
		line(CLOTH,[Vector3(0,195,4-i*3),Vector3(0,201,1-i*3),Vector3(0,203-i,-8-i*2),Vector3(0,201-i*1.8,-16-i*2),Vector3(0,194-i*2,-22-i*2)],1.85)

func shoulders(n:int) -> void:
	for s in [-1,1]:
		bind("Arm"+str(s),X*s*28,Basis(Z,-s*.22))
		# Keep the flared shoulder centred on its pivot.
		pivot += Y*152-basis*(Y*152)
		var m := STEEL if n==1 else HIDE
		for i in 3:
			var y := 136+i*5.4
			var r:float = 10.3+i*1.8 if n==1 else 10+i
			loft(m,[[y,r,r+1],[y+2,r+.5,r+1.5],[y+8,r-1,r]])
			loft(GOLD,[[y-.2,r+.1,r+1.1],[y+.6,r+.7,r+1.7],[y+1.35,r+.55,r+1.55]])
		var size := 16.0 if n==1 else 12.4
		loft(m,[[151,size,size+.8],[154,size,size+1],[159,size*.88,size*.91],[163,size*.6,size*.61],[165,4,4]])
		loft(GOLD,[[150,size+.1,size+1],[151,size+.8,size+1.7],[153,size+.5,size+1.5],[154,size,size+1]])
		for i in range(-3,4):
			var a := i*.55
			oval(GOLD,Vector3(sin(a)*size,155,cos(a)*(size+1)),Vector3.ONE*.74,Basis.IDENTITY,8)
		if n==1:
			gem(GOLD,Vector3(0,151,18),4,7,2)
			gem(JEWEL,Vector3(0,151,20),2,4,1)
			for i in 3:
				var h := 164-i*3
				var z := 7-i*6
				relief(GOLD,[Vector3(s*4,161,z),Vector3(s*12,160,z),Vector3(s*19,h+4,z-6),Vector3(s*9,h,z-3)],Vector3(s*11,h,z+2))

func star(p:Vector3,r:float) -> void:
	for i in 8:
		var a := PI*i/4
		var u := Vector3(sin(a),cos(a),0)
		var t := Vector3(u.y,-u.x,0)
		var length := r if i%2==0 else r*.72
		relief(GOLD,[p+u*length,p+t*r*.15,p-u*r*.05,p-t*r*.15],p+u*length*.29+Z*1.6)
	gem(IRON,p+Z*1.45,r*.27,r*.36,1)
	gem(JEWEL,p+Z*2.45,r*.19,r*.28,1.5)

func cuirass(n:int) -> void:
	bind("Chest")
	blend("Hip",118,12)
	var m := STEEL if n==1 else HIDE
	loft(IRON,[[106,19,13],[124,18,13],[140,23,16],[151,25,16],[157,18,13]])
	for j in 4:
		var y := 108+j*6
		var r := 20.2-j*.32
		loft(m,[[y,r,15,0,0,4],[y+2,r+.16,15.5,0,0,4],[y+8,r-.55,14,0,0,4]])
		loft(GOLD if j==0 else IRON,[[y,r+.15,15.4,0,0,4],[y+1,r+.45,15.9,0,0,4]])
	loft(m,[[132,20.3,16,.3,0,6],[138,23.6,17,1,0,3],[146,26,18,1],[151,26,17,.5],[156,23,14],[160,12,11]])
	loft(GOLD,[[131,20.8,16.5,.3,0,6],[132,21.5,17,0,0,6],[133.4,21.6,17,0,0,6]])
	for s in [-1,1]:
		line(GOLD,[Vector3(0,127,17.4),Vector3(s*11,135,15.5),Vector3(s*19,142,13),Vector3(s*22,153,9)],.55)
		for i in 3:
			var y := 145-i*3.6
			var p := Vector3(s*5,y,19.8-i*.3)
			relief(GOLD,[p,Vector3(s*13,y+5,16.8),Vector3(s*(22-i*2),y+10,10+i*2),Vector3(s*14,y+1,16.3)],Vector3(s*12,y+2.4,18))
		line(GOLD,[Vector3(0,152,18),Vector3(s*11,155,14.4),Vector3(s*19,157,8.4)],.8)
		for j in 3:
			oval(GOLD,Vector3(s*13,112+6*j,11.8),Vector3.ONE*.75)
	star(Vector3(0,144,20),9)
	loft(IRON,[[155,17,14,0,0,3],[159,16,14,0,0,3],[163,13,12,0,0,2]])
	loft(GOLD,[[162,14,12,0,0,2],[163,14,12.5,0,0,2],[164,13,12,0,0,2]])
	if n==2:
		line(HIDE,[Vector3(-16,156,10),Vector3(-7,146,19),Vector3(12,129,14),Vector3(18,119,6)],2.8)

func arms(n:int) -> void:
	for s in [-1,1]:
		var k := str(s)
		bind("Elbow"+k,X*s*28)
		var m := STEEL if n==1 else HIDE
		loft(m,[[97,6.1,6.5],[104,7,7.1],[116,9.5,10],[120,9,9]])
		for y in [98,116]:
			var r := 6.8 if y==98 else 9.8
			loft(GOLD,[[y,r,r+.3],[y+1,r+.4,r+.7],[y+2.5,r+.1,r+.4]])
		gem(GOLD,Vector3(0,110,9.75),3,6,1.2)
		if n==1:
			oval(IRON,Vector3(0,124,-2),Vector3(9,8,8.4))
			bind("Grip"+k,X*s*28)
			oval(STEEL,Vector3(s*3,93,0),Vector3(3.2,6.6,6.5))
			for j in 4:
				oval(IRON,Vector3(0,89,-4+j*2.7),Vector3(5,3,1.6))

func belt(n:int) -> void:
	bind("Hip")
	loft(HIDE,[[99,22,16],[104,22,16],[109,21,16.6]])
	for y in [99,107]:
		loft(GOLD,[[y,22,16.8],[y+1.2,22.4,17]])
	for s in [-1,1]:
		oval(HIDE,Vector3(s*20,98,7),Vector3(5.5,7.5,6))
		oval(GOLD,Vector3(s*20,98,13),Vector3.ONE*1.1)
		for j in 3:
			oval(GOLD,Vector3(s*(9+3*j),104,15.65-j*1.7),Vector3.ONE*.78)
	gem(GOLD,Vector3(0,104,17),8,7,3)
	gem(IRON,Vector3(0,104,19.5),5,4.5,1.2)
	gem(JEWEL,Vector3(0,104,20.7),2.5,3,1)
	if n==1:
		var rows := []
		for j in 13:
			var row := []
			for i in range(-8,9):
				var a := i/8.0
				row.append(Vector3(a*(9+j*.14),60+j*3.25+absf(a)*8*(1-j/12.0),15.7+cos(a*8)*.8+(12-j)*.32))
			rows.append(row)
		grid(rows,CLOTH,false)
		line(GOLD,rows[0],.7)
		for side in [0,16]:
			var seam := []
			for row in rows: seam.append(row[side])
			line(GOLD,seam,.52)
		star(Vector3(0,77,19.7),7.1)


func leggings(n:int) -> void:
	for s in [-1,1]:
		var k := str(s)
		bind("Leg"+k,X*s*11)
		if n==1:
			for j in 3:
				var y := 74+6.3*j
				var r := 11+j*.55
				loft(STEEL,[[y,r,r+2],[y+2,r+.3,r+2.5],[y+9,r-.5,r+1]])
				loft(GOLD,[[y,r+.2,r+2.2],[y+1.5,r+.6,r+2.8]])
		bind("Knee"+k,X*s*11)
		var m := STEEL if n==1 else HIDE
		loft(m,[[12,6.4,7],[22,7.2,8],[36,9.3,10,-1],[45,8.6,9.7],[51,7.7,9]])
		gem(GOLD,Vector3(0,34,9.5),2.3,13,1.5)
		for y in [20,43]:
			var r := 7.5 if y==20 else 9.45
			loft(GOLD,[[y,r,r+1],[y+1,r+.35,r+1.35],[y+2,r,r+1]])
		oval(IRON,Vector3(0,54,1),Vector3(8.5,8,9))
		gem(GOLD,Vector3(0,54,9),9,11,3.5)
		gem(m,Vector3(0,54,10),7.7,9.5,4)

func boots(n:int) -> void:
	for s in [-1,1]:
		var k := str(s)
		bind("Foot"+k,X*s*11)
		var m := STEEL if n==1 else HIDE
		loft(IRON,[[-.15,7.9,16,7],[2.5,8.1,16.3,7]])
		loft(m,[[2.5,8,16,7],[5,8,16,7],[8,7.5,14,6],[13,7,8,0],[16,7.4,8]])
		for j in 3:
			var z := 6+j*5
			line(GOLD if j==2 else IRON,[Vector3(-7,4,z),Vector3(-5,9-j,z),Vector3(0,11-j,z),Vector3(5,9-j,z),Vector3(7,4,z)],.85)
		bind("Knee"+k,X*s*11)
		loft(HIDE,[[11,7.4,8.1],[16,7.7,8.5],[19,8,9]])
		loft(GOLD,[[17,8,9],[18.5,8.2,9.1]])
		if n==2:
			loft(HIDE,[[14,7.6,8.3],[32,8.9,10,-1],[38,10,11,-1],[40,10,11,-1]])
			loft(GOLD,[[38,10.3,11.2,-1],[39.5,10.4,11.3,-1]])

func cape(n:int) -> void:
	bind("Cloak")
	var rows := []
	for j in 21:
		var t := 1-j/20.0
		var row := []
		for i in range(-30,31):
			var a := i/30.0
			var y := 158-t*(140 if n==1 else 76)+t*absf(a)*14
			row.append(Vector3(a*(20+21*t),y,-16-3*t-18*t*t+cos(a*17)*(1.1+t*2.4)-7*sin(t*PI)+a*a*4))
		rows.append(row)
	grid(rows,CLOTH,false)
	line(GOLD,rows[-1],.8)

	line(GOLD,rows[0],.83)
	line(GOLD,rows[1],.34)
	for i in [0,60]:
		var seam := []
		for row in rows: seam.append(row[i])
		line(GOLD,seam,.63)
	bind("Chest")
	loft(CLOTH,[[156,19,14,0,0,3],[160,17,14,0,0,3],[164,13,12,0,0,2],[166,11,10,0,0,2]])
	for s in [-1,1]:
		oval(GOLD,Vector3(s*13,157,11),Vector3(3,3,1.6))
		oval(JEWEL,Vector3(s*13,157,12.5),Vector3(1.7,1.7,1))

func weapon(n:int) -> void:
	# Blade points along local +Y, rotated forward in the wrist.
	bind("Grip-1",Vector3(-28,92,0),Basis(X,PI/2))
	loft(HIDE,[[-19,2,2],[14,2,2]],14)
	for i in 8:
		loft(GOLD,[[-17+i*4,2.2,2.2],[-16.4+i*4,2.2,2.2]],14)
	oval(GOLD,Y*-19,Vector3(3.6,4.3,3.6))
	if n==1:
		# Ridged diamond cross section, bright bevel and decorated fuller.
		for s in [-1,1]:
			for side in [-1,1]:
				var a := Vector3(0,14,side*1.52)
				var b := Vector3(s*4.6,14,0)
				var c := Vector3(s*3,88,0)
				var d := Vector3(0,88,side*1.06)
				flat(a,b,c,EDGE)
				flat(a,c,d,EDGE)
				flat(c,d,Y*103,EDGE)
				line(GOLD,[Vector3(0,15,side*1.6),Vector3(0,75,side*1.25)],.36)
			line(GOLD,[Vector3(0,13,0),Vector3(s*8,13,0),Vector3(s*15,18,0)],2.0)
			gem(GOLD,Vector3(s*14.5,18,0),2.3,5,2)
		oval(IRON,Vector3(0,14,0),Vector3(6.3,5,3.4))
		for s in [-1,1]:
			oval(JEWEL,Vector3(0,14,s*3),Vector3(2.2,3,1.3))
	else:
		loft(IRON,[[12,2.1,2.1],[59,2.4,2.4],[62,4,4]])
		loft(GOLD,[[45,3,3],[50,4,4]])
		bind("Grip-1",Vector3(-28,92,55),Basis(X,PI/2)*Basis(Z,PI/2))
		loft(STEEL,[[-17,11,11],[-13,11,11],[-10,8,8],[10,8,8],[13,11,11],[17,11,11]],8)
		for s in [-1,1]:
			loft(GOLD,[[s*10-1,10,10],[s*10+1,10,10]],8)
		gem(GOLD,Z*8,7,8,2)
		gem(JEWEL,Z*10,4,4,2)

func shield(n:int) -> void:
	bind("Grip1",Vector3(28,93,0),Basis(Y,.48))
	line(HIDE,[Y*-10,Y*10],2)
	for y in [-9,9]:
		line(IRON,[Y*y,Y*y+Z*9],1.7)
	var outline := []
	if n==1:
		outline=[Vector3(0,35,11),Vector3(24,26,7),Vector3(23,3,7),Vector3(18,-14,8),Vector3(0,-37,12),Vector3(-18,-14,8),Vector3(-23,3,7),Vector3(-24,26,7)]
	else:
		for i in 48:
			outline.append(Vector3(26*cos(TAU*i/48),26*sin(TAU*i/48),8))
	relief(IRON,outline,Z*17)
	var border := []
	for p in outline:
		border.append(p*.87+Z*2.8)
		oval(GOLD,p+Z,Vector3.ONE*1.25,Basis.IDENTITY,8)
	relief(STEEL,border,Z*18)
	outline.append(outline[0])
	border.append(border[0])
	line(GOLD,outline,1.45)
	line(GOLD,border,.72)
	for s in [-1,1]:
		var contour := [Vector3(0,-20,16),Vector3(s*13,-2,14),Vector3(s*13,12,13),Vector3(0,22,15)]
		line(GOLD,contour,.8)
	star(Vector3(0,2,18),16)


# All actions are sampled by absolute time so pausing and seeking are deterministic.
const ACTIONS = ["待机","行走","挥击","格挡","受击","倒地"]
const DURATIONS = [3.6,1.0,1.55,2.1,1.3,2.9]

func rotate_joint(label:String, b:Basis) -> void:
	skeleton.set_bone_pose_rotation(skeleton.find_bone(label),b.get_rotation_quaternion())

func pose(action:int, elapsed:float) -> void:
	var time := fmod(elapsed,float(DURATIONS[action]))
	var breath := sin(elapsed*TAU/3.6)
	var walk := sin(time*TAU) if action==1 else 0.0
	var draw := smoothstep(.02,.51,time)-smoothstep(.51,.82,time) if action==2 else 0.0
	var slash := smoothstep(.53,.84,time)-smoothstep(.9,1.5,time) if action==2 else 0.0
	var block := smoothstep(0,.46,time)-smoothstep(1.45,2.05,time) if action==3 else 0.0
	var hit := smoothstep(.03,.21,time)-smoothstep(.21,1.06,time) if action==4 else 0.0
	var down := smoothstep(0,.94,time) if action==5 else 0.0
	var ground := 0.0
	var pitch := -.18*hit+.17*slash+.12*block+.018*breath
	var twist := .1*walk-.68*draw+.76*slash-.49*block

	rotate_joint("Hip",Basis(X,-down*PI*.5))
	rotate_joint("Chest",Basis(Y,twist)*Basis(X,pitch))
	rotate_joint("Head",Basis(X,-pitch*.52+.16*down)*Basis(Y,-twist*.59-.12+.035*breath))
	rotate_joint("Cloak",Basis(X,.11+.025*breath+absf(walk)*.12-pitch-.29*down))
	for s in [-1,1]:
		var k := str(s)
		var swing:float = s*walk
		var spread:float = s*(.103-.058*absf(walk)+.065*block+.065*slash)
		var bend := .13+.13*absf(walk)+.64*maxf(0,-cos(time*TAU)*s if action==1 else 0.0)+.30*block+.24*slash
		var thigh:float = -.5*bend+.32*swing+(0 if action==1 else s*.078)
		ground = maxf(ground,11.0+cos(spread)*(45*cos(thigh)+44*cos(thigh+bend)))
		rotate_joint("Leg"+k,Basis(Z,spread)*Basis(X,thigh))
		rotate_joint("Knee"+k,Basis(X,bend))
		rotate_joint("Foot"+k,Basis(X,-thigh-bend+.14*down)*Basis(Z,-spread)*Basis(Y,s*.18))
		var arm_x:float = -.02-.32*swing+.1*hit
		var arm_z:float = s*(.19+.013*breath+.95*down)
		var elbow := -.32-.16*absf(walk)-.06*breath
		var hand:Basis
		if s<0:
			arm_x += -.94*draw-1.1*slash-.28*block
			arm_z -= .69*draw+.12*hit
			elbow -= 1.04*draw+.56*block
			hand = Basis(Y,-.96+.43*draw+.37*slash)*Basis(X,.89-2.2*draw-.85*slash-1.41*block-.25*hit-.16*walk)*Basis(Z,.73 if outfit[8]!=2 else -.13)
		else:
			arm_x -= .17+.41*block+.18*hit
			elbow -= .18+.52*block+.24*draw
			hand = Basis(Y,-.18+.23*block)*Basis(X,-.13-.21*block)
		var upper := Basis(Z,arm_z)*Basis(X,arm_x)
		var fore := Basis(X,elbow)
		rotate_joint("Arm"+k,upper)
		rotate_joint("Elbow"+k,fore)
		rotate_joint("Grip"+k,(upper*fore).inverse()*hand)
	var height := lerpf(ground,20.0,down)
	skeleton.set_bone_pose_position(0,Vector3(2*walk,height,-8*down))
