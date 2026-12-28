extends SceneTree
const Gear=preload("equipment.gd")
const Grips=preload("weapon_moves.gd")
const CASES={"Attack1":[0.,.2,.36,.6],"Attack2":[.31],"Crit":[.25],"Idle1":[.25],"Run_Base1":[.20],"Spell1_0":[.35],"Spell3_Jump":[.56],"Spell4_Dash2":[.25],"Death":[3.65]}
var errors=[]
var view
var gpu=DisplayServer.get_name()!="headless"
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
func _initialize():call_deferred("run")

func capture(name:String,t:float):
	view.scrub(t)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var path=dir.path_join("ak-%s-%03d.png"%[name,roundi(t*100)])
	if root.get_texture().get_image().save_png(path)!=OK:errors.append("capture")

func run():
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	if not view.player or view.player.current_animation!="Akali/Attack1":
		printerr("Default Akali animation missing")
		quit(1)
		return
	for male in [false,true]:
		if male:
			if not FileAccess.file_exists(dir.path_join("akali_m.res")):continue
			view.change_mode(Gear.DUAL)
			view.switch_body(true)
			if not view.male:errors.append("male")
		var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
		var equipment=view.equipment
		var seen={}
		var gap_error=0.
		var max_step=0.
		var worst=""
		for kind in [Gear.DUAL,Gear.HEAVY,Gear.STAFF,Gear.SHIELD]:
			view.change_mode(kind)
			if equipment.mode!=kind:errors.append("mode")
			if kind==Gear.SHIELD:
				if not view.player.has_animation_library("Leona") or view.player.current_animation!="Leona/Attack1":errors.append("Leona")
				break
			if kind==Gear.DUAL:
				for slot in ["weapon","shield"]:
					if not equipment.active.has(slot) or equipment.choices[slot].any(func(r):return not r.name.begins_with("EW_Daggers_")):errors.append("daggers")
					for i in equipment.choices[slot].size():
						if not equipment.equip(slot,i):errors.append("equip "+str(i))
					view.change_gear(view.selectors[slot].selected,slot)
			elif equipment.active.has("shield") or view.selectors.shield.visible:errors.append("left hand")
			for g in view.pages.size():
				if g>0 and kind!=Gear.DUAL:continue
				view.set_group(g)
				for i in view.pages[g][1].size():
					view.choose(i)
					var k=view.pages[g][1][i]
					if g>0:seen[k]=true
					var anim=view.player.get_animation(view.player.current_animation)
					var count=roundi(60.*view.duration)
					var changed=false
					var framed=true
					if anim.length<=0. or rig.get_bone_count()!=82:errors.append("rig "+k)
					var prev=[]
					for frame in count+1:
						view.scrub(frame*view.duration/count)
						rig.force_update_all_bone_transforms()
						if gpu and g>0 and framed:
							var hips=rig.to_global(rig.get_bone_global_pose(rig.find_bone("Root_M")).origin)
							framed=root.get_visible_rect().has_point(view.camera.unproject_position(hips))
						for j in rig.get_bone_count():
							var tr=rig.get_bone_global_pose(j)
							if not tr.is_finite():errors.append("invalid "+k)
							var q=rig.get_bone_pose_rotation(j)
							if frame==0:prev.append(q)
							else:
								var degrees=rad_to_deg(prev[j].angle_to(q))
								if degrees>max_step:
									max_step=degrees
									worst=k+" "+str(rig.get_bone_name(j))+" "+str(frame)
								if degrees>.05:changed=true
								prev[j]=q
						if kind==Gear.HEAVY:
							var r=rig.get_bone_global_pose(rig.find_bone("Wrist_R"))*rig.get_node("SwordMount/Sword").transform
							var l=rig.get_bone_global_pose(rig.find_bone("Wrist_L"))*rig.get_node("ShieldMount/Shield").transform
							gap_error=maxf(gap_error,(r.origin+r.basis.y*Grips.HAND_GAP).distance_to(l.origin))
					if not changed:errors.append("static "+k)
					if not framed:errors.append("offscreen "+k)
					if not gpu:continue
					if g>0 and CASES.has(k) and (not male or k=="Attack2"):
						for time in CASES[k]:await capture(("m-" if male else "f-")+k,time)
					elif kind!=Gear.DUAL and not male and i in [0,2]:
						await capture(str(kind)+"-"+k,.27 if i==2 else 0.)
		print("male=",male," clips=",seen.size()," grip max error=",gap_error," peak rotation=",max_step," ",worst)
		if seen.size()!=91 or gap_error>.006:errors.append("coverage or grip error")
	view.free()
	print("Akali checks: ",errors)
	quit(0 if errors.is_empty() else 1)
