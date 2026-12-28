extends SceneTree
const Demo=preload("../showcase/catalog.gd")
const B=preload("../battle.gd")
const Burst=preload("../showcase/burst.gd")
const Arena=preload("../arena.gd")
const Draft=preload("../draft.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _initialize():
	OS.set_environment("RTSDND_SHOWCASE","1")
	call_deferred("run")

func capture(tag:String):
	if not "--capture" in OS.get_cmdline_user_args(): return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("res://../../.local/showcase-"+tag+".png").simplify_path())

func run():
	var draft=Draft.new()
	draft.teams=Demo.default_roster()
	root.add_child(draft)
	await process_frame
	var roster:Array=draft.teams.duplicate(true)
	check(B.valid(roster),"demo roster")
	for i in 3:
		draft.member_index=i
		draft.update_model()
		print("gear ",draft.equipped)
		check(draft.equipped.get("armor")==Demo.SUITS[i],"selected armor")
		check(draft.equipped.get("helmet")==Demo.helm_id(i),"selected helmet")
		check(draft.model.has_node("Skeleton3D/MaskMount/Mask/Crest"),"mounted helmet")
		check(draft.model.has_node("Skeleton3D/FittedArmor"),"mesh")
		check(draft.model.get_node("Skeleton3D").get_bone_count()==82,"rig")
		draft.queue_redraw()
		await capture("draft"+str(i))
	draft.choose("gear:helmet")
	draft.choose("equip:0")
	check(draft.equipped.helmet=="","helmet removable")
	draft.choose("gear:armor")
	draft.choose("equip:"+str(draft.options.armor.find_custom(func(row): return row[0]==Demo.SUITS[0])))
	check(draft.equipped.helmet==Demo.helm_id(0),"paired helmet")
	draft.free()
	var arena=Arena.new()
	check(arena.game.configure(roster),"configure")
	root.add_child(arena)
	var game=arena.game
	check(arena.actors.size()==6,"spawn")
	check(arena.find_child("SunCourt",true,false)!=null,"court")
	for i in 6:
		check(arena.actors[i].shown_equipment.get("armor")==Demo.SUITS[i%3],"match armor")
		check(arena.actors[i].shown_equipment.get("helmet")==Demo.helm_id(i%3),"match helmet")
	await capture("field")
	arena.set_physics_process(false)
	arena.set_process(false)
	game.release(game.units[1],B.MAGIC,3,game.units[3].pos)
	game.release(game.units[2],B.BLINK,-1,Vector2(65,-100))
	game.release(game.units[0],B.CLEAVE,-1,Vector2.ZERO)
	arena.sync(0.)
	check(arena.visuals.size()>=5,"release and projectile")
	check(arena.flights.size()==1,"magic missile delayed volley")
	game.paused=false
	for i in 12:
		game.tick(1./60.)
		arena.sync(1./60.)
	game.paused=true
	var fx=arena.visuals[0].node
	check(fx.elapsed>0.,"advance on tick")
	var time:float=fx.elapsed
	var pos:Vector2=game.shots[0].pos
	for i in 6:
		game.tick(.05)
		arena.sync(.05,true)
	check(fx.elapsed==time and game.shots[0].pos==pos,"tactical pause")
	await capture("spells")
	game.new_round()
	arena.sync(0.)
	check(arena.visuals.is_empty() and arena.flights.is_empty(),"round cleanup")
	for i in B.SKILLS.size():
		var b=Burst.new()
		b.build(i)
		b.advance_fx(.24)
		check(b.dust.get_instance_transform(0).is_finite(),B.SKILLS[i])
		b.free()
	arena.free()
	for i in 2: await process_frame
	print("Showcase ",checks," checks, ",failures," failures")
	quit(int(failures>0))
