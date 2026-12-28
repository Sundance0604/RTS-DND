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
	check(not view.buttons.has("classic"),"single encounter mode")
	host.request_match([])
	check(not host.switching,"reject empty rosters")
	for id in B.CHARACTERS.size():
		if id%4==0:
			click(view,"face:"+str(id))
			await process_frame
		click(view,"look:"+str(id))
		check(view.card().face==id and view.model!=null,"portrait "+str(id))
		await process_frame
	click(view,"face:4")
	await process_frame
	click(view,"look:5")
	await process_frame
	click(view,"level:-1")
	check(view.card().level==4 and B.stats(view.card()).bab==2,"change level")
	click(view,"level:1")
	for j in 2: click(view,"minus:"+str(B.CON))
	check(not B.valid(view.teams),"unspent points")
	for j in 2: click(view,"plus:"+str(B.INTEL))
	var sheet:=B.stats(view.card())
	check(sheet.hp==46 and sheet.bonus==4 and sheet.mod_main==4,"trade constitution for intelligence, ranged AB uses dexterity")
	click(view,"slot:3")
	click(view,"skill:"+str(B.ICE))
	check(view.card().skills[3]==B.ICE and view.card().skills[0]==B.HEAL,"swap")
	click(view,"slot:2")
	click(view,"skill:"+str(B.HOLD))
	click(view,"mirror")
	check(view.teams[1][0].skills[2]==B.HOLD,"mirror")
	click(view,"side:1")
	click(view,"face:0")
	await process_frame
	click(view,"look:2")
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
	check(sim.team_size==3 and sim.units.size()==6,"deploy match")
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
	await wardrobe(host.current)
	if not host.current.has_method("choose"):
		key(host.current.hud,KEY_B)
		for j in 5: await process_frame
	await career_screen(host.current)
	careers()
	oath()
	ability_checks()
	base_speeds()
	skills()
	bouts()
	print("NvN assertions: ",checks,"  failures: ",failures,"  skills: ",visited.size())
	quit(1 if failures else 0)

func wardrobe(view) -> void:
	view.saved_path="user://nvn-kit-test.cfg"
	click(view,"face:12")
	await process_frame
	if view.options.is_empty():
		print("Local armor assets unavailable, testing legacy fallback")
		return
	check(view.equipped.has("shield") and view.equipped.has("weapon"),"sword and shield")
	for item in ["armor","helmet","weapon","shield"]:
		click(view,"gear:"+item)
		await process_frame
		var opts=view.options[item]
		var pick=0 if view.equipped[item]!=opts[0][0] else 1
		if item=="helmet": pick=1
		click(view,"equip:"+str(pick))
		await process_frame
		check(view.equipped[item]==opts[pick][0],"equip "+item)
	var gear=view.equipped.duplicate()
	click(view,"mirror")
	click(view,"save")
	check(B.restore(view.saved_path)[0][0].equipment==gear,"save gear names")
	click(view,"play")
	for j in 5: await process_frame
	var arena=host.current
	var sim=arena.game
	arena.set_physics_process(false)
	arena.set_process(false)
	check(arena.actors[0].shown_equipment==gear and arena.actors[3].shown_equipment==gear,"gear matches preview on both sides")
	check(arena.actors[0].library=="Leona/","paladin animation set")
	key(arena.hud,KEY_R)
	check(arena.hud.aiming==B.SMITE_EVIL,"R targets enemy")
	arena.hud.target_click(Vector2.ZERO,3)
	sim.paused=false
	for j in 35:
		sim.tick(DT)
		arena.sync(DT)
	check(arena.actors[0].action=="Leona/Spell4" and sim.units[0].marked==3,"Leona R and designated enemy")
	var at=arena.actors[0].player.current_animation_position
	sim.paused=true
	arena.sync(DT)
	check(at==arena.actors[0].player.current_animation_position,"pause R animation")

