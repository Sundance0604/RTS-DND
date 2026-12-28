extends "bake_leona.gd"
## godot --headless --path apps/game --script res://motion/bake_darius.gd -- D:/download/darius.glb
var sockets={}
var reach={}
var offsets:Array[Transform3D]=[]
var bend_dirs={}

func _initialize():
	output_name="darius"
	sample_rate=120.
	super._initialize()

func source_joints()->Dictionary:
	var joints={"Root":"Root","hip":"Pelvis","spine":"Spine","chest":"Chest","neck":"Chest","head":"Head","weapon":"Weapon","knuckle":"L_Middle_2"}
	for side in ["L_","R_"]:
		var pre=side.to_lower()
		for part in ["Shoulder","UpArm","ForeArm","Hand","Hip","Knee","Foot","Toe"]:
			joints[pre+("thigh" if part=="Hip" else part.to_lower())]=side+part
		for digit in ["Index","Middle","Pinky"]:joints[pre+digit.to_lower()]=side+digit+"_1"
		joints[pre+"palm"]=side+"Parenting_Hand_Loc"
	return joints

func skip_clip(name:String)->bool:
	# The two windup layers have identical transforms on this export.
	return name in ["BasePose","Spell1Windup_Base"]

func smoothing_passes(bone:String)->int:
	# Filtering each arm separately after IK pulls the hands off the handle.
	return 0 if bone.begins_with("Shoulder") or bone.begins_with("Elbow") or bone.begins_with("Wrist") or bone.begins_with("Scapula") else 2

func calibrate(target:Node3D,side:String,pre:String):
	var node=target.get_node("Skeleton3D/SwordMount/Sword" if side=="_R" else "Skeleton3D/ShieldMount/Shield")
	sockets[side]=node.transform
	reach[side]=moves.origin("Shoulder"+side).distance_to(moves.origin("Elbow"+side))+moves.origin("Elbow"+side).distance_to(moves.origin("Wrist"+side))-.003
	var f=(FLIP*(bind[pre+"middle"].origin-bind[pre+"hand"].origin)).normalized()
	var t=(FLIP*(bind[pre+"index"].origin-bind[pre+"pinky"].origin)).slide(f).normalized()
	hands[side]=Basis(t,f,t.cross(f))*moves.hand_frame(side).inverse()
	for k in fingers.keys():
		if k.ends_with("_L"):fingers.erase(k)

func sample_limbs(side:String,pre:String,_right:bool,_name:String):
	moves.rotate("Wrist"+side,delta[pre+"hand"]*hands[side])
	sample_legs(side,pre)

func sample_pose(name:String):
	delta.neck=delta.chest.slerp(delta.head,.45)
	super.sample_pose(name)
	var low=INF
	for side in ["_R","_L"]:
		low=minf(low,minf(moves.world("Ankle"+side).origin.y-moves.origin("Ankle"+side).y,moves.world("Toes"+side).origin.y-.012))
	if name=="Death":
		for k in ["Root_M","Chest_M","Head_M"]:low=minf(low,moves.world(k).origin.y-.135)
	var floor_weight=1.-smoothstep(.16,.23,minf(current.l_foot.origin.y,current.r_foot.origin.y))
	var shift=-minf(0.,low)-maxf(0.,low)*floor_weight
	for k in moves.pose:
		if k!="Dummy_Root":moves.pose[k].origin.y+=shift
	solve_axe(name)

