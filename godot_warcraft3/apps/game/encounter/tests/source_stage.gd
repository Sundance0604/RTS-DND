extends SceneTree
const Arena=preload("../arena.gd")
const B=preload("../battle.gd")
const Demo=preload("../showcase/catalog.gd")
const Stage=preload("../showcase/source_stage.gd")
const Track=preload("../showcase/source_light.gd")
var failures:=0
var checks:=0

func _initialize():
	OS.set_environment("RTSDND_SHOWCASE","1")
	OS.set_environment("RTSDND_PAK_STAGE","1")
	OS.set_environment("RTSDND_STAGE_VERIFY","1")
	call_deferred("run")

func check(value:bool,label:String):
	checks+=1
	if not value:
		printerr("FAIL ",label)
		failures+=1

func run():
	var arena=Arena.new()
	check(arena.game.configure(Demo.default_roster()),"roster")
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.set_process(false)
	var game=arena.game
	check(arena.stage!=null,"source mode")
	check(arena.find_child("SunCourt",true,false)==null,"no fallback court")
	check(arena.stage.scene_lights==6,"local lights")
	check(arena.stage.probe_loaded,"probe")
	check(arena.stage.prop_count==24,"monastery mesh placements")
	var prop=arena.find_child("FUR_GEN_Desk_Wood_Poor_A",true,false)
	check(prop!=null and prop.multimesh.mesh.surface_get_array_len(0)==881,"real LOD0")
	check(preload("../showcase/source_prop.gd").surface(PackedByteArray())==null,"invalid geometry suppressed")
	check(arena.stage.tracks.size()==5,"phase count")
	if arena.stage.tracks.size()!=5:
		print(arena.stage.report.slice(0,5))
		arena.free()
		quit(1)
		return
	var total:=0
	for data in arena.stage.emitters.values(): total+=data.size()
	check(total==50,"all indexed particle tracks")
	check(Stage.previous.materials.size()>=29,"unique material references")
	check(arena.stage.bindings.size()==Stage.previous.materials.size(),"bindings shared by emitters")
	check(arena.stage.emitters.flight[0].binding!=null,"flight material lookup")
	check(arena.stage.emitters.impact.any(func(e):return e.mesh=="15981e87-bc8a-9f68-ae3d-0a3c2c802d25"),"shockwave mesh binding")
	var sample=preload("../showcase/source_material.gd").new()
	sample.bind(Stage.previous.banks.sample,{})
	check(sample.uniforms.size()>0,"actual mod scalar/vector parameters")
	check(sample.textures.has("ColorRamp") and sample.textures.ColorRamp.get_width()==512,"real DDS color ramp")
	check(sample.missing.size()>=1,"partial material cannot render")
	var absent=preload("../showcase/source_material.gd").new()
	absent.bind({"instance":false,"name":"test","template":"","bank":"","values":{}},{})
	check(absent.textures.is_empty() and not absent.missing.is_empty(),"no invented textures")
	check(is_equal_approx(Track.scalar([[.5,1.,2.,3.,4.],[1.,3.25,0.,0.,0.]],.5),3.25),"cubic keys")
	check(is_equal_approx(Track.scalar([[0.,1.],[1.,3.]],.5),2.),"linear keys")
	check(Stage.probe_texture("missing.dds")==null,"absent texture")
	check(Stage.new().make("flight")==null,"absent track")
	arena.show_skill(B.ICE,Vector2.ZERO,Vector2.ONE)
	check(arena.visuals.is_empty(),"no synthetic effects")
	game.release(game.units[1],B.MAGIC,3,game.units[3].pos)
	game.release(game.units[2],B.BLINK,-1,Vector2(65,-100))
	arena.sync(0.)
	check(arena.visuals.size()==3,"two blink phases and first missile")
	check(arena.flights.size()==1,"delayed volley")
	var depart=arena.visuals[0].node
	var arrive=arena.visuals[1].node
	check(depart.phase=="depart" and arrive.phase=="arrive","phase keys")
	check(arrive.position.is_equal_approx(arena.to_world(game.units[2].pos)),"blink destination")
	check(arrive.get_child_count()==2,"two indexed arrival tracks")
	game.paused=false
	for i in 13:
		game.tick(1./60.)
		arena.sync(1./60.)
	check(arena.flights.size()==3,"all missiles")
	check(depart.get_child(0).light_energy>0,"animated light")
	for shot in arena.flights:
		check(arena.flights[shot].position.is_equal_approx(arena.to_world(shot.pos,1.)),"missile position")
	game.paused=true
	var t:float=depart.elapsed
	for i in 5:
		game.tick(.1)
		arena.sync(.1,true)
	check(t==depart.elapsed,"pause")
	if "--capture" in OS.get_cmdline_user_args():
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../../.local/showcase-source.png").simplify_path())
	game.paused=false
	var impact:=false
	for i in 100:
		game.tick(1./60.)
		arena.sync(1./60.)
		for v in arena.visuals:
			if v.node is Track and v.node.phase=="impact": impact=true
	check(impact,"actual arrival")
	arena.show_skill(B.FIREBALL,Vector2.ZERO,Vector2(20,50))
	check(arena.visuals.back().node.phase=="fireball","fireball")
	game.new_round()
	arena.sync(0.)
	check(arena.flights.is_empty() and arena.visuals.is_empty(),"reset")
	arena.free()
	for i in 2: await process_frame
	print("Source stage ",checks," checks, ",failures," failures")
	quit(int(failures>0))
