extends RefCounted
## Sample in model space (metres, -Z forward). Only local bone keys are saved.
const B = preload("res://encounter/balance.gd")
const NAMES = ["Stand", "Walk", "Attack", "Block", "Hit"]
const LENGTH = [3.2, 0.92, B.ATTACK_DURATION, 1.04, 0.58]
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
var rig:Skeleton3D
var rest := {}
var pose := {}
var parents := {}
var moving := {}

func setup(s:Skeleton3D) -> void:
	rig=s
	for i in s.get_bone_count():
		var key=String(s.get_bone_name(i))
		rest[key]=s.get_bone_global_rest(i)
		var p=s.get_bone_parent(i)
		parents[key]=String(s.get_bone_name(p)) if p>=0 else ""
	pose=rest.duplicate()

func origin(key:String)->Vector3:
	return rest[key].origin

func world(key:String)->Transform3D:
	if not pose.has(key):
		var p=parents[key]
		pose[key]=world(p)*rest[p].affine_inverse()*rest[key] if p!="" else rest[key]
	return pose[key]

func rotate(key:String,delta:Basis)->void:
	var t=world(key)
	t.basis=(delta*rest[key].basis).orthonormalized()
	pose[key]=t
	moving[key]=true

func local(key:String)->Transform3D:
	var p=parents[key]
	return world(p).affine_inverse()*world(key)

# Analytic two-link IK keeps the feet planted and preserves the source limb lengths.
func limb(a:String,b:String,c:String,goal:Vector3,pole:Vector3,soft:=true)->void:
	var start=world(a).origin
	var ab=origin(b)-origin(a)
	var bc=origin(c)-origin(b)
	var axis=(goal-start).normalized()
	var reach=ab.length()+bc.length()-.0005
	var d=maxf(start.distance_to(goal),absf(ab.length()-bc.length())+.001)
	# Ease into a straight arm instead of locking the elbow for one frame.
	if soft and a.begins_with("Shoulder") and d>reach-.055:
		d=reach-.055*exp(-(d-reach+.055)/.055)
	d=minf(d,reach)
	var h=(ab.length_squared()-bc.length_squared()+d*d)/(2*d)
	var bend=pole.slide(axis).normalized()
	var elbow=axis*h+bend*sqrt(maxf(0,ab.length_squared()-h*h))
	var qa=Quaternion(ab.normalized(),elbow.normalized())
	var qb=Quaternion((qa*bc).normalized(),(axis*d-elbow).normalized())*qa
	rotate(a,Basis(qa))
	rotate(b,Basis(qb))

func hand_frame(side:String)->Basis:
	var fingers=(origin("MiddleFinger1"+side)-origin("Wrist"+side)).normalized()
	var thumb=(origin("IndexFinger1"+side)-origin("PinkyFinger1"+side)).slide(fingers).normalized()
	return Basis(thumb,fingers,thumb.cross(fingers)).orthonormalized()

func socket(side:String)->Transform3D:
	var frame=hand_frame(side)
	var centre=origin("Wrist"+side)+frame.y*.079+frame.z*(-.035 if side=="_R" else .035)
	# Local Y runs down the blade, local -Z is the front of the buckler.
	var basis=Basis(-frame.z,frame.x,-frame.y)
	if side=="_R": basis=basis*Basis(X,-.54)
	return rest["Wrist"+side].affine_inverse()*Transform3D(basis,centre)

func grip(side:String,azimuth:float,altitude:float)->void:
	var phi=altitude+.54 if side=="_R" else altitude
	var turn=Basis(Y,-azimuth)
	var thumb=turn*Vector3(0,sin(phi),-cos(phi))
	var fingers=turn*Vector3(0,-cos(phi),-sin(phi))
	var frame=Basis(thumb,fingers,thumb.cross(fingers))
	rotate("Wrist"+side,frame*hand_frame(side).inverse())
	curl(side,thumb,fingers)

func curl(side:String,thumb:Vector3,fingers:Vector3,amount:=1.)->void:
	for digit in ["Index","Middle","Ring","Pinky","Thumb"]:
		for j in range(1,4):
			var key=digit+"Finger"+str(j)+side
			var t=world(key)
			var bend=[0.,.98,1.33,.72][j] if digit!="Thumb" else .32
			var axis=thumb if digit!="Thumb" else fingers
			t.basis=Basis(axis,amount*bend*(-1 if side=="_R" else 1))*t.basis
			pose[key]=t
			moving[key]=true