func oath() -> void:
	var sim:=B.new()
	var party:=B.defaults(2)
	party[0]=[B.member(12),B.member(13)]
	sim.configure(party)
	var a=sim.units[0]
	var ally=sim.units[1]
	var target=sim.units[2]
	var other=sim.units[3]
	check(a.ac()==19 and a.ac()>B.AC[B.WARRIOR],"shield armor")
	check(not sim.command(0,"cast",ally.pos,1,B.SMITE_EVIL),"no friendly mark")
	a.marked=target.id
	for k in [B.NONE,B.DIVINE_SMITE]:
		target.base_ac=1
		target.hp=90
		other.base_ac=1
		other.hp=90
		sim.rng.seed=872
		sim.resolve(a,target,k)
		check("辟邪" in sim.history[0] and "+11" in a.last,"attack bonus on mark")
		sim.rng.seed=872
		sim.resolve(a,other,k)
		check(other.hp-target.hp==B.SMITE_DAMAGE and "+8" in a.last,"damage only against mark")
		var plain=other.hp
		target.hp=90
		sim.rng.seed=872
		sim.resolve(ally,target,k)
		check(target.hp==plain,"no shared damage bonus")
	ally.hp-=30
	sim.release(a,B.LAY_HANDS,ally.id,ally.pos)
	check(ally.hp>ally.max_hp-30 and a.hp==a.max_hp,"heal teammate")
	sim.release(a,B.SMITE_EVIL,other.id,other.pos)
	check(a.marked==other.id,"switch target")
	sim.wound(other,other.hp,"test")
	check(a.marked==B.NONE,"remove mark on death")
	sim.new_round()
	check(sim.units[0].marked==B.NONE,"mark reset")
	var query=preload("../tactics.gd").new()
	check(query.run(sim,[0],"SELECT id FROM allies WHERE role='paladin'",Vector2.ZERO).ids==[0,1],"paladin SQL")
	query=preload("../tactics.gd").new()
	check(query.run(sim,[0],"paladin | cast r enemy.1",Vector2.ZERO).ok and sim.units[1].skill==B.SMITE_EVIL,"paladin tactics")

func duel(role:int,k:int):
	var teams:=B.defaults(1)
	teams[0][0]=B.member(B.PLAYABLE.find(role)*4)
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

class ScriptedDuel extends B:
	var rolls:=[]
	func dice(n:int,sides:int) -> int:
		assert(not rolls.is_empty(),"unexpected additional roll")
		var result:int=rolls.pop_front()
		assert(result>=n and result<=n*sides)
		return result

