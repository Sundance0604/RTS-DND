extends "bake_leona.gd"
## node tools/prepare_akali.mjs D:/download/akali.glb
## godot --headless --path apps/game --script res://motion/bake_akali.gd -- .local/motion/akali-source.glb
## The empty hand controls are mapped using palm axes, never the projectile bones.
func _initialize():
	output_name="akali"
	super._initialize()

func source_joints()->Dictionary:
	var names={"Root":"Root","hip":"Pelvis","spine":"Spine1","chest":"Spine2","neck":"Neck","head":"Head"}
	var pairs={"shoulder":"Clavicle","uparm":"Shoulder","forearm":"Elbow","hand":"Hand","thigh":"Hip","knee":"KneeUpper","shin":"KneeLower","foot":"Foot","toe":"Toe","index":"Index1","pinky":"Pinky1","middle":"Middle1"}
	for pre in ["l_","r_"]:
		for k in pairs:names[pre+k]=pre.to_upper()+pairs[k]
	return names

func skip_clip(_name:String)->bool:
	return false

func set_timing(clip:Animation,name:String):
	var cycling=name.begins_with("Run_") or name.begins_with("Passive_Run_") or name in ["Idle1","Idle2","Idle3","Idle4","Passive_Idle","Channel","Joke_Loop","Taunt_loop","Dance"]
	clip.loop_mode=Animation.LOOP_LINEAR if cycling else Animation.LOOP_NONE

func calibrate(_target:Node3D,side:String,pre:String):
	var f=(FLIP*(bind[pre+"middle"].origin-bind[pre+"hand"].origin)).normalized()
	var t=(FLIP*(bind[pre+"index"].origin-bind[pre+"pinky"].origin)).slide(f).normalized()
	hands[side]=Basis(t,f,t.cross(f))*moves.hand_frame(side).inverse()
	for chain in [["Hip","Knee","thigh","knee"],["Knee","Ankle","shin","foot"]]:
		var a=moves.origin(chain[1]+side)-moves.origin(chain[0]+side)
		var b=FLIP*(bind[pre+chain[3]].origin-bind[pre+chain[2]].origin)
		corrections[chain[0]+side]=Basis(Quaternion(a.normalized(),b.normalized()))

func sample_limbs(side:String,pre:String,_right:bool,_name:String):
	moves.rotate("Wrist"+side,delta[pre+"hand"]*hands[side])
	# The source knee has two coincident joints. Read the shin below both.
	# Preserve the complete bend and twist on flips, even upside down.
	moves.rotate("Hip"+side,delta[pre+"thigh"]*corrections["Hip"+side])
	moves.rotate("Knee"+side,delta[pre+"shin"]*corrections["Knee"+side])
	moves.rotate("Ankle"+side,delta[pre+"foot"])
	moves.rotate("Toes"+side,delta[pre+"toe"])

func sample_pose(name:String):
	super.sample_pose(name)
	var floor_delta=INF
	for side in ["_L","_R"]:
		var foot=moves.world("Ankle"+side)
		var toe=moves.world("Toes"+side)
		var heel=foot.origin-foot.basis*moves.rest["Ankle"+side].basis.inverse()*Vector3.UP*.068
		floor_delta=minf(floor_delta,minf(heel.y,toe.origin.y-.014))
	if name=="Death":
		# When lying down the torso, head or shoulders can touch first.
		for bone in ["Head_M","Chest_M","Root_M","Shoulder_L","Shoulder_R"]:
			var radius=.085 if bone.begins_with("Shoulder") else .135
			floor_delta=minf(floor_delta,moves.world(bone).origin.y-radius)
	# Contact correction must leave jumps and dashes airborne.
	var contact=minf(current.l_foot.origin.y,current.r_foot.origin.y)
	var support=1.-smoothstep(.115,.20,contact)
	var lift=-minf(0.,floor_delta)-maxf(0.,floor_delta)*support
	if absf(lift)>.00001:
		for k in moves.pose:
			moves.pose[k].origin.y+=lift if k!="Dummy_Root" else 0.
