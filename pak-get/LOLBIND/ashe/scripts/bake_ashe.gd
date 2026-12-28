extends "bake_leona.gd"
## godot --headless --path apps/game --script res://motion/bake_ashe.gd -- <ashe.glb>
const Bow=preload("bow_string.gd")
const SHOTS=["Attack1","Attack2","Crit","Spell1","Spell2","Spell4"]
var mount:Transform3D
var reach={}
var marks:Array[Vector3]=[]
var release:float
var launch:Transform3D
var last_bow:Transform3D
var shot_hand:Transform3D
var prior={}
var start_frame:Basis
var start_arm:Vector3
var carry_push:=Vector3.ZERO

func _initialize():
	output_name="ashe"
	super._initialize()

func source_joints() -> Dictionary:
	var joints = {
		"Root": "root", "hip": "hip", "spine": "spine", "chest": "Chest",
		"neck": "Neck", "head": "head", "weapon": "Bow_01", "pull": "Bow_Pull",
	}
	var pairs = {
		"shoulder": "Shoulder", "uparm": "upArm", "forearm": "foreArm", "hand": "hand",
		"thigh": "thigh", "knee": "knee", "foot": "foot", "toe": "toe",
		"index": "Hand_Finger_Index_jnt", "middle": "Hand_Finger_Middle_jnt",
		"pinky": "Hand_Finger_Pinky_jnt",
	}
	for pre in ["L_", "R_"]:
		for key in pairs:
			joints[pre.to_lower() + key] = pre + pairs[key]
	return joints

func calibrate(target:Node3D,side:String,pre:String):
	var f=(FLIP*(bind[pre+"middle"].origin-bind[pre+"hand"].origin)).normalized()
	var t=(FLIP*(bind[pre+"index"].origin-bind[pre+"pinky"].origin)).slide(f).normalized()
	hands[side]=Basis(t,f,t.cross(f))*moves.hand_frame(side).inverse()
	reach[side]=moves.origin("Shoulder"+side).distance_to(moves.origin("Elbow"+side))+moves.origin("Elbow"+side).distance_to(moves.origin("Wrist"+side))-.002
	if side=="_R":
		var socket=target.get_node("Skeleton3D/SwordMount/Sword")
		mount=socket.transform*Equipment.bow_mount(moves.rig,socket)
	else:
		for key in fingers.keys():
			if key.ends_with("_L"):fingers.erase(key)

func sample_limbs(side:String,pre:String,_right:bool,_name:String):
	moves.rotate("Wrist"+side,delta[pre+"hand"]*hands[side])
	sample_legs(side,pre)

func set_timing(clip:Animation,name:String):
	var cycle=name.begins_with("Idle") or name in ["Run","Run2","Run3","Channel","Dance"]
	clip.loop_mode=Animation.LOOP_LINEAR if cycle else Animation.LOOP_NONE