func ability_checks() -> void:
	var progression:={
		B.WARRIOR:[[1,2,3,4,5,6],[5,2,2]],
		B.PALADIN:[[1,2,3,4,5,6],[5,2,5]],
		B.ROGUE:[[0,1,2,3,3,4],[2,5,2]],
		B.MAGE:[[0,1,1,2,2,3],[2,2,5]]}
	for role in progression:
		for i in 6:
			check(B.bab_for(role,i+1)==progression[role][0][i],"BAB %d / %d"%[role,i+1])
		for kind in 3:
			check(B.base_save(role,6,kind)==progression[role][1][kind],"base save progression")
	check(B.modifier(9)==-1 and B.modifier(17)==3,"round ability modifiers down")
	check(B.succeeds(20,-5,40) and not B.succeeds(1,50,2),"natural saves and attacks")
	var pal:=B.member(12)
	check(B.stats(pal).saves==[8,4,6],"level five paladin charisma on all saves")
	pal.scores[B.CHA]=8
	check(B.stats(pal).saves==[6,2,4],"negative charisma gives no divine grace bonus")
	var party:=B.defaults(1)
	for face in [0,8,12]:
		party[0][0]=B.member(face)
		for level in [1,2]:
			party[0][0].level=level
			var low:=B.new()
			check(low.configure(party) and low.units[0].skills.is_empty(),"passive levels have no active skills")
			check(not low.command(0,"cast",Vector2.ZERO,1,party[0][0].skills[0]),"cannot bypass active gate")
	party[0][0]=B.member(4)
	var c:Dictionary=party[0][0]
	c.level=7
	check(not B.valid(party),"level cap")
	c.level=5
	c.scores[0]=7
	c.scores[4]+=1
	check(not B.valid(party),"ability minimum")
	var legacy:={"face":4,"points":[2,0,1],"skills":B.DEFAULTS[B.MAGE].duplicate()}
	var old:=ConfigFile.new()
	old.set_value("draft","teams",[[legacy],[legacy.duplicate(true)]])
	var path:="user://nvn-legacy-test.cfg"
	check(old.save(path)==OK and B.restore(path)[0][0].scores==[8,14,12,18,12,10],"legacy migration")
	check(B.migrate({"face":0,"points":[-1,2,2]}).is_empty(),"bad legacy data")
	var sim:=ScriptedDuel.new()
	party[0][0]=B.member(4)
	sim.configure(party)
	var mage:=sim.units[0]
	var enemy:=sim.units[1]
	enemy.base_ac=100
	# Level 5 fighter has Will +2. Against 10+3+3 a 14 exactly saves.
	sim.rolls=[14]
	sim.resolve(mage,enemy,B.HOLD)
	check(not enemy.has(B.HOLD) and "意志" in sim.history[0] and "DC16" in sim.history[0],"will tie saves")
	sim.rolls=[13]
	sim.resolve(mage,enemy,B.HOLD)
	check(enemy.has(B.HOLD),"one below DC fails regardless of armor")
	enemy.timers.clear()
	enemy.timers[B.BLESS]=1.0
	sim.rolls=[13,1]
	sim.resolve(mage,enemy,B.HOLD)
	check(not enemy.has(B.HOLD) and "祝福" in sim.history[0],"defender's blessing applies")
	enemy.timers.clear()
	# Against ice DC 17, reflex +3. Use identical damage rolls.
	var hp:=enemy.hp
	sim.rolls=[14,13,13,13]
	sim.resolve(mage,enemy,B.ICE)
	check(enemy.hp==hp-8,"reflex save half")
	sim.resolve(mage,enemy,B.ICE)
	check(enemy.hp==hp-24,"failed reflex full")
	mage.skills=[B.GREASE]
	sim.release(mage,B.GREASE,-1,enemy.pos)
	sim.rolls=[11,10]
	sim.status_tick(enemy,DT)
	sim.status_tick(enemy,DT)
	check(not enemy.oily and sim.rolls.size()==1,"grease rolls once per entry")
	enemy.pos+=Vector2(280,0)
	sim.status_tick(enemy,DT)
	enemy.pos-=Vector2(280,0)
	sim.status_tick(enemy,DT)
	check(enemy.oily and sim.rolls.is_empty(),"new entry rerolls")
	sim.new_round()
	check(sim.zones.is_empty() and not sim.units[1].oily,"clear area saves")
	party[0][0]=B.member(8)
	sim.configure(party)
	var rogue:=sim.units[0]
	enemy=sim.units[1]
	# Fortitude +6 vs poison DC 15. Passing doesn't negate the dart.
	sim.rolls=[12,2,9,12,2,8]
	sim.resolve(rogue,enemy,B.DART)
	check(enemy.hp==enemy.max_hp-5 and enemy.poison_left==0,"fortitude blocks poison only")
	sim.resolve(rogue,enemy,B.DART)
	check(enemy.poison_left==4 and sim.rolls.is_empty(),"poison applied on failed fortitude")
	party=B.defaults(2)
	sim.configure(party)
	var fighter:=sim.units[0]
	sim.rolls=[10,2,10,2,10,2,10,2,10,2,10,2]
	for i in 5:
		sim.resolve(fighter,sim.units[2],B.NONE)
		check(fighter.training==mini(i,3),"weapon training capped at strength")
	sim.resolve(fighter,sim.units[3],B.NONE)
	check(fighter.training==0,"training clears on new opponent")
	for i in 6: check(B.missile_count(i+1)==[1,1,2,2,3,3][i],"caster level missiles")

