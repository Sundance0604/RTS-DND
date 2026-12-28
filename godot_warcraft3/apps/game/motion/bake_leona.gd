extends SceneTree
## Offline retarget for the supplied Leona GLB. No source meshes are saved.
## godot --headless --path apps/game --script res://motion/bake_leona.gd -- D:/download/leona.glb
const Moves=preload("moves.gd")
const Male=preload("himbo.gd")
const Equipment=preload("equipment.gd")
const DIR="res://../../.local/motion/"
const FLIP=Basis(Vector3.RIGHT,Vector3.UP,Vector3.FORWARD)
const BODY={"Root_M":"hip","Spine1_M":"spine","Spine2_M":"spine","Chest_M":"chest","Neck_M":"neck","Head_M":"head"}
const LOOPS=["Idle1","Idle2","Idle3","Spell2_Idle","Run","Spell2_Run","Channel","Dance"]
const FPS=60.0
var src:Skeleton3D
var player:AnimationPlayer
var ids={}
var bind={}
var current={}
var delta={}
var moves=Moves.new()
var scale_factor:float
var hands={}
var fingers={}
var corrections={}
var folder=ProjectSettings.globalize_path(DIR).simplify_path()
var output_name="leona"
var sample_rate=FPS

func _initialize():
	call_deferred("run")

func read_source(path:String):
	var gltf=GLTFDocument.new()
	var state=GLTFState.new()
	if gltf.append_from_file(path,state)!=OK:return null
	return gltf.generate_scene(state,FPS)

func run():
	var args=OS.get_cmdline_user_args()
	if args.is_empty() or not FileAccess.file_exists(args[0]):
		printerr("Pass the source GLB path after --")
		quit(1)
		return
	var model=read_source(args[0])
	if not model:
		quit(1)
		return
	root.add_child(model)
	var skeletons=model.find_children("*","Skeleton3D",true,false)
	var players=model.find_children("*","AnimationPlayer",true,false)
	if skeletons.is_empty() or players.is_empty():
		printerr("Missing skeleton or animations")
		quit(1)
		return
	src=skeletons[0]
	player=players[0]
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var required=source_joints()
	for key in required:
		var id=src.find_bone(required[key])
		if id<0:
			printerr("Missing source joint ",required[key])
			quit(1)
			return
		ids[key]=id
		bind[key]=src.get_bone_global_rest(id).orthonormalized()
	if not player.has_animation("Idle1") or not player.has_animation("Attack1"):
		printerr("Missing Idle1 or Attack1")
		quit(1)
		return
	var packed=load(folder.path_join("warrior.scn"))
	if not packed:
		quit(1)
		return
	var success=true
	for male in [false,true]:
		if male and not FileAccess.file_exists(ProjectSettings.globalize_path(Male.PATH).simplify_path()):continue
		var target=packed.instantiate()
		if male and not Male.prepare(target,Equipment.new()):
			printerr("Male rig unavailable")
			success=false
		else:
			success=bake_body(target,output_name+("_m.res" if male else ".res")) and success
		target.free()
	model.free()
	quit(0 if success else 1)

func source_joints()->Dictionary:
	var joints={}
	for k in ["Root","hip","spine","chest","neck","head","weapon","shield"]:joints[k]=k
	for side in ["l_","r_"]:
		for part in ["shoulder","uparm","forearm","hand","thigh","knee","foot","toe"]:
			joints[side+part]=side+part
	return joints

func calibrate(target:Node3D,side:String,pre:String):
	var prop="weapon" if side=="_R" else "shield"
	var socket=target.get_node("Skeleton3D/SwordMount/Sword" if side=="_R" else "Skeleton3D/ShieldMount/Shield")
	hands[side]=[current[pre+"hand"].basis.inverse()*current[prop].basis,socket.basis.inverse()]

func skip_clip(name:String)->bool:
	return name=="Taunt_Recall"

func bake_body(target:Node3D,filename:String)->bool:
	moves=Moves.new()
	moves.setup(target.get_node("Skeleton3D"))
	if moves.rig.get_bone_count()!=82:return false
	scale_factor=moves.origin("Root_M").y / bind.Root.origin.y
	# Keep the new model's articulated grip. The source has only two finger chains.
	moves.sample(0,0.)
	fingers.clear()
	for k in moves.moving:
		if "Finger" in k:fingers[k]=moves.local(k).basis.get_rotation_quaternion()
	player.play("Idle1")
	player.advance(0.)
	sample_source(0.)
	for side in ["_L","_R"]:
		var pre="r_" if side=="_R" else "l_"
		calibrate(target,side,pre)
		for chain in [["Shoulder","Elbow","uparm","forearm"],["Elbow","Wrist","forearm","hand"]]:
			var a=moves.origin(chain[1]+side)-moves.origin(chain[0]+side)
			var b=FLIP*(bind[pre+chain[3]].origin-bind[pre+chain[2]].origin)
			corrections[chain[0]+side]=Basis(Quaternion(a.normalized(),b.normalized()))
	var lib=AnimationLibrary.new()
	for name in player.get_animation_list():
		if skip_clip(name):continue
		var clip=bake_clip(name)
		if clip==null or lib.add_animation(name,clip)!=OK:return false
	print(filename,"  ",lib.get_animation_list().size()," clips, ",moves.rig.get_bone_count()," bones")
	return ResourceSaver.save(lib,folder.path_join(filename),ResourceSaver.FLAG_COMPRESS)==OK

func sample_source(time:float):
	player.seek(time,true)
	src.force_update_all_bone_transforms()
	for k in ids:
		var tr=src.get_bone_global_pose(ids[k]).orthonormalized()
		current[k]=tr
		delta[k]=FLIP*tr.basis*bind[k].basis.inverse()*FLIP