func sample_pose(name:String):
	super.sample_pose(name)
	var time=player.current_animation_position
	var pull:Vector3=current.weapon.affine_inverse()*current.pull.origin
	# Bow_Pull travels from 18 cm to 61 cm. Keep the original release
	# timing, but don't treat vibration or a few cm of running sway as a shot.
	var full=.61
	if name in ["Spell1","Spell1_In"]:full=.665
	if name=="Spell2":full=.43
	var draw=clampf((pull.x-.18)/(full-.18),0.,1.)
	if name.begins_with("Run") or name=="Idle5":draw=0.
	if name=="Joke" and time>3.77:draw=0.
	if name=="Spell1" and time<.25:draw=1.
	if name in SHOTS and release<0. and draw<.22 and not marks.is_empty():
		release=time
		launch=last_bow*Bow.arrow_pose(Vector3(marks.back().y,Bow.OFFSET,Bow.HEIGHT))
	if release<0. and name in SHOTS:draw=1.
	var elapsed=time-release if release>=0. else INF
	if elapsed<.30:draw=0.
	var follow=1.-smoothstep(.05,.30,elapsed)
	var aim=maxf(smoothstep(.03,.83,draw),follow)
	if name=="Idle2":aim=maxf(aim,smoothstep(.10,.34,draw))
	var hook=maxf(smoothstep(.0,.12,draw),follow)
	var nocked=smoothstep(.0,.12,draw)
	if release>=0. and name!="Spell1":
		aim=maxf(aim,smoothstep(1.21,1.72,time))
	if name=="Spell1_In":aim=1.
	var source:Basis=current.weapon.basis
	var frame=Basis(FLIP*source.x,FLIP*source.z,FLIP*source.y).orthonormalized()
	var up=Vector3.UP.slide(frame.x).normalized()
	if up.length_squared()>.5:
		frame=frame.slerp(Basis(frame.x,up.cross(frame.x),up),aim*.65)
	if name=="Spell1_In":
		# Keep the string in front of the draw shoulder through the fast
		# wind-up. The source swings the bow through almost 90 degrees.
		var start=Vector3(-.06,.18,1.).normalized()
		var vertical=Vector3.UP.slide(start).normalized()
		var raised=Basis(start,vertical.cross(start),vertical)
		frame=raised.slerp(frame,smoothstep(.08,.33,time))
	var head=moves.world("Head_M").origin
	var shoulder=moves.world("Shoulder_R").origin
	var rw=moves.world("Wrist_R").origin
	# For the tumble and exaggerated prop spins, carry the rigid longbow
	# outboard of the shoulder rather than swinging it through the head.
	var carry=0.
	if name=="Idle2":
		# Tip the lower limb out ahead of the knees as the archer looks down.
		var tilt=.29*smoothstep(2.5,3.,time)*(1.-smoothstep(3.74,4.18,time))
		tilt+=.042*smoothstep(.88,1.18,time)*(1.-smoothstep(1.30,1.69,time))
		frame=frame*Basis(Vector3.UP,tilt)
	if name=="Death":
		if marks.is_empty():
			start_frame=frame
			start_arm=rw-shoulder
		frame=start_frame
		rw=shoulder+start_arm
		carry=smoothstep(.03,.39,time)
	elif name=="Joke":carry=smoothstep(3.70,4.03,time)*(1.-smoothstep(8.32,8.85,time))
	elif name=="Idle5":carry=smoothstep(.1,.6,time)*(1.-smoothstep(5.13,5.82,time))
	if carry>0.:
		var travel=Vector3(-.36,-.18,-.31)
		var carry_axis=Vector3(.99,.1,.07).normalized()
		var carry_up=Vector3.UP.slide(carry_axis).normalized()
		if name=="Death":
			carry_axis=Vector3(.65,.76,.0).normalized()
			carry_up=Vector3.BACK
			travel=Vector3(-.48,-.08,-.14)
		if name=="Death":
			var upright=Vector3(.92,0.,.39).normalized()
			var transit=Basis(upright,Vector3.UP.cross(upright),Vector3.UP)
			frame=start_frame.slerp(transit,smoothstep(0.,.41,time))
			frame=frame.slerp(Basis(carry_axis,carry_up.cross(carry_axis),carry_up),smoothstep(.43,.96,time))
		else:frame=frame.slerp(Basis(carry_axis,carry_up.cross(carry_axis),carry_up),carry)
		rw=rw.lerp(shoulder+travel,carry)
		if name=="Death":
			# Sweep around the chest before lowering the bow to the ground.
			rw-=Vector3.BACK*.22*smoothstep(.02,.18,time)*(1.-smoothstep(.24,.55,time))
	var wr=mount.affine_inverse()
	var lateral=frame.y
	var height=frame.z
	# Place the shot line on the draw-hand side of the face, above the
	# bracer. Solve the actual bow-arm reach before setting the draw length.
	var anchor=head+lateral*.146-height*.064-frame.x*.105
	var controlled=name in SHOTS or name in ["Channel","Channel_Wndup","Spell1_In"]
	var left_shoulder=moves.world("Shoulder_L").origin
	var scale=reach._L/.507
	var outward=Vector3.UP.cross(frame.x).normalized()
	var back=frame.x.slide(Vector3.UP).normalized()
	var source_y=(FLIP*(current.l_forearm.origin-current.l_uparm.origin)).y
	var low=clampf(-.039+.18*source_y,-.066,-.026)*scale
	if controlled:
		# A head-only anchor puts the target wrist almost directly above
		# its shoulder. Set the draw in shoulder space so the elbow can
		# pass behind the wrist instead of swinging up beside the face.
		var rest_wrist=left_shoulder+scale*(back*.022+outward*.104+Vector3.UP*(.053+source_y*.23))
		var finger=frame*Vector3(.117,.061,-.009)*scale
		anchor=rest_wrist-finger
		var clearance=(anchor-head).dot(outward)
		anchor+=outward*maxf(.148-clearance,0.)
	if name=="Spell1":
		# During the crouch the long lower limb must clear the forward thigh.
		var crouch=smoothstep(.37,.68,time)*(1.-smoothstep(1.2,1.52,time))
		anchor=anchor.lerp(head+lateral*.146-height*.064-frame.x*.105,crouch)
	var goal=anchor+frame*(wr.origin-Vector3(0.,Bow.OFFSET,Bow.HEIGHT))
	var side=(goal-shoulder).slide(frame.x).limit_length(reach._R*.80)
	var along=sqrt(maxf(.001,reach._R*reach._R-side.length_squared()))
	var extended=shoulder+side-frame.x*along
	var target=clear_bow(rw.lerp(extended,aim),frame,draw,aim)
	var wrist_basis=frame*wr.basis
	solve_arm("_R",target,wrist_basis,frame*Vector3(.1,-.9,-.6),aim)
	var bow=moves.world("Wrist_R")*mount
	var depth=clampf((anchor-bow.origin).dot(frame.x),.37,.70)
	var x=lerpf(Bow.REST,depth,draw)
	if draw<.8:
		var chest=bow.affine_inverse()*moves.world("Chest_M").origin
		if chest.x>.2:
			var limit=chest.x-sqrt(maxf(0.,.195*.195-pow(chest.y-Bow.OFFSET,2)))
			x=lerpf(x,clampf(limit,Bow.REST,x),1.-smoothstep(.57,.8,draw))
	var anchor_x=lerpf(x,depth+.075*smoothstep(0.,.10,elapsed),follow)
	var pinch=bow*Vector3(anchor_x,Bow.OFFSET,Bow.HEIGHT)
	pinch+=lateral*follow*.055*smoothstep(0.,.09,elapsed)
	var left=moves.world("Wrist_L")
	var f=Vector3(-1.,-.10,0.).normalized()
	var hand=frame*Basis(Vector3.BACK,f,Vector3.BACK.cross(f))
	var turn=hand*moves.hand_frame("_L").inverse()
	var basis=left.basis.slerp(turn*moves.rest.Wrist_L.basis,hook)
	var curl=lerpf(.35,.84,hook)*(1.-.85*smoothstep(0.,.047,elapsed)*follow)
	# Measure the contact on this body, using the bent distal joints, not
	# the last phalange's pivot plus an arbitrary world-space distance.
	moves.pose.Wrist_L=Transform3D(basis,left.origin)
	var contact=pose_fingers(curl,hook)
	var wanted=pinch-(contact-left.origin)
	var free=left.origin
	var local=bow.affine_inverse()*free
	var guard=(1.-smoothstep(.15,.35,absf(local.x-.05)))*(1.-smoothstep(.48,.85,absf(local.z)))
	free+=lateral*maxf(0.,.215-local.y)*guard*(1.-smoothstep(.36,.80,absf(local.z)))
	free+=frame.x*maxf(0.,.236-local.x)*guard
	if controlled and release>=0.:
		# Keep a short follow-through, then bring the hand forward to nock.
		# The original overhead flourish overextends this longer forearm.
		var ready=.59 if name=="Spell1" else 1.60
		var recover=smoothstep(release+.18,ready,time)
		var arc=sin(PI*recover)
		var local_hand=Vector3(.149+.108*arc,lerpf(.062,-.055,recover),lerpf(.061,-.265,recover))
		free=left_shoulder+local_hand*scale
		if name=="Spell2":
			var away=smoothstep(.74,.97,time)*(1.-smoothstep(1.37,1.66,time))
			free=free.lerp(bow*Vector3(.345,.075,.36),away)
		var approach=smoothstep(ready-.16,ready+.04,time)
		free=free.lerp(wanted,approach)
		basis=turn*moves.rest.Wrist_L.basis
		if elapsed>.02:
			# Relax the hand on the return without inheriting the source
			# overhead wrist roll (it crosses a half-turn during recovery).
			var relaxed=Basis(Vector3.RIGHT,-.30)*Basis(Vector3.UP,-.18)
			var loose=relaxed*Basis(Vector3.UP,Vector3.FORWARD,Vector3.LEFT)
			basis=basis.slerp(loose*moves.hand_frame("_L").inverse()*moves.rest.Wrist_L.basis,arc*.65)
	if name=="Death":
		free=free.lerp(moves.world("Shoulder_L").origin+Vector3(.35,0.,.22),carry)
	if name=="Idle4":
		free=free.lerp(bow*Vector3(.27,.24,.09),smoothstep(.01,.16,time)*(1.-smoothstep(.27,.48,time)))
	if controlled and release<0.:
		shot_hand=Transform3D(basis,wanted-left_shoulder)
	if controlled and elapsed<.30:
		var after=smoothstep(0.,.14,elapsed)
		wanted=left_shoulder+shot_hand.origin+scale*after*Vector3(.037,0.,.038)
		basis=shot_hand.basis.slerp(basis,smoothstep(.06,.34,elapsed))
	var dest=free.lerp(wanted,hook)
	var pole=frame*Vector3(1.,lerpf(1.13,.31,aim),.16)
	var guided=controlled and (hook>.01 or release>=0.)
	if guided:
		var level=low-.09*(1.-maxf(smoothstep(.15,.86,draw),follow))
		pole=low_pole(dest-left_shoulder,level)
	solve_arm("_L",dest,basis,pole,1. if guided else maxf(hook,guard*.68),guided)
	contact=pose_fingers(curl,hook)
	if nocked>.98 and follow<.01:
		x=clampf((contact-bow.origin).dot(frame.x),Bow.REST,.72)
	marks.append(Vector3(draw,x,nocked))
	last_bow=bow

