extends SceneTree

# Render each actual, equipped model. Images stay in the local cache.
const SAMPLES=["PlateMail_A_2","DrowLeather_A","Robe_C_3","Scalemail_Paladin"]
const OUT="res://../../.local/motion/armor/review"
var dir=ProjectSettings.globalize_path(OUT).simplify_path()
var view

func _initialize():
	call_deferred("run")

func capture()->Image:
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image

func run():
	if DisplayServer.get_name()=="headless":
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var errors=[]
	view=load("res://motion/preview.tscn").instantiate()
	root.add_child(view)
	if "--armor" in OS.get_cmdline_user_args():
		if view.male or view.outfits.selected<1:errors.append("armor launch")
		var preview=await capture()
		if preview.save_png(dir.path_join("start.png"))!=OK:errors.append("start")
		var start_index=view.outfits.selected
		for key in [KEY_BRACKETRIGHT,KEY_BRACKETLEFT]:
			var event=InputEventKey.new()
			event.pressed=true
			event.keycode=key
			view._unhandled_input(event)
			if view.outfits.selected!=start_index+int(key==KEY_BRACKETRIGHT):errors.append("cycle")
	view.change_gear(0,"shield")
	view.ui.visible=false
	view.scrub(.3)
	view.pitch=.055
	view.yaw=3.44
	view.zoom=2.09
	view.focus=.93
	view.frame()
	var sheet=Image.create(9*171,9*270,false,Image.FORMAT_RGB8)
	var strip=Image.create(416*SAMPLES.size(),810,false,Image.FORMAT_RGB8)
	var labels=FileAccess.open(dir.path_join("index.csv"),FileAccess.WRITE)
	labels.store_csv_line(["index","outfit","substitute","surfaces"])
	var count=0
	for i in view.outfits.sets.size():
		var row=view.outfits.sets[i]
		if not row.has("parts"):continue
		view.change_armor(i+1)
		if view.outfits.selected!=i+1 or not view.outfits.current:
			errors.append(row.name)
			continue
		var sample=SAMPLES.find(row.name)
		view.apply_finish([1,0,2,3][sample] if sample>=0 else 1)
		var image=await capture()
		if image.get_size()!=Vector2i(1440,810):
			printerr("Expected 1440x810 viewport")
			quit(1)
			return
		labels.store_csv_line([str(count+1),row.name,str(row.preview),str(view.outfits.current.mesh.get_surface_count())])
		if sample>=0:strip.blit_rect(image,Rect2i(512,0,416,810),Vector2i(sample*416,0))
		var frame=image.get_region(Rect2i(464,0,513,810))
		frame.resize(171,270,Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(frame,Rect2i(0,0,171,270),Vector2i(count%9*171,count/9*270))
		count+=1
	labels.close()
	if sheet.save_png(dir.path_join("all.png"))!=OK:errors.append("all.png")
	if strip.save_png(dir.path_join("examples.png"))!=OK:errors.append("examples.png")
	print("Rendered ",count," loose outfits. Failures ",errors)
	view.free()
	await process_frame
	quit(0 if errors.is_empty() and count>0 else 1)