func base_speeds() -> void:
	var speed:={B.WARRIOR:340, B.MAGE:325, B.ROGUE:345, B.PALADIN:335}
	for role in B.PLAYABLE:
		var sim=duel(role,B.DEFAULTS[role][0])
		var f=sim.units[0]
		sim.units[1].hp=10000
		sim.paused=false
		var starts:=[]
		for frame in 194:
			sim.tick(DT)
			if f.victim!=B.NONE and f.motion_age==0.0: starts.append(frame)
		check(starts==[0,96,192],"base attack interval "+B.ROLES[role])
		sim.units[1].pos=Vector2(0,600)
		sim.command(0,"move",Vector2(800,0))
		for frame in 60: sim.tick(DT)
		check(f.pos.distance_to(Vector2(speed[role],0))<0.01,"one second of movement "+B.ROLES[role])
		f.slow=2.0
		for frame in 60: sim.tick(DT)
		check(absf(f.pos.x-speed[role]*1.5)<0.01,"half speed "+B.ROLES[role])

func skills() -> void:
	for role in B.PLAYABLE:
		for k in B.POOLS[role]:
			var sim=duel(role,k)
			var f=sim.units[0]
			var b=sim.units[1]
			# Exercise each failed-save effect here. Opposite outcomes are
			# tested with exact rolls and realistic modifiers in ability_checks.
			if k in [B.GREASE,B.HOLD,B.DART]: b.saves.fill(-20)
			var target:=1 if k in B.ENEMY else (0 if k in B.FRIEND else -1)
			var at:=Vector2(-300,0) if k==B.BLINK else Vector2(120,0)
			if k in [B.WIND,B.HEAL,B.LAY_HANDS]:
				check(not sim.command(0,"cast",at,target,k),"reject overheal")
				f.hp-=30
			check(sim.command(0,"cast",at,target,k),"cast "+B.SKILLS[k])
			var seed_before=sim.rng.state
			for i in 30: sim.tick(DT)
			check(sim.rng.state==seed_before and f.queued,"deploy freeze")
			sim.paused=false
			sim.tick(DT)
			# Sample the landing before automatic pursuit moves the rogue again.
			if k==B.BLINK: check(f.pos.is_equal_approx(at),"teleport to selected position")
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
				B.SMITE_EVIL: check(f.marked==1 and b.hp==b.max_hp,"mark only")
				B.DIVINE_SMITE: check(b.hp<=b.max_hp-6,"holy strike")
				B.HEAL,B.WIND,B.LAY_HANDS: check(f.hp>f.max_hp-30 and f.hp<=f.max_hp,"heal")
				B.MAGIC: check(sim.history.filter(func(v):return "必中" in v).size()==3,"three auto hits")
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
	check(visited.size()==18,"all skills covered")
	var sim=duel(B.MAGE,B.ICE)
	var f=sim.units[0]
	var b=sim.units[1]
	b.base_ac=60
	b.saves[B.REFLEX]=30
	sim.resolve(f,b,B.ICE)
	check(b.hp<b.max_hp and "半伤" in sim.history[0],"ice half")
	var hp=b.hp
	sim.resolve(f,b,B.NET)
	sim.resolve(f,b,B.DART)
	check(b.hp==hp and not b.has(B.NET) and b.poison_left==0,"missed controls")
	sim.resolve(f,b,B.FAN)
	check(b.hp<hp,"high AC cannot avoid fan area damage")
	check(not sim.command(0,"cast",Vector2.ZERO,1,B.NET),"reject unequipped")
	sim.command(0,"cast",Vector2(120,0),-1,B.ICE)
	check(f.used_spells.is_empty(),"queued spell doesn't consume preparation")
	sim.paused=false
	sim.tick(DT)
	check(f.cd[0]==B.CD[B.ICE] and f.preparing==B.NONE and f.used_spells.has(B.ICE),"first ice spell is instant")
	f.cd[0]=0
	sim.command(0,"cast",Vector2(120,0),-1,B.ICE)
	sim.tick(DT)
	check(f.preparing==B.ICE and f.remaining>0,"second cast has a windup")
	sim.command(0,"stop")
	for i in 60: sim.tick(DT)
	check(f.cd[0]==0 and f.preparing==B.NONE,"cancel cast")
	f.timers[B.NET]=2.5
	f.timers[B.HOLD]=0.2
	sim.command(0,"cast",b.pos,1,B.MAGIC)
	for i in 36: sim.tick(DT)
	check(f.used_spells.has(B.MAGIC) and f.used_spells.size()==2,"preparation is per spell")
	check(not f.has(B.HOLD) and f.has(B.NET) and f.cd[2]>0,"net allows stationary spell")
	sim.new_round()
	check(sim.units[0].used_spells.is_empty() and not sim.units[0].has(B.NET) and sim.history.is_empty() and sim.shots.is_empty(),"clean reset")