func pose_fingers(amount:float,hook:float)->Vector3:
	var wrist=moves.world("Wrist_L")
	var palm=wrist.basis*moves.rest.Wrist_L.basis.inverse()*moves.hand_frame("_L")
	var point=Vector3.ZERO
	for digit in ["Index","Middle","Ring","Pinky","Thumb"]:
		var tip=Vector3.ZERO
		for i in range(1,4):
			var key=digit+"Finger"+str(i)+"_L"
			moves.pose.erase(key)
			var tr=moves.world(key)
			var axis=palm.x
			var angle=[0.,.63,1.59,.69][i]*amount
			if digit=="Thumb":
				angle=.25+.20*hook
				axis=palm.y
				if i>=2:
					tr.basis=Basis(palm.z,.29*hook)*tr.basis
			elif digit in ["Pinky","Ring"]:angle*=1.22
			tr.basis=Basis(axis,angle)*tr.basis
			moves.pose[key]=tr
			moves.moving[key]=true
			if i==2:tip=tr.origin
			if i==3 and digit in ["Index","Middle"]:point+=tip.lerp(tr.origin,.76)*.5
	return point+palm.z*.006

# Keep the longer BG3 bow clear of the body. Work in the bow's perpendicular
# plane so an axial translation cannot hide a penetrating limb.
func clear_bow(target:Vector3,frame:Basis,draw:float,aim:float)->Vector3:
	var sh=moves.world("Shoulder_R").origin
	var start=target
	var back=frame.x
	var transverse=frame.y
	var wrist=frame*mount.affine_inverse().origin
	var centres=[]
	for row in [["Head_M",.167],["Neck_M",.113],["Chest_M",.195],["Spine2_M",.161],["Spine1_M",.145],["Root_M",.157]]:
		centres.append([moves.world(row[0]).origin,row[1]])
	for side in ["_L","_R"]:
		var hip=moves.world("Hip"+side).origin
		var knee=moves.world("Knee"+side).origin
		for i in 4:centres.append([hip.lerp(knee,i/3.),.14])
	target+=carry_push*.82*(1.-aim)
	var string_x=lerpf(Bow.REST,.65,draw)
	for step in 5:
		var origin=target-wrist
		var max_push=0.
		var push=Vector3.ZERO
		for row in centres:
			var p:Vector3=row[0]-origin
			var z=absf(p.dot(frame.z))
			if z>1.:continue
			var x=p.dot(back)
			var y=p.dot(transverse)-.011
			var a=lerpf(-.026,.05,smoothstep(.35,.84,z))
			var b=lerpf(string_x,Bow.REST,minf(1.,z/.86))
			var dx=clampf(x,a,b)-x
			var dist=sqrt(dx*dx+y*y)
			var amount=row[1]-dist
			if amount<=max_push:continue
			var dir=back*dx-transverse*y
			if dist<.001:dir=-back
			max_push=amount
			push=dir.normalized()*amount
		if max_push<=0.:break
		target=sh+(target+push-sh).limit_length(reach._R)
	carry_push=(target-start).limit_length(.23)*(1.-aim)
	return start.lerp(target,1.-smoothstep(.55,1.,aim))

