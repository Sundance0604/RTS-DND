extends SceneTree
const B=preload("res://encounter/battle.gd")
const T=preload("res://encounter/tactics.gd")
const Arena=preload("res://encounter/main.tscn")
const DT:=1.0/60
var checks:=0
var failures:=0
var sim:B
var notices:=[]
var ui

func _initialize() -> void:
	call_deferred("run")

func check(valid:bool,label:String) -> void:
	checks+=1
	if not valid:
		failures+=1
		printerr("FAIL: "+label)

func start(n:=3) -> void:
	sim=B.new()
	sim.configure(B.defaults(n))
	sim.rng.seed=101
	sim.next_ai=1000
	sim.auto_next=false
	for f in sim.units:
		f.order="stop"
	sim.skipped.connect(func(id,why):notices.append([id,why]))
	notices.clear()

func run_line(input:String,ids:=[0]) -> Dictionary:
	return T.new().run(sim,ids,input,Vector2(-320,180))

func ticks(n:int) -> void:
	for i in n: sim.tick(DT)

func queries() -> void:
	sim=B.new()
	var roster:=B.defaults(3,true)
	roster[0][0].level=1
	roster[0][1].level=1
	sim.configure(roster)
	check(run_line("select id from allies where role='ranger'").ids==[2],"query ranger")
	check(run_line("游侠 | cast w enemy.1").ok and sim.units[2].skill==B.NET,"ranger W")
	check(not run_line("warrior | cast q").ok,"no early martial skills")
	check(not run_line("mage | cast e here").ok,"no direct access to matrix using locked E")
	check(not run_line("mage | cast frw here").ok,"matrix row gated")
	check(run_line("mage | cast fqw here").ok and sim.units[1].skill==B.GREASE,"prepared matrix spell")
	start(6)
	sim.units[3].hp=41
	sim.units[1].hp=15
	sim.units[6].hp=2
	sim.units[8].hp=0
	check(run_line("SELECT id FROM allies WHERE role='warrior' ORDER BY hp LIMIT 1").ids==[3],"lowest friendly warrior")
	check(run_line("warrior.lowest_hp").ids==[3],"short selector")
	check(run_line("战士 | lowest_hp").ids==[3],"role filter")
	check(run_line("all | where role = 'warrior' and hp_pct < 60 order by hp limit 1").ids==[3],"where stage")
	check(run_line("select * from units where side = 'ally' and (hp<20 or ac>=16) order by hp").ids==[1,3,0],"snapshot order")
	check(run_line("select id from allies where hp=(select min(hp) from allies)").ids==[1],"nested minimum")
	check(run_line("select id from allies where selected=1 order by slot desc",[0,2]).ids==[2,0],"selected flag")
	check(run_line("1,3 | attack (select id from enemies order by hp limit 1)").ok,"subquery target")
	check(sim.units[0].target==6 and sim.units[2].target==6,"dead excluded and enemy slot mapped")
	check(run_line("enemy.warrior.lowest_hp").ids.is_empty(),"enemy inspect only")
	check(run_line("mage | cast heal (select id from allies where hp<max_hp order by hp_pct limit 1)").ok,"heal via SQL")
	check(sim.units[1].target==1 and sim.units[4].target==1,"heal target")
	check(run_line("mage | cast 治疗术 ally.warrior.lowest_hp").ok and sim.units[1].target==3,"Chinese equipped spell")
	for bad in ["enemy | attack ally.1","all | attack ally.mage","0 | stop","9 | move 1 1","all | cast e enemy.1","cast q enemy","move 10000 10000","move 2","move","1 | move here |","all | follow 1","all | where hp<0","all | select nonsense","select * from sqlite_master","select id from allies; delete from allies","select bad from units","select hp from allies","select 999 as id","select randomblob(99) as id","select id from units where hp > ?","select id from units where hp > 10000","mage | cast nothing","all | stop | move 1 1","1 | cast r","all | move 0 0 | typo"]:
		check(not run_line(bad).ok,"reject "+bad)
	check(sim.units[0].target==6 and sim.units[1].target==3,"atomic rejection")
	check(run_line("1,3 | move -100 0").ok and sim.units[0].dest.distance_to(sim.units[2].dest)>B.SEPARATION,"formation")
	sim.units[3].hp=96
	sim.units[0].hp=40
	check(run_line("Warrior | order by hp | limit 1").ids==[0],"fresh snapshot")
	start(8)
	check(run_line("all | attack enemy.nearest").ids.size()==8,"8v8 all")
	for i in 8:
		check(sim.units[i].target==sim.nearest(sim.units[i]),"per-actor nearest "+str(i))
	check(run_line("select id from allies where slot=8 | move 25 -350 | attack enemy.8").ids==[7],"sql as source")
	check(sim.units[7].pending[0].target==15,"eighth red")
	check(not run_line("SELECT a.id FROM units a,units b,units c,units d,units e ORDER BY a.hp+b.hp+c.hp+d.hp+e.hp").ok,"SQL work limit")

