extends "bake_leona.gd"
## godot --headless --path apps/game --script res://motion/bake_soraka.gd -- D:/download/soraka.glb
var staff_axis:Vector3
var toe_floor:float

func _initialize():
	output_name="soraka"
	super._initialize()

func source_joints()->Dictionary:
	# The source head is a direct child of the chest, without a separate neck.
	var joints={"Root":"root","hip":"hip","spine":"spine","chest":"Chest","neck":"Chest","head":"Head","weapon":"Weapon","knuckle":"L_Hand_Finger_Middle_b"}
	for side in ["L_","R_"]:
		var pre=side.to_lower()
		for part in ["Shoulder","UpArm","ForeArm","hand","thigh","Knee","foot","toe"]:
			joints[pre+part.to_lower()]=side+part
		for digit in ["Index","Middle","Pinky"]:
			joints[pre+digit.to_lower()]=side+("Hand_Finger_" if side=="L_" else "")+digit
	return joints

func skip_clip(name:String)->bool:
	return name=="Buffbones"

func set_timing(clip:Animation,name:String):
	clip.loop_mode=Animation.LOOP_LINEAR if name in ["Idle1","Idle2","Idle3","Idle4","Run","Channel","Dance"] else Animation.LOOP_NONE

func sample_source(time:float):
	# The free wrist turns ~150 degrees in the first 1/30 s. Spread that
	# transition over five samples and return to the source timing at 0.35 s.
	if player.current_animation in ["Spell3","Spell4"] and time<.35:
		if time<5./FPS:time*=.4
		else:time-=.05*(1.-smoothstep(5./FPS,.35,time))
	super.sample_source(time)

func calibrate(target:Node3D,side:String,pre:String):
	var f=(FLIP*(bind[pre+"middle"].origin-bind[pre+"hand"].origin)).normalized()
	var t=(FLIP*(bind[pre+"index"].origin-bind[pre+"pinky"].origin)).slide(f).normalized()
	hands[side]=Basis(t,f,t.cross(f))*moves.hand_frame(side).inverse()
	if side=="_R":
		var socket=target.get_node("Skeleton3D/SwordMount/Sword")
		staff_axis=moves.rest.Wrist_R.basis*socket.basis.y
	else:
		toe_floor=minf(current.l_toe.origin.y,current.r_toe.origin.y)
		# Bake the free hand's changing finger curl instead of the static shield grip.
		for k in fingers.keys():
			if k.ends_with("_L"):fingers.erase(k)

func sample_limbs(side:String,pre:String,right:bool,name:String):
	var turn:Basis=delta[pre+"hand"]*hands[side]
	if right:
		# Match the actual shaft direction, retaining the hand's twist about it.
		var axis:Vector3=FLIP*current.weapon.basis.y
		if name=="Death":
			# After release the source weapon flies away. Keep the preview prop low.
			var release=smoothstep(.25,.65,current.weapon.origin.distance_to(current.r_hand.origin))
			axis=axis.slerp(Vector3.RIGHT,release)
		turn=Basis(Quaternion((turn*staff_axis).normalized(),axis.normalized()))*turn
	moves.rotate("Wrist"+side,turn)
	if not right:
		var palm=turn*moves.hand_frame(side)
		var finger:Vector3=current.l_middle.origin-current.l_hand.origin
		var curl=finger.angle_to(current.knuckle.origin-current.l_middle.origin)
		moves.curl(side,palm.x,palm.y,clampf(curl*.57,.05,.85))

	# Solve a human ankle above the animated hoof contact. The source ankle
	# stays about 16 cm above the hoof even while standing on level ground.
	var ankle="Ankle"+side
	var foot=pre+"foot"
	var goal=FLIP*(current[foot].origin-bind.Root.origin)*scale_factor+moves.origin("Root_M")
	var foot_turn:Basis=delta[foot]
	var toe=foot_turn*(moves.origin("Toes"+side)-moves.origin(ankle))
	var lift=maxf(0.,current[pre+"toe"].origin.y-toe_floor-.007)*scale_factor
	goal.y=maxf(moves.origin(ankle).y,.014-toe.y)+lift
	var axis=FLIP*(current[foot].origin-current[pre+"thigh"].origin).normalized()
	var bend=(FLIP*(current[pre+"knee"].origin-current[pre+"thigh"].origin)).slide(axis)
	var forward=delta[pre+"thigh"]*Vector3.FORWARD
	moves.limb("Hip"+side,"Knee"+side,ankle,goal,(bend+forward*.08).normalized())
	moves.rotate(ankle,foot_turn)
	moves.rotate("Toes"+side,delta[pre+"toe"])

func sample_pose(name:String):
	delta.neck=delta.chest.slerp(delta.head,.45)
	super.sample_pose(name)
	var floor_delta=INF
	for side in ["_L","_R"]:
		floor_delta=minf(floor_delta,minf(moves.world("Ankle"+side).origin.y-moves.origin("Ankle"+side).y,moves.world("Toes"+side).origin.y-.014))
	if name=="Death":
		for bone in ["Head_M","Chest_M","Root_M"]:
			floor_delta=minf(floor_delta,moves.world(bone).origin.y-.13)
	var contact=minf(current.l_toe.origin.y,current.r_toe.origin.y)-toe_floor
	var lift=-minf(0.,floor_delta)-maxf(0.,floor_delta)*(1.-smoothstep(.018,.095,contact))
	for k in moves.pose:
		if k!="Dummy_Root":moves.pose[k].origin.y+=lift
