extends SceneTree
const B = preload("res://encounter/battle.gd")
const Scene = preload("res://encounter/main.tscn")
const DT := 1.0/60.0
var errors := 0
var checks := 0
var ui
var arena

func check(ok:bool,why:String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL: ",why)
		errors += 1

func _initialize() -> void:
	call_deferred("run")

func key(k:Key, alt:=false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.alt_pressed = alt
	ev.pressed = true
	ui._input(ev)

func mouse(pos:Vector2,button:MouseButton=MOUSE_BUTTON_LEFT,down:=true) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.button_index = button
	ev.pressed = down
	ui._input(ev)

func click(pos:Vector2) -> void:
	mouse(pos)
	mouse(pos,MOUSE_BUTTON_LEFT,false)

func run() -> void:
	arena = Scene.instantiate()
	check(arena.game.team_size==3 and arena.game.units.size()==6 and arena.game.units.all(func(f): return f.tree),"default NvN career match")
	check(arena.game.configure(B.defaults()),"free skill roster")
	root.add_child(arena)
	await process_frame
	await process_frame
	arena.set_physics_process(false)
	ui = arena.hud
	var sim = arena.game
	check(sim.paused and sim.bout==1 and sim.units[0].hp==96,"initial deployment")
	check(ui.row_hits.size()==6,"roster and draw callback")
	check(arena.skin.ready and arena.actors.all(func(a): return a.player != null and not a.find_children("*","MeshInstance3D",true,false).is_empty()),"actor meshes built")
	for i in 6:
		var actor=arena.actors[i]
		if actor.library.is_empty():
			check(actor.body.get_meta("wc3_runtime_team_color",-1)==1-sim.units[i].side,"fallback team material "+str(i))
		else:
			var dye=actor.body.get_node("Skeleton3D/hood").material_override.get_shader_parameter("fabric")
			check(dye==Color("203953" if sim.units[i].side==0 else "642535"),"team material "+str(i))
	check(ui.font.get_string_size("战术暂停",HORIZONTAL_ALIGNMENT_LEFT,-1,17).x>40,"Chinese text layout")
	for f in sim.units:
		if f.id < 6:
			var p:Vector2 = arena.screen(f.pos)
			check(arena.terrain(p).distance_to(f.pos)<0.03,"terrain projection")
			check(ui.pick(arena.screen(f.pos,0.75),f.side)==f.id,"picking "+str(f.id))
			print("Spawn ",f.id," ",p)
	key(KEY_ESCAPE)
	check(sim.paused,"Escape is cancel only")
	for k in [KEY_A,KEY_S,KEY_D,KEY_W,KEY_Q,KEY_E]:
		key(k,true)
		check(ui.aiming<0 and not ui.attack_mode and sim.units[0].order=="" and sim.paused,"Alt camera does not issue "+str(k))
	key(KEY_A)
	check(ui.attack_mode,"A still attacks")
	key(KEY_ESCAPE)
	key(KEY_S)
	check(sim.units[0].order=="stop","S still stops")
	key(KEY_F2)
	key(KEY_Q)
	key(KEY_SPACE)
	check(not sim.paused and ui.aiming==B.ICE,"Space preserves aim")
	key(KEY_SPACE)
	key(KEY_ESCAPE)
	check(sim.paused and ui.aiming<0,"cancel without resuming")
	ui.chat.show()
	key(KEY_SPACE)
	check(sim.paused,"typing does not resume")
	ui.chat.hide()
	arena.pan_camera(Vector2(0,80),PI/2)
	check(arena.focus.distance_to(Vector2(-80,0))<0.01,"pan along rotated view")
	for f in sim.units:
		check(arena.terrain(arena.screen(f.pos)).distance_to(f.pos)<0.03,"rotated projection")
	check(arena.CameraInput.edge_pan(Vector2(1,300),Vector2(1440,810))==Vector2.LEFT,"left edge")
	key(KEY_HOME)
	check(arena.focus==Vector2.ZERO and arena.yaw==0,"home resets camera")
	var blue:Vector2 = arena.screen(Vector2(-600,340))
	mouse(blue)
	mouse(arena.screen(Vector2(-126,-298)),MOUSE_BUTTON_LEFT,false)
	check(ui.selected.size()==3,"box selects all three")
	mouse(arena.screen(sim.units[4].pos,1),MOUSE_BUTTON_RIGHT)
	for i in 3: check(sim.units[i].target==4,"group focus")
	click(arena.screen(sim.units[1].pos,0.92))
	key(KEY_Q)
	check(ui.aiming==B.ICE,"open mage Q")
	await process_frame
	key(KEY_ESCAPE)
	check(ui.aiming<0 and sim.paused and sim.units[1].target==4,"cancel keeps order")
	key(KEY_Q)
	click(arena.screen(Vector2(235,0)))
	check(sim.units[1].dest.distance_to(Vector2(235,0))<0.02 and sim.units[1].queued,"ice click point")
	key(KEY_F3)
	click(ui.slot_rect(0).get_center())
	check(ui.aiming==B.NET,"click net button")
	var enemy=sim.units[5]
	enemy.pos=Vector2(120,-192)
	click(arena.screen(enemy.pos,0.8))
	check(sim.units[2].skill==B.NET and sim.units[2].target==5,"targeted net")
	for i in 300: sim.tick(DT)
	check(sim.elapsed==0 and sim.units[2].pos.x==-375,"paused no changes")
	key(KEY_SPACE)
	for i in 14: sim.tick(DT)
	check(sim.shots.size()==1 and sim.units[2].cd[0]>0,"net released")
	arena.sync(DT)
	check(sim.units[1].cd[0]>0,"ice released")
	key(KEY_SPACE)
	var start:Vector2=sim.shots[0].pos
	var remaining:float=sim.units[1].cd[0]
	var clip_position:float=arena.actors[0].player.current_animation_position
	for i in 120: sim.tick(DT)
	arena.sync(2.0)
	check(is_equal_approx(clip_position,arena.actors[0].player.current_animation_position),"pause model animation")
	check(sim.shots[0].pos==start and sim.units[1].cd[0]==remaining,"pause flight and cooldown")
	key(KEY_SPACE)
	for i in 52: sim.tick(DT)
	await process_frame
	ui.submit("-r")
	check(sim.paused and sim.shots.is_empty() and sim.bout==2,"restart cleanly")
	ui.submit("-auto")
	check(not sim.auto_next,"auto off")
	sim.paused=false
	for i in [3,4,5]: sim.units[i].hp=0
	sim.tick(DT)
	check(sim.scores[0]==1 and sim.winner==0,"round won")
	for i in 540: sim.tick(DT)
	check(sim.winner==0,"preserve results")
	ui.submit("-auto")
	for i in 480: sim.tick(DT)
	check(sim.bout==3 and sim.paused and sim.scores[0]==1,"eight second restart")
	await process_frame
	test_turns()
	test_interrupts()
	print("Assertions: ",checks,"     Failures: ",errors)
	quit(1 if errors else 0)

func duel(role: int, degrees := 0.0):
	var sim := B.new()
	sim.configure(B.defaults())
	sim.rng.seed = 451
	sim.paused = false
	sim.next_ai = 10000.0
	for u in sim.units:
		if u.id != role and u.id != 3: u.hp = 0
	sim.units[role].pos = Vector2.ZERO
	sim.units[role].facing = Vector2.RIGHT.rotated(deg_to_rad(degrees))
	sim.units[3].pos = Vector2(115,0)
	sim.units[3].order = "stop"
	sim.command(role,"attack",Vector2.ZERO,3)
	return sim

func test_turns() -> void:
	for role in 3:
		for angle in [0,90,180]:
			var sim = duel(role,angle)
			var f = sim.units[role]
			var start := 0
			var release := 0
			var roll := 0
			for i in range(1,61):
				sim.tick(DT)
				if start == 0 and f.wind > 0: start = i
				if release == 0 and (not sim.shots.is_empty() or f.last != ""): release = i
				if f.last != "":
					roll = i
					break
			var tag := "%s %d°" % [B.ROLES[role],angle]
			print(tag," wind=",start," release=",release," roll=",roll)
			check(start == {0:1,90:9,180:18}[angle],tag+" facing gate")
			check(release == start+[20,18,21][role],tag+" native attack contact")
			check(roll == release+(7 if role == B.MAGE else 0),tag+" impact")
	var sim = duel(B.WARRIOR,180)
	var f = sim.units[0]
	sim.tick(DT)
	var heading:Vector2 = f.facing
	sim.paused = true
	for i in 120: sim.tick(DT)
	check(f.facing == heading and f.wind == 0 and f.swing == 0,"pause during turn")
	sim.paused = false
	sim.command(0,"move",Vector2(400,0))
	sim.tick(DT)
	check(f.pos == Vector2.ZERO and f.velocity == Vector2.ZERO,"turn before walking")
	for i in 20: sim.tick(DT)
	check(f.pos.x > 0,"walk after turning")
	f.facing = Vector2.from_angle(deg_to_rad(179))
	var goal := Vector2.from_angle(deg_to_rad(-179))
	check(f.turn_toward(goal,DT,B.ATTACK_HALF_ANGLE) and f.facing.is_equal_approx(goal),"short turn across ±180")
	arena.actors[0].sync(f,DT)
	var forward:Vector3 = arena.actors[0].transform.basis.x
	check(Vector2(forward.x,-forward.z).is_equal_approx(goal),"rendered heading matches simulation")

func test_interrupts() -> void:
	var sim = duel(B.WARRIOR)
	var f = sim.units[0]
	var initial:int = sim.rng.state
	for i in 10: sim.tick(DT)
	var wind:float = f.wind
	var cooldown:float = f.swing
	sim.paused = true
	sim.command(0,"move",Vector2(-400,0))
	sim.command(0,"stop")
	for i in 120: sim.tick(DT)
	check(f.wind == wind and f.swing == cooldown and f.queued,"paused orders wait for resume")
	sim.paused = false
	for i in 20: sim.tick(DT)
	check(f.pos == Vector2.ZERO and f.pose == 0 and sim.rng.state == initial,"last order cancels windup")
	check(f.swing > 0 and f.victim == B.NONE,"interruption keeps cooldown")

	sim = duel(B.MAGE)
	f = sim.units[1]
	for i in 19:
		sim.command(1,"attack",Vector2.ZERO,3)
		sim.tick(DT)
	check(sim.shots.size() == 1 and sim.rng.state == initial,"repeat order still fires once")
	check(f.recovery > 0,"backswing after release")
	sim.command(1,"move",Vector2(300,300))
	check(f.recovery == 0 and f.swing > 0,"move cancels backswing only")
	for i in 20: sim.tick(DT)
	check(sim.shots.is_empty() and sim.history.size()==1,"launched shot resolves exactly once")

	sim = duel(B.WARRIOR)
	for i in 20: sim.tick(DT)
	sim.units[3].pos = Vector2(-115,0)
	sim.tick(DT)
	check(sim.rng.state == initial,"no release behind attacker")
	for i in 20: sim.tick(DT)
	check(sim.history.size()==1,"one release after realignment")
	sim = duel(B.WARRIOR)
	sim.tick(DT)
	sim.units[3].pos = Vector2(175,0)
	for i in 20: sim.tick(DT)
	check(sim.history.size()==1,"motion buffer preserves a committed attack")
	sim.units[3].pos = Vector2(115,0)
	for i in 75: sim.tick(DT)
	check(sim.units[0].victim == B.NONE,"no early second swing")
	sim.tick(DT)
	check(sim.units[0].victim == 3,"next swing after exactly 96 steps")
	for reason in ["escape","replacement","death"]:
		sim = duel(B.WARRIOR)
		sim.tick(DT)
		match reason:
			"escape": sim.units[3].pos = Vector2(200,0)
			"replacement": sim.units[3].generation += 1
			"death": sim.units[3].hp = 0
		sim.tick(DT)
		check(sim.units[0].victim == B.NONE and sim.rng.state == initial,"cancel on "+reason)
