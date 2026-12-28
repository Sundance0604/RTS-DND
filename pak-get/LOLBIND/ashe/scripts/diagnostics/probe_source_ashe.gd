extends SceneTree
## Read-only probe of source Ashe bow/hand space.
func _initialize():call_deferred("run")

func run():
	var gltf=GLTFDocument.new()
	var state=GLTFState.new()
	if gltf.append_from_file(ProjectSettings.globalize_path("res://../../.local/motion/ashe-source.glb").simplify_path(),state)!=OK:
		printerr("cannot read")
		quit(1)
		return
	var model=gltf.generate_scene(state,60.)
	root.add_child(model)
	var skel:Skeleton3D=model.find_children("*","Skeleton3D",true,false)[0]
	var player:AnimationPlayer=model.find_children("*","AnimationPlayer",true,false)[0]
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for item in [["Attack1",[0.,.3,.6,.9,1.1,1.4,1.7,2.0]],["Idle1",[0.,2.,4.67,7.]],["Spell1",[0.,.3,.6,.82,1.,1.3,1.6]],["Spell2",[0.,.3,.6,.8,1.]],["Spell3",[0.,.3,.6,.8,1.]],["Spell4",[0.,.4,.7,1.,1.3,1.7]]]:
		player.play(item[0])
		print("=== ",item[0]," ===")
		for t in item[1]:
			player.seek(t,true)
			await process_frame
			await process_frame
			skel.force_update_all_bone_transforms()
			var bow=skel.get_bone_global_pose(skel.find_bone("Bow_01"))
			var inv=bow.affine_inverse()
			var parts=[]
			for bone in ["Bow_01","Bow_02","Bow_05","Bow_Pull","L_hand","L_Hand_Finger_Middle_jnt","R_hand","Main_Arrow"]:
				var p=inv*skel.get_bone_global_pose(skel.find_bone(bone)).origin
				parts.append("%s=(%.3f,%.3f,%.3f)"%[bone,p.x,p.y,p.z])
			print("%.2f  "%t,"  ".join(parts))
	model.free()
	quit(0)
