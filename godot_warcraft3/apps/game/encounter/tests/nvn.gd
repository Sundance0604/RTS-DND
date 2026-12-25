extends SceneTree
const B = preload("res://encounter/battle.gd")
const Screen = preload("res://encounter/nvn.tscn")
const DT:=1.0/60
var failures:=0
var checks:=0
var visited:={}
var host

func _initialize() -> void:
	call_deferred("run")

func check(ok:bool,title:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",title)

func click(view,id:String) -> void:
	check(view.buttons.has(id),"button "+id)
	if not view.buttons.has(id): return
	var e:=InputEventMouseButton.new()
	e.position=view.buttons[id].get_center()
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	view._input(e)

func key(hud,k:Key) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=k
	ev.pressed=true
	hud._input(ev)

func run() -> void:
	host=Screen.instantiate()
	root.add_child(host)
	current_scene=host
	var view=host.current
	view.saved_path="user://nvn-test.cfg"
	view.teams=B.defaults()
	await process_frame
	await process_frame
	for id in 12:
		click(view,"face:"+str(id))
		check(view.card().face==id and view.model!=null,"portrait "+str(id))
		await process_frame
	click(view,"face:5")
	await process_frame
	click(view,"minus:1")
	check(not B.valid(view.teams),"unspent points")
	click(view,"plus:0")
	check(B.stats(view.card()).hp==46 and B.stats(view.card()).bonus==6,"point trade")
	click(view,"slot:3")
	click(view,"skill:"+str(B.ICE))
	check(view.card().skills[3]==B.ICE and view.card().skills[0]==B.HEAL,"swap")
	click(view,"slot:2")
	click(view,"skill:"+str(B.HOLD))
	click(view,"mirror")
	check(view.teams[1][0].skills[2]==B.HOLD,"mirror")
	click(view,"side:1")
	click(view,"face:2")
	click(view,"save")
	check(B.restore(view.saved_path)==view.teams and view.teams[0][0].face==5,"saved choices independent")
	click(view,"count:1")
	check(view.teams[0].size()==4 and view.teams[1].size()==4,"resize")
	click(view,"load")
	click(view,"play")
	for j in 5: await process_frame
	var arena=host.current
	var sim=arena.game
	var hud=arena.hud
	check(sim.custom and sim.team_size==3 and sim.units.size()==6,"deploy match")
	check(sim.units[0].face==5 and sim.units[3].face==2 and sim.units[0].max_hp==46,"models and stats")
	var mouse:=InputEventMouseButton.new()
	mouse.pressed=true
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.position=hud.LOG_BUTTON.get_center()
	hud._input(mouse)
	check(hud.show_log,"open log")
	key(hud,KEY_L)
	check(not hud.show_log,"hide log")
	mouse.button_index=MOUSE_BUTTON_RIGHT
	mouse.position=hud.row_hits[4].get_center()
	hud._input(mouse)
	check(sim.units[0].target==4 and sim.units[0].order=="attack","roster focus fire")
	mouse.position=hud.row_hits[2].get_center()
	hud._input(mouse)
	check(sim.units[0].target==2 and sim.units[0].order=="follow","roster follow")
	key(hud,KEY_R)
	check(hud.aiming==B.ICE,"R binding")
	key(hud,KEY_ESCAPE)
	key(hud,KEY_E)
	check(hud.aiming==B.HOLD,"E binding")
	hud.target_click(Vector2.ZERO,3)
	check(sim.units[0].skill==B.HOLD and sim.paused,"queued")
	key(hud,KEY_W)
	hud.target_click(Vector2.ZERO,1)
	check(sim.units[0].skill==B.BLESS and sim.units[0].target==1,"replace queued order")
	key(hud,KEY_SPACE)
	for j in 20: sim.tick(DT)
	key(hud,KEY_SPACE)
	check(sim.units[1].has(B.BLESS) and sim.units[0].cd[1]>0 and sim.units[0].cd[2]==0,"ally and cooldown binding")
	sim.new_round()
	check(not sim.units[1].has(B.BLESS) and sim.paused and sim.units[0].skills[3]==B.ICE,"rematch")
	key(hud,KEY_B)
	for j in 4: await process_frame
	check(host.current.teams[0][0].face==5,"return to draft")
	skills()
	bouts()
	print("NvN assertions: ",checks,"  failures: ",failures,"  skills: ",visited.size())
	quit(1 if failures else 0)

func duel(role:int,k:int):
	var teams:=B.defaults(1)
	teams[0][0]=B.member(role*4)
	var loadout:Array=teams[0][0].skills
	if not k in loadout: loadout[0]=k
	var sim=B.new()
	sim.configure(teams)
	sim.rng.seed=123
	sim.next_ai=1000
	var f=sim.units[0]
	var b=sim.units[1]
	f.pos=Vector2.ZERO
	b.pos=Vector2(120,0)
	b.order="stop"
	b.base_ac=1
	return sim

func skills() -> void:
	for role in 3:
		for k in B.POOLS[role]:
			var sim=duel(role,k)
			var f=sim.units[0]
			var b=sim.units[1]
			var target:=1 if k in B.ENEMY else (0 if k in B.FRIEND else -1)
			var at:=Vector2(-300,0) if k==B.BLINK else Vector2(120,0)
			if k in [B.WIND,B.HEAL]:
				check(not sim.command(0,"cast",at,target,k),"reject overheal")
				f.hp-=30
			check(sim.command(0,"cast",at,target,k),"cast "+B.SKILLS[k])
			var seed_before=sim.rng.state
			for i in 30: sim.tick(DT)
			check(sim.rng.state==seed_before and f.queued,"deploy freeze")
			sim.paused=false
			sim.tick(DT)
			var hold=f.remaining
			sim.paused=true
			for i in 100: sim.tick(DT)
			check(f.remaining==hold,"freeze windup")
			sim.paused=false
			for i in 35: sim.tick(DT)
			check(f.cd[f.skills.find(k)]>0,"cooldown "+B.SKILLS[k])
			visited[k]=true
			match k:
				B.ICE,B.CLEAVE,B.FAN: check(b.hp<b.max_hp,"area damage")
				B.HEAL,B.WIND: check(f.hp>f.max_hp-30 and f.hp<=f.max_hp,"heal")
				B.MAGIC: check(sim.history.filter(func(v):return "必中" in v).size()==3,"three auto hits")
				B.BLINK: check(f.pos.x< -120,"teleport")
				B.GREASE: check(b.oily and sim.zones.size()==1,"grease")
				B.HOLD: check(b.has(B.HOLD),"hold")
				B.NET: check(b.has(B.NET) and b.ac()==-1,"net AC")
				B.DART:
					check(b.poison_left==4,"apply poison")
					var hp=b.hp
					f.order="stop"
					f.cancel_attack()
					sim.paused=true
					for i in 300: sim.tick(DT)
					check(b.hp==hp,"frozen poison")
					sim.paused=false
					for i in 241: sim.tick(DT)
					check(b.poison_left==0 and hp-b.hp>=4 and hp-b.hp<=16,"four ticks")
				B.HASTE,B.ENLARGE,B.BLESS: check(f.has(k),"buff")
				B.POWER_HIT: check(not f.has(k) and b.hp<b.max_hp,"next attack spent")
	check(visited.size()==15,"all skills covered")
	var sim=duel(B.MAGE,B.ICE)
	var f=sim.units[0]
	var b=sim.units[1]
	b.base_ac=60
	sim.resolve(f,b,B.ICE)
	check(b.hp<b.max_hp and "半伤" in sim.history[0],"ice half")
	var hp=b.hp
	sim.resolve(f,b,B.NET)
	sim.resolve(f,b,B.DART)
	sim.resolve(f,b,B.FAN)
	check(b.hp==hp and not b.has(B.NET) and b.poison_left==0,"missed controls")
	check(not sim.command(0,"cast",Vector2.ZERO,1,B.NET),"reject unequipped")
	sim.command(0,"cast",Vector2(120,0),-1,B.ICE)
	sim.paused=false
	sim.tick(DT)
	sim.command(0,"stop")
	for i in 60: sim.tick(DT)
	check(f.cd[0]==0 and f.preparing==B.NONE,"cancel cast")
	f.timers[B.NET]=2.5
	f.timers[B.HOLD]=0.2
	sim.command(0,"cast",b.pos,1,B.MAGIC)
	for i in 36: sim.tick(DT)
	check(not f.has(B.HOLD) and f.has(B.NET) and f.cd[2]>0,"net allows stationary spell")
	sim.new_round()
	check(not sim.units[0].has(B.NET) and sim.history.is_empty() and sim.shots.is_empty(),"clean reset")

func bouts() -> void:
	for n in range(1,9):
		for variant in 3:
			var teams:=B.defaults(n)
			for side in 2:
				for i in n:
					var c:=B.member((4*i+variant*3+side)%12)
					var pool:Array=B.POOLS[B.CHARACTERS[c.face][3]]
					for j in c.skills.size(): c.skills[j]=pool[(variant+i+side+j)%pool.size()]
					teams[side][i]=c
			var sim=B.new()
			check(sim.configure(teams),"setup")
			sim.auto_next=false
			sim.auto_blue=true
			sim.paused=false
			sim.rng.seed=101*n+variant
			for i in 7200:
				sim.tick(DT)
				if sim.winner>=0: break
			check(sim.winner>=0,"finish "+str(n)+"v"+str(n)+" variant "+str(variant))
		print("tested ",n," v ",n)