const D = B.DamageRules

func career(path:int,level:=5) -> Dictionary:
	var face:int=[0,0,12,8,8,4,4][path]
	var card:=B.career_member(face)
	card.level=level
	card.branch=path
	card.skills=B.PATH_SKILLS[path].duplicate()
	return card

func careers() -> void:
	for path in B.BRANCHES.size():
		for level in range(1,7):
			var card:=career(path,level)
			var st:=B.stats(card)
			check(B.valid([[card],[card]]) and st.feats.size()==int(level/2),"legal build and feat gating")
			check(st.branch==(path if level>=2 else B.NONE),"passive gating")
			var count:int=([3,3,6,6,8,8] if st.role==B.MAGE else [0,0,2,2,4,4])[level-1]
			check(B.active_skills(card).size()==count,"skill gating")
	var heavy:=career(B.HEAVY)
	check(B.stats(heavy).crit==18,"heavy + improved")
	heavy.feats[0]=B.FIRE_WARD
	check(B.stats(heavy).crit==19,"heavy alone")
	check(B.stats(career(B.LIGHT)).crit==19 and B.stats(career(B.HEAVY,1)).crit==20,"feat alone and base")
	heavy.feats[0]=B.TOUGH
	check(not B.valid([[heavy],[heavy]]),"reject duplicate feat")
	var mix:=D.result({D.SLASH:5,D.HOLY:5,D.FIRE:6},{D.SLASH:100,D.HOLY:100,D.FIRE:25},true)
	check(mix.amount==19 and mix.prevented==13,"critical then typed reduction, holy bypass")
	check(D.result({D.COLD:17},{D.COLD:25},false,true).amount==6,"half before resistance")
	var duel:=ScriptedDuel.new()
	duel.configure([[career(B.HEAVY)],[career(B.LIGHT)]])
	var a:=duel.units[0]
	var b:=duel.units[1]
	duel.rolls=[17,5,18,5,18,20,5]
	duel.resolve(a,b,B.NONE)
	check(b.hp==b.max_hp-8 and "重击" not in duel.history[0],"natural 17 ordinary hit despite bonus")
	duel.resolve(a,b,B.NONE)
	check(b.hp==b.max_hp-24 and "重击×2" in duel.history[0],"natural 18 doubles weapon and flat stat")
	b.base_ac=60
	duel.resolve(a,b,B.NONE)
	check(b.hp==b.max_hp-24 and "未中" in duel.history[0],"expanded threat still checks AC")
	duel.resolve(a,b,B.NONE)
	check(b.hp==b.max_hp-40 and duel.rolls.is_empty(),"natural 20 auto hit, no confirmation")
	duel.configure([[career(B.LIGHT)],[career(B.HEAVY)]])
	a=duel.units[0]
	b=duel.units[1]
	a.marked=1
	b.resists={D.SLASH:50,D.HOLY:100,D.FIRE:25}
	a.timers[B.CHARGE]=2.0
	duel.rolls=[19,5,8,4]
	duel.resolve(a,b,B.DIVINE_SMITE)
	check(b.hp==b.max_hp-38 and "神圣24" in duel.history[0] and "火焰6" in duel.history[0],"smite crit mixed damage")
	duel.configure([[career(B.SPY)],[career(B.MUTANT)]])
	a=duel.units[0]
	b=duel.units[1]
	duel.rolls=[20,3,1,4,4,4,4]
	duel.resolve(a,b,B.DART)
	check(b.hp==b.max_hp-3 and b.poison_left==4,"poison resist and no spell crit")
	for j in 4: duel.status_tick(b,1.0)
	check(b.hp==b.max_hp-11 and b.poison_left==0,"resist each poison tick")
	for stat in [B.STR,B.CON,B.DEX]:
		var c:=career(B.MUTANT)
		c.agent=stat
		duel.configure([[c],[career(B.LIGHT)]])
		a=duel.units[0]
		duel.release(a,B.MUTAGEN,-1,a.pos)
		check(a.scores[stat]==c.scores[stat]+3,"agent selection")
		duel.release(a,B.OVERLOAD,-1,a.pos)
		check(a.scores[stat]==c.scores[stat]+6 and a.uses[B.OVERLOAD]==0,"overload")
		for i in 240: duel.status_tick(a,DT)
		check(a.scores==c.scores and a.saves==B.stats(c).saves and a.hp==B.stats(c).hp-12,"agent expires exactly once")
	duel.configure([[career(B.SLAYER)],[career(B.MASTER)]])
	a=duel.units[0]
	b=duel.units[1]
	duel.rolls=[15,4,15,4]
	duel.resolve(a,b,B.HOOK)
	check(b.hp==b.max_hp-9 and "+10" in a.last and a.has(B.HOOK),"favored enemy and hook")
	b.race=1
	duel.resolve(a,b,B.NONE)
	check(b.hp==b.max_hp-16 and "+8" in a.last,"non favored target")
	duel.configure([[career(B.SHADOW)],[career(B.SPY)]])
	a=duel.units[0]
	b=duel.units[1]
	duel.rolls=[20,1,16]
	duel.resolve(a,b,B.PHANTASM)
	check(b.hp==b.max_hp-16 and "劣势" in duel.history[0] and "+5" in duel.history[0],"illusion takes lower roll, spy extra wisdom")
	duel.configure([[career(B.MASTER)],[career(B.HEAVY)]])
	a=duel.units[0]
	b=duel.units[1]
	duel.release(a,B.WEB,-1,b.pos)
	duel.rolls=[1]
	duel.status_tick(b,DT)
	check(b.has(B.NET),"web root")
	duel.release(a,B.SLEET,-1,b.pos)
	check(not b.has(B.NET) and duel.zones.size()==1 and duel.zones[0].kind==B.SLEET,"focus replacement")
	duel.release(a,B.FIREBALL,-1,Vector2.ZERO)
	a.cd[a.skills.find(B.FIREBALL)]=0
	check(not duel.command(0,"cast",b.pos,-1,B.FIREBALL),"cooldown does not replenish uses")
	duel.new_round()
	check(duel.units[0].uses[B.FIREBALL]==1 and duel.zones.is_empty(),"battle reset")
	var ambush:=B.new()
	ambush.configure([[career(B.SPY)],[career(B.LIGHT)]])
	a=ambush.units[0]
	b=ambush.units[1]
	for i in 3: ambush.add_zone(a,B.MINE,Vector2(220+i*130,0))
	check(ambush.zones.size()==2 and ambush.zones[0].pos.x==350,"wisdom mine cap, replace oldest")
	b.pos=Vector2(480,0)
	ambush.status_tick(b,DT)
	check(b.hp<b.max_hp and ambush.zones.size()==1,"mine detonates once")
	a.timers[B.VEIL]=4
	check(not ambush.enemy(b,a.id) and not ambush.command(1,"attack",a.pos,0,-1,true),"hidden prevents targeting")
	ambush.release(a,B.MINE,-1,a.pos)
	check(ambush.enemy(b,a.id),"skill breaks invisibility")
	ambush.configure([[career(B.MASTER),career(B.LIGHT)],[career(B.SHADOW),career(B.LIGHT)]])
	check(not ambush.affected(ambush.units[0],ambush.units[1]) and ambush.affected(ambush.units[2],ambush.units[3]),"master selectively excludes allies")
	var seen:={}
	for path in B.BRANCHES.size():
		for col in (4 if path in [B.MASTER,B.SHADOW] else 1):
			var card:=career(path)
			card.book.fill(col)
			for skill in B.active_skills(card):
				var sim:=B.new()
				sim.configure([[card],[career(B.MASTER)]])
				var src:=sim.units[0]
				var dst:=sim.units[1]
				src.pos=Vector2.ZERO
				dst.pos=Vector2(125,0)
				src.hp-=30
				if skill==B.OVERLOAD: sim.release(src,B.MUTAGEN,-1,src.pos)
				if skill==B.COUNTER: dst.preparing=B.FROST
				var target:=0 if skill in B.FRIEND else (1 if skill in B.ENEMY else -1)
				sim.release(src,skill,target,dst.pos)
				check(src.cd[src.skills.find(skill)]==B.CD[skill],"cast "+B.SKILLS[skill])
				if skill in B.LIMITS: check(src.uses[skill]==B.LIMITS[skill]-1,"uses "+B.SKILLS[skill])
				seen[skill]=true
	check(seen.size()==38,"all career skills covered")
	print("Career skills exercised: ",seen.size())
	for n in range(1,9):
		for variant in 3:
			var teams:=B.defaults(n,true)
			for side in 2:
				for i in n:
					var c:=career((i+variant*3+side)%B.BRANCHES.size(),6)
					c.book.fill((i+variant+side)%4)
					teams[side][i]=c
			var sim:=B.new()
			check(sim.configure(teams),"career team deployment")
			sim.rng.seed=777*n+variant
			sim.auto_blue=true
			sim.auto_next=false
			sim.paused=false
			for i in 7200:
				sim.tick(DT)
				if sim.winner>=0: break
			check(sim.winner>=0,"finish career %dv%d variant %d"%[n,n,variant])