func plans() -> void:
	start()
	var f:=sim.units[0]
	var p:=f.pos
	check(run_line("warrior | move -200 192 | cast w | attack enemy.2").ok,"submit plan")
	check(f.queued and f.pending.size()==2,"paused movement")
	ticks(140)
	check(f.pos==p and f.pending.size()==2 and sim.elapsed==0,"pause freezes plan")
	check(run_line("queue").lines[0].contains("强力斩"),"inspect")
	sim.paused=false
	ticks(45)
	check(f.order=="attack" and f.target==4 and f.has(B.POWER_HIT) and f.pending.is_empty(),"move cast focus")
	check(run_line("+ move here").ok and f.pending.size()==1,"append")
	sim.units[4].hp=0
	ticks(1)
	check(f.order=="move" and f.dest==Vector2(-320,180),"advance after kill")
	check(run_line("+ attack enemy.1").ok and f.pending.size()==1,"append to movement")
	check(run_line("clear").ok and f.pending.is_empty() and f.order=="move","clear tail")
	check(run_line("stop").ok and f.order=="stop","stop")
	check(run_line("move here | hold").ok and not run_line("+ attack enemy.1").ok,"terminal tail")
	start()
	var mage:=sim.units[1]
	# Simulate a repeat cast so this still tests pause during windup.
	mage.used_spells[B.ICE]=true
	sim.units[4].pos=Vector2(110,0)
	check(run_line("mage | cast q enemy.mage | cast e enemy.2 | move here | hold").ok,"ground and single")
	sim.paused=false
	ticks(5)
	check(mage.preparing==B.ICE and mage.pending.size()==3,"windup")
	var remaining:=mage.remaining
	sim.paused=true
	ticks(90)
	check(mage.remaining==remaining and mage.pending.size()==3,"pause windup")
	sim.paused=false
	ticks(32)
	check(mage.cd[0]>0 and mage.cd[2]==0 and mage.pending.size()==3,"cast recovery")
	ticks(150)
	check(mage.cd[2]>0 and mage.pending.is_empty() and mage.order=="hold","finish chain")
	start()
	f=sim.units[0]
	check(run_line("1 | move here | attack enemy.1 | cast w | cast w | hold").ok,"deferred invalid")
	sim.units[3].hp=0
	sim.paused=false
	ticks(70)
	check(notices.size()==2 and f.has(B.POWER_HIT) and f.order=="hold","skip dead and cooldown")
	start()
	f=sim.units[0]
	run_line("1 | attack enemy.1 | move 0 0")
	check(not sim.command(0,"attack",Vector2.ZERO,2) and f.pending.size()==1,"invalid manual leaves plan")
	check(sim.command(0,"attack",Vector2.ZERO,3) and f.pending.is_empty(),"same target override")
	run_line("1 | move here | hold")
	sim.wound(f,1000,"test")
	check(f.pending.is_empty(),"death clears plan")
	run_line("mage | move 0 0 | cast q 300 0")
	sim.new_round()
	check(sim.units[1].pending.is_empty() and sim.units[1].order=="","restart")
	check(not run_line("move here | ".repeat(12)+"hold").ok,"bounded queue")

func press(key:Key,code:=0) -> void:
	for down in [true,false]:
		var ev:=InputEventKey.new()
		ev.keycode=key
		ev.unicode=code
		ev.pressed=down
		root.push_input(ev,true)

func click_at(position:Vector2,button:MouseButton) -> void:
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=button
		ev.position=position
		ev.pressed=down
		root.push_input(ev,true)

func run() -> void:
	queries()
	plans()
	var arena=Arena.instantiate()
	arena.game.configure(B.defaults())
	root.add_child(arena)
	current_scene=arena
	await process_frame
	await process_frame
	arena.set_physics_process(false)
	ui=arena.hud
	sim=arena.game
	press(KEY_ENTER)
	await process_frame
	check(ui.chat.visible and ui.chat.has_focus(),"enter focuses")
	press(KEY_Q,113)
	press(KEY_SPACE,32)
	check(sim.paused and ui.aiming<0 and ui.chat.text=="q ","typing without hotkeys")
	ui.chat.text="mage | cast q enemy.mage | cast e enemy.2"
	press(KEY_ENTER)
	await process_frame
	check(not ui.chat.visible and ui.selected==[1] and sim.units[1].pending.size()==1,"real submit")
	press(KEY_ENTER)
	press(KEY_UP)
	check(ui.chat.text.begins_with("mage |"),"recall")
	press(KEY_DOWN)
	check(ui.chat.text=="","draft restored")
	ui.chat.text="mage | cast nonsense"
	press(KEY_ENTER)
	await process_frame
	check(ui.chat.visible and ui.chat.has_focus() and ui.chat.text.ends_with("nonsense"),"editable error")
	press(KEY_PAGEUP)
	check(ui.chat.scroll>0,"page through recent messages")
	press(KEY_PAGEDOWN)
	check(ui.chat.scroll==0,"back to latest")
	press(KEY_ESCAPE)
	check(not ui.chat.visible and sim.paused and sim.units[1].pending.size()==1,"cancel")
	click_at(ui.row_hits[3].get_center(),MOUSE_BUTTON_RIGHT)
	check(sim.units[1].pending.is_empty() and sim.units[1].target==3,"mouse takes over")
	click_at(ui.OrderChat.BUTTON.get_center(),MOUSE_BUTTON_LEFT)
	check(ui.chat.visible,"click opens")
	ui.chat.text="SELECT id FROM allies WHERE role='warrior' ORDER BY hp LIMIT 1"
	press(KEY_ENTER)
	check(ui.selected==[0] and not ui.chat.visible,"sql selects")
	press(KEY_ENTER)
	click_at(ui.row_hits[2].get_center(),MOUSE_BUTTON_LEFT)
	check(not ui.chat.visible and ui.selected==[2],"click outside selects")
	press(KEY_SPACE)
	check(not sim.paused,"space after chat")
	press(KEY_SPACE)
	ui.submit("-r")
	check(sim.bout==2 and sim.paused and ui.chat.lines.is_empty(),"legacy restart")
	print("Tactics assertions: ",checks,"  failures: ",failures)
	quit(1 if failures else 0)
