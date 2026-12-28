extends SceneTree
const Moves=preload("moves.gd")
var errors=0
func _initialize()->void:
	call_deferred("run")

func check(test:bool,why:String)->void:
	if not test:
		errors+=1
		printerr("FAIL ",why)

func run()->void:
	var screen=load("res://motion/preview.tscn").instantiate()
	root.add_child(screen)
	if not screen.player:
		quit(1)
		return
	screen.toggle()
	var rig:Skeleton3D=screen.fighter.get_node("Skeleton3D")
	var folder=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()
	check(rig.get_bone_count()==82,"skeleton")
	for node in rig.get_children():
		if node is MeshInstance3D:
			check(node.skin.get_bind_count()==82 and node.get_node(node.skeleton)==rig,node.name)
	for part in ["ElfPally","ElfPallyArms","ElfPallyLegs"]:
		var node=rig.get_node(part)
		var arrays=node.mesh.surface_get_arrays(0)
		var n=arrays[Mesh.ARRAY_VERTEX].size()
		check(arrays[Mesh.ARRAY_TEX_UV].size()==n and arrays[Mesh.ARRAY_COLOR].size()==n and arrays[Mesh.ARRAY_TANGENT].size()==4*n,part+" vertex channels")
		for suffix in ["bm","nm","pm","msk"]:
			var tex=node.material_override.get_shader_parameter(suffix)
			var size=1024 if suffix=="msk" else 2048
			check(tex!=null and tex.get_width()==size and tex.get_height()==size and tex.resource_name==part+"_"+suffix.to_upper(),part+" "+suffix)
	screen.apply_finish(0)
	check(rig.get_node("ElfPally").material_override.get_shader_parameter("dye_amount")==0.,"base color")
	screen.toggle_material()
	check(rig.get_node("ElfPallyArms").material_override.get_shader_parameter("preview_untextured"),"material toggle")
	screen.apply_finish(1)
	check(not rig.get_node("ElfPallyLegs").material_override.get_shader_parameter("preview_untextured"),"restore")
	for i in 5:
		screen.choose(i)
		var clip:Animation=screen.player.get_animation(Moves.NAMES[i])
		check(abs(clip.length-Moves.LENGTH[i])<.0001,clip.resource_name)
		if i==2: check(is_equal_approx(clip.get_marker_time("impact"),.27),"impact")
		var angle=0.
		var joint=""
		var first={}
		var last={}
		var changed=false
		for frame in range(61):
			screen.scrub(clip.length*frame/60.)
			for j in 82:
				var t=rig.get_bone_global_pose(j)
				check(t.is_finite(),"finite pose")
				var q=rig.get_bone_pose_rotation(j)
				if frame==0: first[j]=q
				else:
					var diff=rad_to_deg(q.angle_to(last[j]))
					if diff>angle:
						angle=diff
						joint=rig.get_bone_name(j)
					if diff>.15: changed=true
					if frame==60:check(abs(q.dot(first[j]))>.999,"seam "+str(j))
				last[j]=q
		print(clip.resource_name," max step ",snappedf(angle,.1)," deg ",joint)
		check(changed,"animation applied")
		screen.scrub(clip.length*.4)
		var old=screen.time
		screen._process(.1)
		check(screen.time==old,"paused")
		if DisplayServer.get_name()!="headless":
			var times=[[0.],[.19,.51],[.145,.27,.35],[.35],[.16]][i]
			for t in times:
				screen.scrub(t)
				for j in 3: await process_frame
				await RenderingServer.frame_post_draw
				var path=folder.path_join(Moves.NAMES[i]+"-"+str(roundi(t*1000))+".png")
				check(root.get_texture().get_image().save_png(path)==OK,"capture")
	if DisplayServer.get_name()!="headless":
		screen.choose(0)
		screen.scrub(0.)
		screen.ui.visible=false
		screen.detail()
		for finish in [1,0,2,3]:
			screen.apply_finish(finish)
			for j in 3: await process_frame
			await RenderingServer.frame_post_draw
			var path=folder.path_join("ElfPally-"+["base","detail","red","green"][finish]+".png")
			check(root.get_texture().get_image().save_png(path)==OK,"detail")
	print("Motion checks: ",errors," failures")
	quit(1 if errors else 0)
