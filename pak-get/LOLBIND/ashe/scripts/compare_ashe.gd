extends SceneTree
## Compare shoulder-relative motion on the source rig and both equipped bodies.
const Gear=preload("equipment.gd")
const FLIP=Basis(Vector3.RIGHT,Vector3.UP,Vector3.FORWARD)
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
func _initialize():call_deferred("run")

func pos(s:Skeleton3D,key:String):
	return s.get_bone_global_pose(s.find_bone(key)).origin

func run():
	var doc=GLTFDocument.new()
	var state=GLTFState.new()
	if doc.append_from_file(dir.path_join("ashe-source.glb"),state)!=OK:
		quit(1)
		return
	var model=doc.generate_scene(state,60.)
	root.add_child(model)
	var src=model.find_children("*","Skeleton3D",true,false)[0]
	var p=model.find_children("*","AnimationPlayer",true,false)[0]
	p.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var v=load("res://motion/preview.tscn").instantiate()
	root.add_child(v)
	v.change_mode(Gear.BOW,0)
	var out=FileAccess.open(dir.path_join("ashe-arm.csv"),FileAccess.WRITE)
	out.store_line("body,clip,t,draw,upper,lower,ex,ey,ez,wx,wy,wz,sx,sy,sz")
	for male in [false,true]:
		if male:v.switch_body(true)
		var rig=v.equipment.rig
		for g in v.pages.size():
			v.set_group(g)
			for i in v.pages[g][1].size():
				v.choose(i)
				var k=v.pages[g][1][i]
				if k not in ["Attack1","Attack2","Crit","Spell1","Spell2","Spell4","Channel","Spell1_In"]:continue
				p.play(k)
				p.advance(0.)
				var n=roundi(60*v.duration)
				for j in n+1:
					var t=j*v.duration/n
					p.seek(t,true)
					src.force_update_all_bone_transforms()
					v.scrub(t)
					rig.force_update_all_bone_transforms()
					var draw=rig.get_node("BowDraw").position.x
					if not male:record(out,"glb",k,t,draw,FLIP*pos(src,"L_upArm"),FLIP*pos(src,"L_foreArm"),FLIP*pos(src,"L_hand"))
					record(out,"male" if male else "female",k,t,draw,pos(rig,"Shoulder_L"),pos(rig,"Elbow_L"),pos(rig,"Wrist_L"))
	out.close()
	model.free()
	v.free()
	quit()

func record(out,who,k,t,w,s,e,h):
	var values=[who,k,t,w,s.distance_to(e),e.distance_to(h)]
	for a in [e-s,h-s,s]:values.append_array([a.x,a.y,a.z])
	out.store_csv_line(PackedStringArray(values))