func career_screen(view) -> void:
	view.teams=B.defaults(3,true)
	view.side=0
	view.member_index=0
	view.update_model()
	view.queue_redraw()
	for i in 2: await process_frame
	click(view,"branch:"+str(B.MUTANT))
	await process_frame
	click(view,"agent")
	click(view,"feat:0")
	await process_frame
	click(view,"learn:"+str(B.FIRE_WARD))
	check(view.card().agent==B.DEX and B.stats(view.card()).resists=={D.POISON:50,D.FIRE:25},"configure mutant from draft")
	await process_frame
	click(view,"face:4")
	await process_frame
	click(view,"book")
	await process_frame
	click(view,"prepare:1:1")
	click(view,"close")
	await process_frame
	click(view,"member:1")
	await process_frame
	click(view,"face:12")
	click(view,"save")
	check(B.restore(view.saved_path)==view.teams,"career save roundtrip")
	click(view,"play")
	for i in 5: await process_frame
	var hud=host.current.hud
	var sim=host.current.game
	check(sim.units[2].role==B.RANGER and B.BURN in sim.units[0].skills,"deploy ranger and custom book")
	key(hud,KEY_F)
	await process_frame
	var event:=InputEventMouseButton.new()
	event.pressed=true
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=hud.matrix_cell(2,0).get_center()
	hud._input(event)
	check(hud.aiming==B.MIST,"click prepared spell")
	key(hud,KEY_ESCAPE)
	key(hud,KEY_F)
	key(hud,KEY_R)
	key(hud,KEY_W)
	check(hud.aiming==B.FIREBALL,"F R W")
	key(hud,KEY_ESCAPE)
	key(hud,KEY_F2)
	key(hud,KEY_E)
	check(hud.aiming==B.DIVINE_SMITE,"career paladin E")
	key(hud,KEY_R)
	check(hud.aiming==B.SMITE_EVIL,"career paladin R")

func bouts() -> void:
	for n in range(1,9):
		for variant in 3:
			var teams:=B.defaults(n)
			for side in 2:
				for i in n:
					var c:=B.member((4*i+variant*3+side)%16)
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