func sample_pose(name:String):
	moves.pose.clear()
	var hip=moves.origin("Root_M")+FLIP*(current.Root.origin-bind.Root.origin)*scale_factor
	hip.y=maxf(hip.y,.155)
	moves.pose.Root_M=Transform3D(delta.hip*moves.rest.Root_M.basis,hip)
	moves.moving.Root_M=true
	for k in BODY:
		if k=="Root_M":continue
		var turn:Basis=delta[BODY[k]]
		if k=="Spine2_M":turn=turn.slerp(delta.chest,.5)
		moves.rotate(k,turn)
	for side in ["_L","_R"]:
		var right=side=="_R"
		var pre="r_" if right else "l_"
		moves.rotate("Scapula"+side,delta[pre+"shoulder"])
		moves.rotate("Shoulder"+side,delta[pre+"uparm"]*corrections["Shoulder"+side])
		moves.rotate("Elbow"+side,delta[pre+"forearm"]*corrections["Elbow"+side])
		sample_limbs(side,pre,right,name)

func sample_limbs(side:String,pre:String,right:bool,name:String):
	# Sword points down source -Y, shield faces -Z. For throws/drops the
	# equipment must remain in the preview's sockets, not drive a detached arm.
	var prop="weapon" if right else "shield"
	var hand:Transform3D=current[pre+"hand"]
	var held:Basis=hand.basis*hands[side][0]
	var distance=hand.origin.distance_to(current[prop].origin)
	# Taunt spins the weapon free of the hand. Following the hand throughout
	# avoids interpolating across the half-turn at the point of release.
	var b:Basis=held if right and name=="Taunt" else current[prop].basis.slerp(held,smoothstep(.14,.26,distance))
	var aim=Basis(FLIP*b.z,-(FLIP*b.y),-(FLIP*b.x)) if right else Basis(-(FLIP*b.x),FLIP*b.y,FLIP*b.z)
	moves.pose["Wrist"+side]=Transform3D(aim*hands[side][1],moves.world("Wrist"+side).origin)
	moves.moving["Wrist"+side]=true
	sample_legs(side,pre)

func sample_legs(side:String,pre:String):
	# The original rig wears high heels. Project each ankle relative to
	# its own bind height, using the source knee as the bend direction.
	var foot=pre+"foot"
	var ankle="Ankle"+side
	var ankle_rest=moves.origin(ankle)
	var goal=FLIP*(current[foot].origin-bind.Root.origin)*scale_factor+moves.origin("Root_M")
	goal.y=ankle_rest.y+maxf(0.,current[foot].origin.y-bind[foot].origin.y)*scale_factor
	var foot_turn:Basis=delta[foot]
	var toe=foot_turn*(moves.origin("Toes"+side)-ankle_rest)
	goal.y=maxf(goal.y,.012-toe.y)
	var axis=FLIP*(current[foot].origin-current[pre+"thigh"].origin).normalized()
	var bend=(FLIP*(current[pre+"knee"].origin-current[pre+"thigh"].origin)).slide(axis)
	var forward=delta[pre+"thigh"]*Vector3.FORWARD
	var pole=bend+forward*.052
	moves.limb("Hip"+side,"Knee"+side,ankle,goal,pole.normalized())
	moves.rotate(ankle,foot_turn)
	moves.rotate("Toes"+side,delta[pre+"toe"])

func set_timing(clip:Animation,name:String):
	if name=="Death":clip.length=minf(clip.length,3.733333)
	clip.loop_mode=Animation.LOOP_LINEAR if name in LOOPS else Animation.LOOP_NONE

func bake_clip(name:String)->Animation:
	player.play(name)
	player.advance(0.)
	var clip=Animation.new()
	clip.resource_name=name
	clip.length=player.get_animation(name).length
	set_timing(clip,name)
	clip.step=1./sample_rate
	var pos=clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(pos,"Skeleton3D:Root_M")
	var tracks={}
	var prev={}
	var count=maxi(1,roundi(clip.length*sample_rate))
	for i in count+1:
		var time=clip.length*i/count
		sample_source(time)
		sample_pose(name)
		if i==0:
			for k in moves.moving:
				var index=clip.add_track(Animation.TYPE_ROTATION_3D)
				clip.track_set_path(index,"Skeleton3D:"+k)
				if k in fingers:clip.rotation_track_insert_key(index,0.,fingers[k])
				else:tracks[k]=index
		clip.position_track_insert_key(pos,time,moves.local("Root_M").origin)
		for k in tracks:
			var q=moves.local(k).basis.orthonormalized().get_rotation_quaternion()
			if not q.is_finite():
				printerr("Bad transform ",name," ",time," ",k)
				return null
			if k in prev and prev[k].dot(q)<0:q=-q
			clip.rotation_track_insert_key(tracks[k],time,q)
			prev[k]=q
	# Limit single-frame angular spikes from extreme stylized poses, keeping
	# endpoints, total duration and the original key times unchanged.
	for k in tracks:
		var tr=tracks[k]
		for pass_id in smoothing_passes(k):
			var keys=[]
			for j in count+1:keys.append(clip.track_get_key_value(tr,j))
			for j in range(1,count):
				var q:Quaternion=keys[j]
				var angle=maxf(q.angle_to(keys[j-1]),q.angle_to(keys[j+1]))
				if angle<.32:continue
				var center=keys[j-1].slerp(keys[j+1],.5)
				clip.track_set_key_value(tr,j,q.slerp(center,.5*smoothstep(.32,.85,angle)).normalized())
	return clip

func smoothing_passes(_bone:String)->int:
	return 2
