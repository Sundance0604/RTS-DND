extends "moves.gd"
## Non-shield poses use the same 82 joints, finger chains and palm origins as Moves.
const Gear=preload("equipment.gd")
const HAND_GAP=.24
var style:int
var sockets={}
var reach={}

func library(s:Skeleton3D,kind:int)->AnimationLibrary:
	setup(s)
	style=kind
	for side in ["_R","_L"]:
		sockets[side]=socket(side)
		reach[side]=origin("Shoulder"+side).distance_to(origin("Elbow"+side))+origin("Elbow"+side).distance_to(origin("Wrist"+side))-.004
	var lib=AnimationLibrary.new()
	for i in NAMES.size():
		lib.add_animation(NAMES[i],bake(i))
	return lib

func arms(hips:Vector3,breath:float,stride:float,loadup:float,lunge:float,follow:float,block:float,shock:float,flinch:float,_walking:bool,_t:float)->void:
	var sway=Vector3(0,.014*breath-.025*flinch,.085*stride+.10*flinch)
	if style==Gear.HEAVY:
		var center=hips+Vector3(-.105,.24,-.37)+sway*.54
		center+=Vector3(-.13,.27,.11)*loadup+Vector3(.055,.035,-.12)*lunge+Vector3(.17,-.09,.04)*follow
		center+=Vector3(.07,.18,-.06)*block+Z*.08*shock
		var yaw=.77-1.7*loadup-.54*lunge+.91*follow+.6*block
		var pitch=.78+.70*loadup-.70*lunge-.4*follow-.6*block
		two_hands(center,Basis(Y,-yaw)*Basis(X,pitch-PI*.5))
	elif style==Gear.STAFF:
		var wand=hips+Vector3(-.34,.23,-.26)+sway*.65
		wand+=Vector3(-.08,.19,.06)*loadup+Vector3(.135,.13,-.32)*lunge+Vector3(.09,.02,0)*follow
		wand+=Vector3(.18,.16,-.12)*block
		limb("Shoulder_R","Elbow_R","Wrist_R",wand,Vector3(-1,-1,.35))
		grip("_R",-.10+.3*lunge+.8*block,1.36+.19*loadup-1.13*lunge-.4*follow-.6*block)
		var palm=hips+Vector3(.29,.08,-.18)-sway
		palm+=Vector3(-.08,.21,-.24)*lunge+Vector3(-.04,.32,-.35)*block
		limb("Shoulder_L","Elbow_L","Wrist_L",palm,Vector3(1,-1,.35))
		var fingers=Vector3(.4,-.96+.83*lunge+1.7*block,-.6).normalized()
		var thumb=Vector3(-1,.1,0).slide(fingers).normalized()
		rotate("Wrist_L",Basis(thumb,fingers,thumb.cross(fingers))*hand_frame("_L").inverse())
		curl("_L",thumb,fingers,.23-.16*block-.12*lunge)
	else:
		var main=hips+Vector3(-.34,.145,-.25)+sway
		main+=Vector3(-.12,.21,.23)*loadup+Vector3(.27,.17,-.32)*lunge+Vector3(.16,.05,.04)*follow
		var off=hips+Vector3(.31,.22,-.34)-sway
		off+=Vector3(-.19,.14,-.11)*block+Vector3(.11,-.09,.26)*lunge+Z*.11*shock
		limb("Shoulder_R","Elbow_R","Wrist_R",main,Vector3(-1,-1,.35))
		limb("Shoulder_L","Elbow_L","Wrist_L",off,Vector3(1,-1,.35))
		grip("_R",-.68-.77*loadup+1.18*lunge,-.35+.53*loadup+.51*lunge+1.4*block)
		grip("_L",.42-1.6*block,.12+.6*block-.7*lunge)

func two_hands(center:Vector3,axis:Basis)->void:
	# Keep a rigid separation along the actual axe shaft. Move the shared
	# grip into the intersection of both reach spheres before solving the elbows.
	var wrists={}
	for side in ["_R","_L"]:
		var signum=-1. if side=="_R" else 1.
		var grip_pose=Transform3D(axis*Basis(Y,-signum*.65),axis.y*HAND_GAP*.5*signum)
		wrists[side]=grip_pose*sockets[side].affine_inverse()
	for iteration in 8:
		for side in wrists:
			var shoulder=world("Shoulder"+side).origin
			var arm=center+wrists[side].origin-shoulder
			center+=arm.limit_length(reach[side])-arm
	for side in wrists:
		var signum=-1. if side=="_R" else 1.
		var goal=center+wrists[side].origin
		limb("Shoulder"+side,"Elbow"+side,"Wrist"+side,goal,Vector3(signum,-1,.37),false)
		var turn=wrists[side].basis*rest["Wrist"+side].basis.inverse()
		rotate("Wrist"+side,turn)
		var palm=turn*hand_frame(side)
		curl(side,palm.x,palm.y)
