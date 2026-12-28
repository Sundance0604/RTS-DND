extends SceneTree

func _initialize() -> void:
	check.call_deferred()

func check() -> void:
	var scene = load("res://studio/atelier.tscn").instantiate()
	root.add_child(scene)
	for i in 6: await process_frame
	if DisplayServer.get_name() == "headless":
		var ok := verify(scene)
		quit(0 if ok else 1)
		return
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../../.local/armor.png"))
		for key in OS.get_cmdline_user_args():
			scene.home()
			scene.apply_preset(0)
			scene.palette(0)
			scene.select_action(0)
			match key:
				"scout":
					scene.apply_preset(1)
					scene.palette(1)
				"face":
					scene.cycle(0,-1)
					scene.closeup()
				"bare": scene.apply_preset(2)
				"side":
					scene.yaw=1.27
					scene.frame()
				"back":
					scene.yaw=3.34
					scene.frame()
				"strike":
					scene.select_action(2)
					scene.elapsed=.68
					scene.palette(3)
				"walk":
					scene.select_action(1)
					scene.elapsed=.21
					scene.yaw=-1.32
					scene.frame()
				"block":
					scene.select_action(3)
					scene.elapsed=.6
				"fall":
					scene.select_action(5)
					scene.elapsed=1.1
					scene.elevation=.7
					scene.frame()
				_: continue
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../../.local/"+key+".png"))
	quit()


func verify(scene) -> bool:
	var hero = scene.hero
	if hero.skeleton.get_bone_count()!=16 or hero.parts.size()!=20: return false
	for i in hero.SLOTS.size():
		for n in 3:
			scene.cycle(i,1)
			if hero.outfit[i]!=(n+2)%3: return false
			for v in [1,2]:
				var piece = hero.parts[Vector2i(i,v)]
				if piece.visible!=(hero.outfit[i]==v): return false
				if piece.get_node(piece.skeleton)!=hero.skeleton: return false
				if piece.skin.get_bind_count()!=16: return false
	for i in hero.ACTIONS.size():
		scene.select_action(i)
		for j in 36:
			hero.pose(i,j*hero.DURATIONS[i]/36.)
			for b in 16:
				if not hero.skeleton.get_bone_global_pose(b).is_finite(): return false
	scene.toggle_pause()
	var start:float=scene.elapsed
	scene._process(.3)
	if scene.elapsed!=start: return false
	scene.toggle_pause()
	scene._process(.3)
	if scene.elapsed==start: return false
	scene.apply_preset(1)
	scene.cycle(4,-1)
	scene.palette(2)
	scene.body_size.value=79
	scene.gloss.value=64
	var saved=hero.outfit.duplicate()
	var original:Color=scene.swatches[1].color
	scene.save_path="user://warrior_test_%s.cfg" % Time.get_ticks_usec()
	scene.save_outfit()
	scene.apply_preset(2)
	scene.palette(3)
	scene.body_size.value=30
	scene.gloss.value=1
	scene.load_outfit()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scene.save_path))
	if not hero.outfit==saved or not original.is_equal_approx(scene.swatches[1].color): return false
	if scene.body_size.value!=79 or scene.gloss.value!=64: return false
	print("PASS warrior: 16 bones, 30 slot changes, 216 poses, pause, saved loadout and dye")
	return true
