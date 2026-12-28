extends SceneTree
## Capture the retargeted (user's 82-bone) Ashe with the BG3 bow + arrow.
const Gear=preload("equipment.gd")
var view
var dir=ProjectSettings.globalize_path("res://../../.local/motion/").simplify_path()

func _initialize():call_deferred("run")

func clip(name:String)->void:
	for group in view.pages.size():
		var names=view.pages[group][1]
		if name in names:
			view.set_group(group)
			view.choose(names.find(name))
			return

func shot(name:String,t:float,tag:String)->void:
	clip(name)
	view.scrub(t)
	for i in 6:await process_frame
	await RenderingServer.frame_post_draw
	var path=dir.path_join("arrow-%s-%s-%03d.png"%[tag,name,roundi(t*1000)])
	root.get_texture().get_image().save_png(path)
	print("saved ",path)

func run():
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	view.change_mode(Gear.BOW,0)
	if view.ui:view.ui.visible=false
	var arrow=view.equipment.active.get("arrow")
	print("arrow=",arrow," visible=",arrow.visible if arrow else false," parent=",arrow.get_parent().name if arrow else "-")
	for item in [["Idle1",4.667,"idle"],["Run",2.52,"run"],["Attack1",0.0,"a1"],["Attack1",0.2,"a1"],["Attack1",0.317,"a1"],["Attack1",0.45,"a1"],["Attack1",0.62,"a1"],["Spell1",0.0,"s1"],["Spell4",0.317,"s4"],["Spell2",0.0,"s2"]]:
		await shot(item[0],item[1],item[2])
	view.free()
	quit(0)