func smoothing_passes(bone:String)->int:
	# Filtering the arm chains independently after solving them causes a
	# one-frame separation between the fingers and the nock at release.
	if bone.begins_with("Wrist") or bone.begins_with("Shoulder") or bone.begins_with("Elbow") or bone.begins_with("Scapula"):return 0
	return 2

# The elbow lies on a circle perpendicular to the shoulder-wrist line.
# Intersect it with a horizontal plane, choosing the rear/outward branch.
func low_pole(offset:Vector3,level:float)->Vector3:
	var a=moves.origin("Elbow_L").distance_to(moves.origin("Shoulder_L"))
	var b=moves.origin("Wrist_L").distance_to(moves.origin("Elbow_L"))
	var d=clampf(offset.length(),.07,reach._L)
	var dir=offset.normalized()
	var h=(a*a-b*b+d*d)/(2.*d)
	var radius=sqrt(maxf(.00001,a*a-h*h))
	var up=Vector3.UP.slide(dir)
	var side=dir.cross(Vector3.UP).normalized()
	var w=clampf((level-h*dir.y)/maxf(.001,radius*up.length()),-.995,.995)
	if side.length_squared()<.5:side=Vector3.RIGHT
	return up.normalized()*w+side*sqrt(1.-w*w)

func solve_arm(side:String,goal:Vector3,wrist:Basis,pole:Vector3,amount:float,low_draw:=false):
	var a="Shoulder"+side
	var b="Elbow"+side
	var c="Wrist"+side
	var origin=moves.world(a).origin
	var arm=moves.world(b).origin-origin
	var lower=moves.world(c).origin-moves.world(b).origin
	var dir=(goal-origin).normalized()
	var d=clampf(goal.distance_to(origin),maxf(.070,absf(arm.length()-lower.length())+.005),reach[side])
	var h=(arm.length_squared()-lower.length_squared()+d*d)/(2.*d)
	var orig=(arm+lower).normalized()
	var bend=Quaternion(orig,dir)*arm.slide(orig).normalized()
	var bias=pole.slide(dir).normalized()
	if bend.length_squared()<.5:bend=bias
	bend=bend.slerp(bias,amount)
	if prior.has(side):
		var last:Vector3=prior[side].slide(dir).normalized()
		if last.length_squared()>.5:
			var limit=.135 if low_draw else .31
			bend=last.slerp(bend,minf(.40,limit/maxf(.001,last.angle_to(bend))))
	prior[side]=bend
	var joint=dir*h+bend*sqrt(maxf(0.,arm.length_squared()-h*h))
	var upper_b=Basis(Quaternion(arm.normalized(),joint.normalized()))*moves.world(a).basis
	var lower_b=Basis(Quaternion(lower.normalized(),(dir*d-joint).normalized()))*moves.world(b).basis
	moves.pose.erase(b)
	moves.pose.erase(c)
	moves.rotate(a,upper_b*moves.rest[a].basis.inverse())
	moves.rotate(b,lower_b*moves.rest[b].basis.inverse())
	moves.rotate(c,wrist*moves.rest[c].basis.inverse())

