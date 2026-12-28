extends SceneTree
## Headless joint/playback checks, or GPU captures for the Ashe bow preview.
const Gear=preload("equipment.gd")
const CASES={"Idle1":0.5,"Attack1":0.38,"Spell4":0.5,"Run":0.35,"Spell1":0.45,"Death":0.65}
var errors=[]
var view
var gpu=DisplayServer.get_name()!="headless"
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()

func _initialize():call_deferred("run")

func capture(name:String,t:float,male:bool):
	view.scrub(t)
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var path=dir.path_join("ashe-%s-%s-%03d.png"%["m" if male else "f",name,roundi(t*100)])
	if root.get_texture().get_image().save_png(path)!=OK:errors.append("capture")

func run():
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	var all_cases="--capture-all" in OS.get_cmdline_user_args()
	view.change_mode(Gear.BOW,0)
	if view.equipment.mode!=Gear.BOW:errors.append("bow mode")
	if not view.player.has_animation_library("Ashe"):errors.append("Ashe library")
	for male in [false,true]:
		if male:
			if not FileAccess.file_exists(dir.path_join("ashe_m.res")):continue
			view.switch_body(true)
			view.change_mode(Gear.BOW,0)
			if not view.male:errors.append("male")
		var rig:Skeleton3D=view.fighter.get_node("Skeleton3D")
		var equipment=view.equipment
		var bow=equipment.active.get("weapon")
		if not bow or not bow is MeshInstance3D or bow.mesh.get_surface_count()!=1:
			errors.append("bow attachment")
		elif not bow.visible:errors.append("bow hidden")
		var marker=rig.get_node_or_null("BowDraw")
		if marker==null:errors.append("bow draw marker")
		if bow and bow.get_node_or_null("BowString")==null:errors.append("bow string")
		var arrow=equipment.active.get("arrow")
		if equipment.arrows.is_empty():errors.append("arrow catalog")
		elif arrow==null:errors.append("arrow attached")
		elif not arrow is MeshInstance3D or arrow.mesh.get_surface_count()!=1:errors.append("arrow mesh")
		elif bow and arrow.get_parent()!=bow.get_node_or_null("BowString"):errors.append("arrow parent")
		elif not arrow.visible:errors.append("arrow hidden")
		var seen={}
		var min_foot=99.
		var max_foot=-99.
		for group in view.pages.size():
			view.set_group(group)
			for i in view.pages[group][1].size():
				view.choose(i)
				var k=view.pages[group][1][i]
				var key="Ashe/"+k
				seen[k]=true
				if view.player.current_animation!=key:errors.append("select "+key)
				var anim=view.player.get_animation(key)
				if anim==null or anim.length<=0. or rig.get_bone_count()!=82:errors.append("rig "+k)
				if anim:
					for tr in anim.get_track_count():
						var path=anim.track_get_path(tr)
						if path.get_subname_count()==0:
							# Node track (the Skeleton3D/BowDraw draw-weight marker).
							continue
						var bone=path.get_subname(0)
						if bone!="" and rig.find_bone(bone)<0:errors.append("track "+path)
				var count=roundi(60.*view.duration)
				var prev=[]
				var changed=false
				var draw_max=0.0
				for frame in count+1:
					view.scrub(frame*view.duration/count)
					if marker:draw_max=maxf(draw_max,marker.position.x)
					rig.force_update_all_bone_transforms()
					for j in rig.get_bone_count():
						var tr=rig.get_bone_global_pose(j)
						if not tr.is_finite():errors.append("invalid "+k)
						var q=rig.get_bone_pose_rotation(j)
						if frame==0:prev.append(q)
						else:
							if rad_to_deg(prev[j].angle_to(q))>.05:changed=true
							prev[j]=q
					for side in ["Ankle_L","Ankle_R"]:
						var h=rig.get_bone_global_pose(rig.find_bone(side)).origin.y
						min_foot=minf(min_foot,h)
						max_foot=maxf(max_foot,h)
				if not changed:errors.append("static "+k)
				if k in ["Attack1","Spell1","Spell4","Idle1"]:
					print("  draw %s max=%.3f" % [k,draw_max])
				if k in ["Attack1","Spell4"] and draw_max<.5:errors.append("draw "+k)
				if k=="Idle1" and draw_max>.1:errors.append("draw "+k)
				if gpu and all_cases:
					if not male:await capture(k,view.duration*.5,male)
				elif gpu and CASES.has(k) and (not male or k=="Attack1"):
					await capture(k,view.duration*CASES[k],male)
		if seen.size()!=25:errors.append("clip count "+str(seen.size()))
		print("male=",male," clips=",seen.size()," foot range %.3f..%.3f"%[min_foot,max_foot])
	view.free()
	print("Ashe checks: ",errors)
	quit(0 if errors.is_empty() else 1)