func solve_axe(name:String):
	# Source Y runs up the shaft, Z is in the blade plane. Ignore the source's
	# stretch effects. The prop pivots and slides about the actual right palm.
	var w:Basis=current.weapon.basis
	var axe=Basis(FLIP*w.x,FLIP*w.y,-(FLIP*w.z)).orthonormalized()
	var r:Vector3=current.weapon.affine_inverse()*current.r_palm.origin
	var l:Vector3=current.weapon.affine_inverse()*current.l_palm.origin
	var grip=0.
	if name in ["Crit","Spell4","Spell1Windup_Upper"]:
		grip=1.-smoothstep(.16,.33,Vector2(l.x,l.z).length())
	var right:Transform3D=moves.world("Wrist_R")*sockets._R
	var slide=clampf(-.26-r.y*.55,-.30,.08)
	var gap=clampf((l.y-r.y)*scale_factor,-.30,.24)
	# During the leap the hands trade places. Ease the off hand out of IK
	# either side of the crossover instead of snapping it to the other grip.
	if name=="Spell4":
		var time=player.current_animation_position
		grip*=smoothstep(.018,.087,absf(time-.414))
	grip*=smoothstep(.035,.125,absf(gap))
	if gap<0.:slide=minf(slide,.15+gap*grip)
	var y=axe.y.y
	var clearance=right.origin.y+slide*y-.055
	var low=minf(clearance+.95*y-.18*absf(axe.z.y),clearance-.30*y)
	if low<0.:
		var lift=clampf(-low/maxf(.22,.95+slide if y<0. else .30-slide),0.,.98)
		var pitch=asin(clampf(y,-1.,1.))
		var flat=axe.y.slide(Vector3.UP).normalized()
		var angle=clampf(pitch+(-lift if y>0. else lift),-PI*.5,PI*.5)
		if flat.length_squared()>.5:
			var dir=flat*cos(angle)+Vector3.UP*sin(angle)
			axe=Basis(Quaternion(axe.y,dir))*axe
	if grip>0.:
		right=two_hands(right,axe,gap,grip)
	else:bend_dirs.clear()
	var pose=Transform3D(axe*Basis(Vector3.UP,.65),right.origin+axe.y*(slide-Equipment.AXE_OFFSET))
	offsets.append(right.affine_inverse()*pose)
	var palm=moves.world("Wrist_L").basis*moves.rest.Wrist_L.basis.inverse()*moves.hand_frame("_L")
	var finger:Vector3=current.l_middle.origin-current.l_hand.origin
	var curl=finger.angle_to(current.knuckle.origin-current.l_middle.origin)
	moves.curl("_L",palm.x,palm.y,lerpf(clampf(.60*curl,.07,.95),1.,grip))

func two_hands(right:Transform3D,axe:Basis,gap:float,weight:float)->Transform3D:
	var left:Transform3D=moves.world("Wrist_L")*sockets._L
	var rel={"_R":Transform3D(right.basis,Vector3.ZERO)*sockets._R.affine_inverse(),
		"_L":Transform3D(left.basis,axe.y*gap)*sockets._L.affine_inverse()}
	var origin=right.origin
	for iteration in 10:
		for side in ["_L","_R"]:
			var arm=origin+rel[side].origin-moves.world("Shoulder"+side).origin
			origin+=arm.limit_length(reach[side])-arm
	for side in ["_R","_L"]:
		var wrist="Wrist"+side
		var elbow="Elbow"+side
		var sh="Shoulder"+side
		# Preserve the source twist and elbow side. A fresh IK rotation from
		# bind pose would flip the upper arm as the axe passes overhead.
		var hand=moves.world(wrist)
		var goal=hand.origin.lerp(origin+rel[side].origin,weight)
		var start=moves.world(sh).origin
		var upper=moves.world(elbow).origin-start
		var lower=hand.origin-moves.world(elbow).origin
		var dir=(goal-start).normalized()
		var d=maxf(.001,goal.distance_to(start))
		var h=(upper.length_squared()-lower.length_squared()+d*d)/(2.*d)
		# Near full extension a tiny change in goal can invert the projected
		# elbow. Transport its original bend into the new arm direction.
		var from_dir=(hand.origin-start).normalized()
		var bend=upper.slide(from_dir)
		var pole=Quaternion(from_dir,dir)*bend.normalized()
		if bend_dirs.has(side):
			var prior:Vector3=bend_dirs[side].slide(dir).normalized()
			if prior.length_squared()>.5:
				pole=prior.slerp(pole,lerpf(1.,.16,weight))
		bend_dirs[side]=pole
		var joint=dir*h+pole*sqrt(maxf(0.,upper.length_squared()-h*h))
		var qa=Basis(Quaternion(upper.normalized(),joint.normalized()))*moves.world(sh).basis
		var qb=Basis(Quaternion(lower.normalized(),(goal-start-joint).normalized()))*moves.world(elbow).basis
		moves.pose.erase(elbow)
		moves.pose.erase(wrist)
		moves.rotate(sh,qa*moves.rest[sh].basis.inverse())
		moves.rotate(elbow,qb*moves.rest[elbow].basis.inverse())
		moves.rotate(wrist,hand.basis*moves.rest[wrist].basis.inverse())
	return moves.world("Wrist_R")*sockets._R

func bake_clip(name:String)->Animation:
	offsets.clear()
	bend_dirs.clear()
	var clip=super.bake_clip(name)
	if not clip:return null
	var p=clip.add_track(Animation.TYPE_POSITION_3D)
	var q=clip.add_track(Animation.TYPE_ROTATION_3D)
	for track in [p,q]:clip.track_set_path(track,"Skeleton3D/SwordMount/Sword/AxeGrip")
	for i in offsets.size():
		var time=clip.track_get_key_time(0,i)
		clip.position_track_insert_key(p,time,offsets[i].origin)
		clip.rotation_track_insert_key(q,time,offsets[i].basis.orthonormalized().get_rotation_quaternion())
	return clip