func bake_clip(name:String)->Animation:
	marks.clear()
	prior.clear()
	carry_push=Vector3.ZERO
	release=-1.
	var clip=super.bake_clip(name)
	if not clip:return null
	# Only smooth free movement. Keep solved contact keys and release timing.
	for i in clip.get_track_count():
		if clip.track_get_type(i)!=Animation.TYPE_ROTATION_3D:continue
		var bone=String(clip.track_get_path(i).get_subname(0))
		if smoothing_passes(bone)>0:continue
		for pass_id in 4:
			for j in range(1,marks.size()-1):
				if marks[j].x>.78:continue
				var q:Quaternion=clip.track_get_key_value(i,j)
				var a:Quaternion=clip.track_get_key_value(i,j-1)
				var b:Quaternion=clip.track_get_key_value(i,j+1)
				var peak=maxf(q.angle_to(a),q.angle_to(b))
				if peak>.29:clip.track_set_key_value(i,j,q.slerp(a.slerp(b,.5),.57*smoothstep(.29,.94,peak)))
	var track=clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(track,"Skeleton3D/BowDraw")
	for i in marks.size():
		clip.position_track_insert_key(track,clip.track_get_key_time(0,i),marks[i])
	if release>=0.:
		clip.set_meta("release",release)
		clip.set_meta("launch",launch)
	return clip
