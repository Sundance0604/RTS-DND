extends SceneTree
## Run headlessly for joint/playback checks or with a renderer for visual samples.
func _initialize():
	call_deferred("run")

func run():
	var view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	var errors=[]
	var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
	var gpu=DisplayServer.get_name()!="headless"
	if not view.player or not view.player.has_animation_library("Leona"):
		printerr("Missing leona.res")
		quit(1)
		return
	if "--leona" in OS.get_cmdline_user_args() and view.player.current_animation!="Leona/Attack1":
		errors.append("launcher default")
	var cases={"Attack1":[.0,.25,.45,.6],"Attack2":[.4],"Attack3":[.47],"Crit":[.43],"Run":[.30],"Spell2_Idle":[.4],"Spell1":[.3],"Spell3":[.3],"Spell4":[.48],"Death":[3.733],"Idle1":[.3],"Dance":[2.]}
	for male in [false,true]:
		if male:
			if not FileAccess.file_exists(dir.path_join("leona_m.res")):continue
			view.switch_body(true)
			if not view.male or not view.player.has_animation_library("Leona"):
				errors.append("male switch")
				break
		var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
		var n=0
		for group in range(1,view.GROUPS.size()):
			view.set_group(group)
			for i in view.GROUPS[group][1].size():
				view.choose(i)
				var k=view.GROUPS[group][1][i]
				var key="Leona/"+k
				if view.player.current_animation!=key:errors.append(key+" selection")
				var anim=view.player.get_animation(key)
				for tr in anim.get_track_count():
					var path=anim.track_get_path(tr)
					if rig.find_bone(path.get_subname(0))<0:errors.append(path)
				var first=[]
				var angle=0.
				var worst=""
				var changed=false
				var steps=roundi(60.*view.duration)
				var foot_min=1.
				var foot_max=-1.
				for frame in steps+1:
					view.scrub(frame*view.duration/steps)
					rig.force_update_all_bone_transforms()
					var height=minf(rig.get_bone_global_pose(rig.find_bone("Ankle_L")).origin.y,rig.get_bone_global_pose(rig.find_bone("Ankle_R")).origin.y)
					foot_min=minf(foot_min,height)
					foot_max=maxf(foot_max,height)
					for j in rig.get_bone_count():
						var t=rig.get_bone_global_pose(j)
						if not t.is_finite():errors.append(key+" invalid")
						var q=rig.get_bone_pose_rotation(j)
						if frame==0:first.append(q)
						else:
							var degrees=rad_to_deg(first[j].angle_to(q))
							if degrees>angle:
								angle=degrees
								worst=rig.get_bone_name(j)
							if degrees>.1:changed=true
							first[j]=q
				if not changed:errors.append(key+" static")
				print("M" if male else "F"," ",k," max %.1f° "%angle,worst," foot range %.3f..%.3f"%[foot_min,foot_max])
				n+=1
				if gpu and cases.has(k) and (not male or k=="Attack2"):
					for sec in cases[k]:
						view.scrub(sec)
						for j in 4:await process_frame
						await RenderingServer.frame_post_draw
						var img=root.get_texture().get_image()
						var out="leo-%s-%s-%03d.png"%["m" if male else "f",k,roundi(sec*100)]
						if img.save_png(dir.path_join(out))!=OK:errors.append("capture")
		if n!=22:errors.append("clip count")
		view.set_group(1)
		view.choose(2)
		view._process(view.duration+.01)
		view._process(.5)
		view._process(.1)
		view._process(.1)
		if view.time<=0. or view.time>=view.duration:errors.append("replay")
		view.set_group(0)
		view.choose(2)
		if not view.marker.visible or view.player.current_animation!="Attack":errors.append("base")
		for k in ["Scapula_L","Scapula_R","Toes_L","Toes_R"]:
			var bone=rig.find_bone(k)
			var bind=rig.get_bone_rest(bone).basis.get_rotation_quaternion()
			if bind.angle_to(rig.get_bone_pose_rotation(bone))>.005:errors.append("pose reset "+k)
	view.free()
	print("Leona checks: ",errors)
	quit(0 if errors.is_empty() else 1)