func sample(which:int,time:float)->void:
	pose.clear()
	var t=time/float(LENGTH[which])
	var breath=sin(TAU*t) if which==0 else 0.
	var walking=which==1
	var stride=sin(TAU*t) if walking else 0.
	var a=time/B.DAMAGE_POINT
	var b=(time-B.DAMAGE_POINT)/B.BACKSWING
	var loadup=smoothstep(0,.58,a)-smoothstep(.60,1.,a) if which==2 else 0.
	var lunge=smoothstep(.54,1.,a)-smoothstep(.10,1.,b) if which==2 else 0.
	var follow=smoothstep(.90,1.24,a)-smoothstep(.37,1.,b) if which==2 else 0.
	var block=smoothstep(.0,.22,t)-smoothstep(.68,1.,t) if which==3 else 0.
	var shock=smoothstep(.18,.26,t)-smoothstep(.26,.46,t) if which==3 else 0.
	var flinch=smoothstep(0,.24,t)-smoothstep(.24,.88,t) if which==4 else 0.
	var settle=smoothstep(.23,.6,t)-smoothstep(.6,1.,t) if which==4 else 0.
	var spin=.13+.14*(cos(t*TAU) if walking else 0.)+.66*loadup-.73*lunge-.33*follow+.34*block-.36*flinch
	var lean=-.075-.018*breath-.13*lunge-.13*block+.32*flinch-.13*settle
	var hips=origin("Root_M")
	hips+=Vector3(.022*stride-.025*loadup+.052*block,-.045+.009*breath-.04*loadup-.045*lunge-.069*block-.035*flinch-.041*settle,.064*loadup-.116*lunge-.047*block+.112*flinch)
	if walking:
		hips.y=origin("Root_M").y-.03232-.035*pow(cos(t*TAU),2)
		hips.z=-.024
	rotate("Root_M",Basis(Y,spin*.28))
	pose["Root_M"]=Transform3D(pose["Root_M"].basis,hips)
	for pair in [["Spine1_M",.45],["Spine2_M",.73],["Chest_M",1.]]:
		rotate(pair[0],Basis(Y,spin*pair[1])*Basis(X,lean*pair[1])*Basis(Z,.09*flinch-.065*follow))
	rotate("Neck_M",Basis(Y,spin*.62)*Basis(X,.55*lean))
	rotate("Head_M",Basis(Y,spin*.14)*Basis(X,-.07+.022*breath+.39*flinch-.09*block))
	for s in [-1,1]:
		var side="_R" if s<0 else "_L"
		var ankle=Vector3(s*.170,origin("Ankle"+side).y+.00207,.047-s*.162)
		var pitch=0.
		if walking:
			var phase=fposmod(t+(.5 if s<0 else 0.),1.)
			var air=maxf(0,(phase-.5)*2)
			ankle.x=s*.104
			ankle.z=.042+(-.207+.828*phase if phase<=.5 else .207-.414*smoothstep(0,1,air))
			ankle.y+=.098*sin(PI*air)
			pitch=-.42*sin(PI*air)*cos(PI*air)
		limb("Hip"+side,"Knee"+side,"Ankle"+side,ankle,Vector3(s*.34,0,-1))
		rotate("Ankle"+side,Basis(Y,-s*(.09 if walking else (.5 if s<0 else .12)))*Basis(X,pitch))
	arms(hips,breath,stride,loadup,lunge,follow,block,shock,flinch,walking,t)

func arms(hips:Vector3,breath:float,stride:float,loadup:float,lunge:float,follow:float,block:float,shock:float,flinch:float,walking:bool,t:float)->void:
	# Targets are relative to the moving pelvis, in world axes.
	var sword_arm=Vector3(-.33,.126,-.286)+Vector3(0,.015,-.018)*breath
	sword_arm+=Vector3(-.11,.425,.37)*loadup+Vector3(.265,.112,-.31)*lunge+Vector3(.185,-.136,.093)*follow
	sword_arm+=Vector3(-.056,.079,.155)*block+Vector3(-.18,-.115,.192)*flinch
	var guard_arm=Vector3(.262,.185,-.298)+Vector3(.071,-.085,.22)*lunge
	guard_arm+=Vector3(-.238,.23,-.115)*block+Vector3(0,.0,.106)*shock+Vector3(.132,.06,.143)*flinch
	if walking:
		sword_arm+=Vector3(-.013,-.073,-.117*cos(t*TAU))
		guard_arm+=Vector3(0,-.084,.098*cos(t*TAU))
	limb("Shoulder_R","Elbow_R","Wrist_R",hips+sword_arm,Vector3(-1,-1,.38))
	limb("Shoulder_L","Elbow_L","Wrist_L",hips+guard_arm,Vector3(1,-1,.35))
	grip("_R",-.18-1.54*loadup+.26*lunge+.92*follow-.67*flinch,.43+.04*breath+.16*loadup-.48*lunge-.61*follow+.46*block-.95*flinch+.18*stride)
	grip("_L",.13-.15*block+.36*flinch,1.32+.22*block-.26*shock)

func bake(which:int)->Animation:
	var clip=Animation.new()
	clip.resource_name=NAMES[which]
	clip.length=LENGTH[which]
	clip.loop_mode=Animation.LOOP_LINEAR if which<2 else Animation.LOOP_NONE
	clip.step=1./60.
	sample(which,0.)
	var p=clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(p,"Skeleton3D:Root_M")
	var tracks={}
	var previous={}
	for key in moving:
		var i=clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(i,"Skeleton3D:"+key)
		tracks[key]=i
	var frames=ceili(clip.length*60.)
	var times=[]
	for j in frames+1: times.append(clip.length*j/frames)
	if which==2:
		times.append(B.DAMAGE_POINT)
		times.sort()
		clip.add_marker("impact",B.DAMAGE_POINT)
	for time in times:
		sample(which,time)
		clip.position_track_insert_key(p,time,local("Root_M").origin)
		for key in tracks:
			var q=local(key).basis.orthonormalized().get_rotation_quaternion()
			if previous.has(key) and previous[key].dot(q)<0: q=-q
			clip.rotation_track_insert_key(tracks[key],time,q)
			previous[key]=q
	return clip
