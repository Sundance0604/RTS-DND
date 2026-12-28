extends "teams.gd"
## Simulation coordinates use the map's original units. Positive Y is north.
## No Node timers: one stopped simulation clock freezes every combat action.
signal cue(kind: String, at: Vector2, actor: int, detail: String)
signal skipped(id:int, reason:String)
signal skill_released(skill:int,origin:Vector2,point:Vector2)
signal projectile_arrived(skill:int,point:Vector2)
const MAX_PLAN := 12

class Fighter:
	var id: int
	var role: int
	var side: int
	var pos: Vector2
	var hp := 0
	var max_hp := 0
	var base_ac := 0
	var level := 0
	var scores := []
	var saves := []
	var bab := 0
	var tree:=false
	var branch:=NONE
	var feats:=[]
	var crit_min:=20
	var resists:={}
	var uses:={}
	var race:=0
	var prey:=0
	var agent:=STR
	var initial_scores:=[]
	var overload_tick:=0.0
	var chase:=NONE
	var chase_time:=0.0
	var hook_target:=NONE
	var images:=0
	var buffer:=0
	var focus:=NONE
	var lure:=Vector2.ZERO
	var used_spells:={}
	var last_opponent := NONE
	var training := 0
	var bonus := 0
	var main := 0
	var con := 0
	var face := -1
	var equipment := {}
	var marked := NONE
	var skills := []
	var timers := {}
	var preparing := NONE
	var remaining := 0.0
	var aim := Vector2.ZERO
	var aim_id := NONE
	var poison_left := 0
	var poison_next := 0.0
	var poison_source := NONE
	var oily := false
	var sleet:=false
	var owners:={}

	func keys() -> Array:
		if tree: return HOTKEYS
		return ["Q","W","R"] if role==PALADIN else HOTKEYS

	func hidden() -> bool:
		return has(INVIS) or has(VEIL)

	func direct_size() -> int:
		return preload("career_rules.gd").direct_count(role,level) if tree else skills.size()

	func has(k:int) -> bool:
		if k==NET and timers.has(WEB): return true
		if k==HOLD and timers.has(SLEEP): return true
		return timers.has(k)

	func ac() -> int:
		return base_ac - (2 if has(NET) else 0) + (5 if has(SHIELD) else 0) + (3 if has(ARMOR) else 0)

	func reach() -> float:
		return REACH[role]+(35 if has(ENLARGE) and role in [WARRIOR,ROGUE,PALADIN,RANGER] else 0)

	func status() -> String:
		for effect in [SLEEP,WEB,INVIS,VEIL,OVERLOAD,MUTAGEN,DECOY]:
			if has(effect): return SKILLS[effect]
		if has(HOLD): return "定身"
		for effect in [SHIELD,MIRROR,ARMOR,QUICKEN,CHARGE,HOOK]:
			if has(effect): return SKILLS[effect]
		if has(NET): return "网缚"
		if preparing!=NONE: return SKILLS[preparing]
		if poison_left: return "中毒"
		if oily: return "油区"
		for k in [POWER_HIT,HASTE,BLESS,ENLARGE]:
			if has(k): return SKILLS[k]
		return ""
	var facing := Vector2.RIGHT
	var velocity := Vector2.ZERO
	var cd := [0.0, 0.0]
	var stun := 0.0
	var slow := 0.0
	var life := 0.0
	var swing := 0.0
	var attack_index := -1
	var motion_id := 0
	var motion_age := 0.0

	func begin_motion() -> void:
		motion_id+=1
		motion_age=0.0

	var wind := 0.0
	var victim := -1
	var victim_generation := -1
	var recovery := 0.0
	var pose := 0.0
	var casting := NONE
	var flash := 0.0
	var order := ""
	var target := -1
	var dest := Vector2.ZERO
	var skill := -1
	var last := ""
	var queued := false
	# queued gates the active order during pause. pending stores its successors.
	var pending:Array[Dictionary] = []
	var move_time := 0.0
	var generation := 0
	var dead_time := 0.0

	# Test the angle at the start of the step, then turn by the shortest arc.
	func turn_toward(direction: Vector2, dt: float, half_angle: float) -> bool:
		if direction.is_zero_approx(): return true
		var delta := facing.angle_to(direction)
		var limit := TURN_SPEED * dt
		facing = direction.normalized() if absf(delta) <= limit else facing.rotated(signf(delta) * limit).normalized()
		return absf(delta) < half_angle

	func cancel_attack() -> void:
		# A new order can cut the animation but never refunds the attack timer.
		if victim != NONE or recovery > 0.0: pose = 0.0
		wind = 0.0
		victim = NONE
		victim_generation = NONE
		recovery = 0.0

	func apply_order() -> void:
		queued = false
		# Focusing the same enemy as an automatic swing must not cancel it.
		if order == "attack" and target == victim: return
		cancel_attack()

	func reset_action() -> void:
		order = ""
		target = -1
		skill = -1
		queued = false
		cancel_attack()

	func describe() -> String:
		if hp <= 0: return "倒下"
		if stun > 0.0 and not queued: return "眩晕"
		if order == "cast": return SKILLS[skill]
		if not status().is_empty(): return status()
		if queued or last == "":
			match order:
				"move": return "移动"
				"hold": return "坚守"
				"attack": return "攻击"
				"follow": return "跟随"
				"stop": return "停止"
				"advance": return "进攻"
		if slow > 0.0: return "减速"
		return last if last != "" else "待命"

class Missile:
	var a: int
	var b: int
	var pos: Vector2
	var skill: int
	var generation: int
	var speed: float
	var delay := 0.0
	var add := 0
	var blessed := false

var units: Array[Fighter] = []
var shots: Array[Missile] = []
var rng := RandomNumberGenerator.new()
var paused := true
var auto_next := true
var winner := NONE
var scores := [0,0]
var bout := 0
var elapsed := 0.0
var next_ai := AI_START
var restart := 0.0

var teams := []
var team_size := 3
var custom := false
var zones := []
var history: Array[String] = []
var auto_blue := false

func configure(data:Array) -> bool:
	if not valid(data): return false
	teams = data.duplicate(true)
	team_size = teams[0].size()
	custom = true
	bout = 0
	scores = [0,0]
	new_round()
	return true

func _init() -> void:
	new_round()

func new_round() -> void:
	units.clear()
	shots.clear()
	bout += 1
	winner = NONE
	paused = true
	elapsed = 0.0
	next_ai = AI_START
	restart = 0.0
	history.clear()
	zones.clear()
	if custom:
		for side in 2:
			for i in team_size:
				var c:Dictionary = teams[side][i]
				var st := stats(c)
				var f := Fighter.new()
				f.id = units.size()
				f.role = st.role
				f.side = side
				f.face = c.face
				f.equipment = c.get("equipment",{}).duplicate()
				f.max_hp = st.hp
				f.hp = st.hp
				f.base_ac = st.ac
				f.level = st.level
				f.scores = st.scores
				f.saves = st.saves
				f.bab = st.bab
				f.tree = c.has("branch")
				f.branch = st.branch
				f.feats = st.feats
				f.crit_min = st.crit
				f.resists = st.resists
				f.race = c.get("race",0)
				f.prey = c.get("prey",0)
				f.agent = c.get("agent",STR)
				f.initial_scores = st.scores.duplicate()
				f.main = st.mod_main
				f.con = st.mod_con
				f.bonus = st.bonus
				f.skills = active_skills(c)
				if f.tree:
					for k in f.skills:
						if k in LIMITS: f.uses[k]=LIMITS[k]
				f.cd.resize(f.skills.size())
				f.cd.fill(0.0)
				f.facing = Vector2.RIGHT if side==0 else Vector2.LEFT
				var y := (0.5*(team_size-1)-i)*minf(192,960.0/maxi(1,team_size-1))
				f.pos = Vector2(-f.facing.x*[310,475,375,0,300,375][f.role],y)
				if team_size>=5:
					var rank := i%2
					var count := int((team_size+1-rank)/2)
					f.pos = Vector2(-f.facing.x*(295+rank*235), ((count-1)*0.5-int(i/2))*245+(rank-0.5)*92)
				units.append(f)
		return
	for i in 8:
		var f := Fighter.new()
		f.id = i
		f.side = int(i >= 3 and i < 6 or i == 7)
		f.role = i % 3 if i < 6 else WATER
		f.skills = [2*f.role,2*f.role+1] if f.role!=WATER else []
		f.max_hp = HP[f.role]
		f.base_ac = AC[f.role]
		f.bonus = BONUS[f.role]
		f.facing = Vector2.RIGHT if f.side == 0 else Vector2.LEFT
		if i < 6:
			f.pos = SPAWN[f.role]
			f.pos.x *= f.facing.x
			f.hp = HP[f.role]
		else:
			f.dead_time = 2.0
		units.append(f)

func enemy(a: Fighter, b: int) -> bool:
	if b<0 or b>=units.size() or units[b].hp<=0 or units[b].side==a.side: return false
	if not custom: return true
	var target:=units[b]
	if target.hidden(): return false
	for zone in zones:
		if zone.kind==DARK and (zone.pos.distance_to(a.pos)<=AREA[DARK])!=(zone.pos.distance_to(target.pos)<=AREA[DARK]) and a.pos.distance_to(target.pos)>165: return false
	return true

func nearest(a: Fighter) -> int:
	var best := NONE
	var dist := INF
	for b in units:
		if enemy(a,b.id):
			var d := a.pos.distance_squared_to(b.pos)
			if d < dist:
				dist = d
				best = b.id
	return best

func target_ok(f:Fighter,k:int,t:int) -> bool:
	if k==OVERLOAD: return f.has(MUTAGEN) and not f.has(OVERLOAD)
	if k in ENEMY:
		if k==DISPEL and t>=0 and t<units.size() and units[t].hidden():
			return units[t].hp>0 and units[t].side!=f.side and f.pos.distance_to(units[t].pos)<=RANGE[k]
		if k==COUNTER and (not enemy(f,t) or units[t].preparing==NONE or units[t].role!=MAGE): return false
		if k==HOOK and f.has(HOOK) and t!=f.hook_target: return false
		if k==SMITE_EVIL and f.marked==t: return false
		return enemy(f,t) and (k!=HOLD or units[t].role!=WATER)
	if k in FRIEND:
		return t>=0 and t<units.size() and units[t].side==f.side and units[t].hp>0 and (k not in [HEAL,LAY_HANDS] or units[t].hp<units[t].max_hp)
	return k!=WIND or f.hp<f.max_hp

func order_error(f:Fighter,action:String,target:int,skill:int,computer:=false) -> String:
	if winner!=NONE: return "战斗已结束"
	if f.hp<=0 or (f.side!=0 and not computer): return "无法控制该单位"
	if action == "cast":
		var slot := f.skills.find(skill)
		if slot<0: return "未装备该技能"
		if f.uses.get(skill,1)<=0: return "本战使用次数已耗尽"
		if f.has(NET) and skill in MOVEMENT: return "束缚中无法位移"
		if skill==OVERLOAD and not f.has(MUTAGEN): return "先激活突变剂"
		if f.cd[slot]>0 and not (skill==HOOK and f.has(HOOK)): return "%s 冷却还剩 %.1f 秒"%[SKILLS[skill],f.cd[slot]]
		if skill==SMITE_EVIL and target>=0 and f.marked==target: return "已标记该敌人"
		if not target_ok(f,skill,target): return "目标无效或生命已满"
	elif action=="attack" and not enemy(f,target): return "攻击目标已失效"
	elif action=="follow" and (f.id==target or target<0 or target>=units.size() or units[target].hp<=0): return "跟随目标无效"
	return ""

func command(id: int, action: String, pos := Vector2.ZERO, target := NONE, skill := NONE, computer := false, continuing := false) -> bool:
	if id < 0 or id >= units.size(): return false
	var f := units[id]
	var issue:=order_error(f,action,target,skill,computer)
	if issue!="":
		if continuing: skipped.emit(id,issue)
		return false
	if not continuing: f.pending.clear()
	if action=="cast" and skill in [BLINK,MIST,DANCE]: pos=f.pos+(pos-f.pos).limit_length(RANGE[skill])
	if action=="attack" and f.order=="attack" and f.target==target: return true
	f.move_time=0.0
	f.order = action
	f.dest = pos.limit_length(RADIUS)
	f.target = target
	f.skill = skill
	f.queued = paused or f.stun > 0.0 or f.has(HOLD)
	if not f.queued: apply_command(f)
	f.last = ""
	return true

func in_progress(f:Fighter) -> bool:
	return f.order in ["move","attack","cast"] or f.preparing!=NONE or not f.pending.is_empty()

func dispatch(f:Fighter,step:Dictionary,continuing:bool) -> bool:
	return command(f.id,step.action,step.pos,step.target,step.skill,false,continuing)

func progress_plan(f:Fighter,dt:float) -> void:
	if f.order=="attack" and not enemy(f,f.target):
		f.reset_action()
	if f.order=="move" and not f.has(NET):
		# A blocked destination must not hold the rest of the plan forever.
		f.move_time+=dt
		if f.pos.distance_to(f.dest)<=SEPARATION+28 and not landing_clear(f,f.dest):
			f.reset_action()
		elif f.move_time>=10.0:
			f.reset_action()
			skipped.emit(f.id,"移动受阻")
	if f.order!="" or f.preparing!=NONE or f.recovery>0: return
	while not f.pending.is_empty():
		if dispatch(f,f.pending.pop_front(),true): return

func apply_command(f:Fighter) -> void:
	if f.preparing == CLEAVE and f.order=="move":
		f.queued = false
		return
	f.preparing = NONE
	if custom and f.order=="cast" and f.skill in [POWER_HIT,HASTE,WIND]:
		f.queued = false
		if f.recovery>0: f.cancel_attack()
		return
	f.apply_order()

func blink_point(f: Fighter, to: Vector2,limit:=600.0) -> Vector2:
	var desired := (f.pos + (to-f.pos).limit_length(limit)).limit_length(RADIUS)
	if landing_clear(f,desired): return desired
	# Sample from the near side first. A teleport must not displace a bystander.
	var back := desired.direction_to(f.pos)
	if back == Vector2.ZERO: back = -f.facing
	for r in range(12,361,12):
		for i in 24:
			var p := desired+back.rotated(i*TAU/24)*r
			if p.length() <= RADIUS and f.pos.distance_to(p) <= limit and landing_clear(f,p):
				return p
	return f.pos

func landing_clear(f: Fighter,p: Vector2) -> bool:
	for other in units:
		if other != f and other.hp > 0 and other.pos.distance_squared_to(p) < (SEPARATION+1.0)**2:
			return false
	return true

# The simulation owns all dice. Rendering never advances this RNG.
func dice(n:int,sides:int) -> int:
	var value := 0
	for i in n: value += rng.randi_range(1,sides)
	return value

func record(f:Fighter,b:Fighter,k:int,result:String) -> void:
	var src := ("蓝" if f.side==0 else "红")+str(f.id%team_size+1)
	var dst := ("蓝" if b.side==0 else "红")+str(b.id%team_size+1)
	history.push_front("%04.1f  %s→%s  %s  %s"%[elapsed,src,dst,SKILLS[k] if k>=0 else "普攻",result])
	if history.size()>40: history.pop_back()

func wound(b:Fighter,amount:int,label:String) -> void:
	b.hp = maxi(0,b.hp-amount)
	b.flash = 0.17
	cue.emit("hit",b.pos,b.id,label+" −%d"%amount)
	if b.hp==0:
		stop_focus(b)
		b.marked=NONE
		for other in units:
			if other.marked==b.id: other.marked=NONE
		b.reset_action()
		b.pending.clear()
		b.preparing = NONE
		b.timers.clear()
		b.velocity = Vector2.ZERO
		b.poison_left = 0
		cue.emit("down",b.pos,b.id,"")

# One target roll per effect. A successful save negates control or halves
# area damage. Poison alone follows a successful weapon attack.
func saving_throw(f:Fighter,b:Fighter,k:int) -> Dictionary:
	var kind:int=SAVE_TYPE[k]
	var dc:=save_dc(k,f.level,f.main)
	var roll:=dice(1,20)
	var second:=0
	if f.branch==SHADOW and k in [PHANTASM,DECOY]:
		second=dice(1,20)
		roll=mini(roll,second)
	var bless:=dice(1,4) if b.has(BLESS) else 0
	var bonus:int=b.saves[kind]
	if b.branch==SPY and k in SAVE_SPELL_LEVEL: bonus+=modifier(b.scores[WIS])
	var saved:=succeeds(roll,bonus+bless,dc)
	var result:="成功" if saved else "失败"
	b.last="%s%s"%[SAVE_NAMES[kind],result]
	var extra:=(" 祝福+%d"%bless if bless else "")+(" 劣势" if second>0 else "")
	return {"saved":saved,"detail":"%s %d%+d%s / DC%d %s"%[SAVE_NAMES[kind],roll,bonus,extra,dc,result]}

func deal(f:Fighter,b:Fighter,k:int,parts:Dictionary,check:String,crit:=false,half:=false) -> void:
	var damage:=DamageRules.result(parts,b.resists,crit,half)
	var absorbed:=mini(b.buffer,damage.amount)
	b.buffer-=absorbed
	var amount:int=damage.amount-absorbed
	var mark:=" 重击×2" if crit else (" 半伤" if half else "")
	if amount>0:
		b.timers.erase(SLEEP)
		wound(b,amount,(SKILLS[k] if k>=0 else "普攻")+mark)
	if absorbed: damage.label+=" 护盾−%d"%absorbed
	record(f,b,k,"%s%s %s −%d"%[check,mark,damage.label,amount])

func resolve(f:Fighter,b:Fighter,k:int,shot:Missile=null) -> void:
	if b.hp<=0: return
	var boosted := k==NONE and f.has(POWER_HIT)
	var smiting := f.marked==b.id and k in [NONE,DIVINE_SMITE]
	var name:String = SKILLS[k] if k>=0 else ("强力斩" if boosted else "普攻")
	var favored:=f.branch==SLAYER and b.race==f.prey and k in WEAPON_ATTACK
	var crit:=false
	var hit:=true
	var check:="必中"
	if k in [ICE,FAN,HOLD,DANCE,MINE,PHANTASM,FIREBALL,THUNDER,BURN]:
		var save:=saving_throw(f,b,k)
		hit=not save.saved
		check=save.detail
		if not hit and k==PHANTASM:
			record(f,b,k,check+" 抵抗幻术")
			return
		if not hit and k==HOLD:
			record(f,b,k,check+"  抵抗定身")
			cue.emit("miss",b.pos,b.id,"抵抗定身")
			return
	elif k!=MAGIC:
		var add := shot.add if shot else f.bonus
		if favored: add+=2
		if f.sleet and (f.role==MAGE or k in [NET,DART,HOOK]): add-=4
		if smiting: add+=f.main
		if boosted:
			add+=3
			f.timers.erase(POWER_HIT)
		if f.role==WARRIOR and k==NONE:
			f.training=mini(f.training+1,maxi(0,f.main)) if f.last_opponent==b.id else 0
			f.last_opponent=b.id
			add+=f.training
		var blessed := shot.blessed if shot else f.has(BLESS)
		var die := dice(1,20)
		var extra := dice(1,4) if blessed else 0
		hit=succeeds(die,add+extra,b.ac())
		check="%d%+d%s / AC%d"%[die,add,"+%d"%extra if extra else "",b.ac()]
		if smiting: check+=" 辟邪"
		f.last="%d%+d/%d"%[die,add+extra,b.ac()]
		crit=DamageRules.critical(die,hit,f.crit_min) and k in WEAPON_ATTACK
		if hit and b.has(MIRROR) and b.images>0 and dice(1,b.images+1)>1:
			b.images-=1
			if b.images==0: b.timers.erase(MIRROR)
			record(f,b,k,check+" 镜影抵挡")
			return
		if not hit and k!=CLEAVE:
			cue.emit("miss",b.pos,b.id,name+" 未中")
			record(f,b,k,check+"  未中")
			return
	else:
		if b.has(SHIELD):
			record(f,b,k,"护盾术抵挡")
			return
		f.last=check
	if k in [NET,HOLD]:
		b.timers[k] = DURATION[k]
		b.cancel_attack()
		b.velocity = Vector2.ZERO
		if k==HOLD: b.preparing = NONE
		cue.emit("control",b.pos,b.id,name)
		record(f,b,k,check+"  "+("AC −2" if k==NET else "定身"))
		return
	var parts:={}
	match k:
		NONE,CLEAVE,DIVINE_SMITE,HOOK:
			var weapon:=dice(1,WEAPON[f.role])+f.main+(2 if favored else 0)
			var holy:=dice(2,8) if k==DIVINE_SMITE else 0
			if smiting: holy+=SMITE_DAMAGE
			if boosted: weapon+=dice(1,8)
			if f.has(ENLARGE): weapon+=dice(1,4)
			if k==CLEAVE and f.pos.distance_to(b.pos)>150: weapon+=dice(1,6)
			parts[WEAPON_TYPE[f.role]]=maxi(1,weapon)
			if holy: parts[DamageRules.HOLY]=holy
			if hit and f.has(CHARGE):
				parts[DamageRules.FIRE]=dice(1,6)
				f.timers.erase(CHARGE)
			if hit and k==NONE and f.branch==LIGHT:
				f.chase=b.id
				f.chase_time=2.0
			if k==HOOK:
				f.timers[HOOK]=3.0
				f.hook_target=b.id
		ICE: parts[DamageRules.COLD]=maxi(1,dice(3,8)+f.main)
		FROST:
			parts[DamageRules.COLD]=dice(2 if f.level>=5 else 1,6)
			b.slow=maxf(b.slow,2.0)
		MAGIC: parts[DamageRules.FORCE]=dice(1,4)+1
		FAN,DANCE: parts[DamageRules.PIERCE]=maxi(1,dice(3,6)+f.main)
		PHANTASM: parts[DamageRules.MIND]=dice(4,8)
		FIREBALL,BURN,MINE: parts[DamageRules.FIRE]=dice(5 if k==FIREBALL else 3,6)
		THUNDER:
			parts[DamageRules.THUNDER]=dice(2,8)
			if hit: b.pos=(b.pos+f.pos.direction_to(b.pos)*180).limit_length(RADIUS)
		DART:
			parts[DamageRules.POISON]=maxi(1,dice(1,4)+f.main)
			var save:=saving_throw(f,b,DART)
			check+="  "+str(save.detail)
			if not save.saved:
				if b.poison_left==0: b.poison_next=1.0
				b.poison_left=4
				b.poison_source=f.id
	deal(f,b,POWER_HIT if boosted else k,parts,check,crit,not hit)

func start_cast(f:Fighter,k:int,t:int,point:Vector2) -> void:
	if f.skill!=k or not target_ok(f,k,t): return
	f.order=""
	f.skill=NONE
	f.target=NONE
	if not WINDUP.has(k):
		release(f,k,t,point)
		return
	f.cancel_attack()
	f.begin_motion()
	f.preparing=k
	f.remaining=WINDUP[k]
	f.aim_id=t
	f.aim=point
	if f.pos.distance_to(point)>1: f.facing=f.pos.direction_to(point)
	# 准备充分 only bypasses this spell's first windup. Orders still have to
	# reach a legal target, pay cooldown, and use the normal projectile.
	if f.role==MAGE and not f.used_spells.has(k):
		f.preparing=NONE
		f.remaining=0.0
		release(f,k,t,point)

func maintaining(f:Fighter) -> bool:
	if f.focus==NONE: return false
	for z in zones:
		if z.source==f.id and z.kind==f.focus: return true
	for b in units:
		if b.has(f.focus) and b.owners.get(f.focus,NONE)==f.id: return true
	return false

func stop_focus(f:Fighter) -> void:
	var k:=f.focus
	if k==NONE: return
	f.focus=NONE
	for b in units:
		if b.owners.get(k,NONE)==f.id:
			b.owners.erase(k)
			if b.has(k) and k==QUICKEN: b.slow=maxf(1,b.slow)
			b.timers.erase(k)
	for z in zones.duplicate():
		if z.source==f.id and z.kind==k: zones.erase(z)

func timed(f:Fighter,b:Fighter,k:int,duration:float) -> void:
	b.timers[k]=duration
	b.owners[k]=f.id

func mutate(f:Fighter,amount:int) -> void:
	var next:int=f.initial_scores[f.agent]+amount
	var delta:=modifier(next)-modifier(f.scores[f.agent])
	f.scores[f.agent]=next
	match f.agent:
		STR:
			f.main+=delta
			f.bonus+=delta
			f.training=mini(f.training,maxi(0,f.main))
		CON:
			f.con+=delta
			f.saves[FORT]+=delta
			f.max_hp+=8*delta
			f.hp=maxi(1,f.hp+8*delta)
		DEX:
			f.base_ac+=delta
			f.saves[REFLEX]+=delta

func affected(f:Fighter,b:Fighter) -> bool:
	return b.hp>0 and (b.side!=f.side or (f.tree and f.role==MAGE and f.branch!=MASTER and b!=f))

func in_blast(f:Fighter,pos:Vector2,k:int,point:Vector2) -> bool:
	if k==BURN: return f.pos.distance_to(pos)<=RANGE[k] and f.pos.direction_to(pos).dot(f.facing)>=0.7
	return point.distance_to(pos)<=AREA[k]

func burst(f:Fighter,k:int,point:Vector2) -> void:
	if k==THUNDER: point=f.pos
	if k in [FIREBALL,BURN,MINE]:
		for z in zones.duplicate():
			if z.kind!=WEB: continue
			if in_blast(f,z.pos,k,point) or (k!=BURN and point.distance_to(z.pos)<=AREA[k]+AREA[WEB]):
				zones.erase(z)
	if k==DANCE: cue.emit("fan",point,f.id,SKILLS[k])
	elif k==BURN: cue.emit("flame",f.pos,f.id,str(f.facing.angle()))
	elif k in [MINE,FIREBALL]: cue.emit("blast",point,f.id,str(AREA[k]))
	elif k==THUNDER: cue.emit("wave",point,f.id,str(AREA[k]))
	else: cue.emit("illusion",point,f.id,str(AREA[k]))
	var targets: Array[Fighter]=[]
	for b in units:
		if affected(f,b) and in_blast(f,b.pos,k,point): targets.append(b)
	if k==SLEEP:
		targets.sort_custom(func(a,b): return a.hp<b.hp)
		var pool:=dice(5,8)
		for b in targets:
			if b.hp>pool: break
			pool-=b.hp
			b.cancel_attack()
			b.preparing=NONE
			timed(f,b,k,2.0)
			record(f,b,k,"睡眠 2 秒")
		return
	for b in targets:
		if k==DECOY:
			var save:=saving_throw(f,b,k)
			if not save.saved:
				b.lure=point
				b.cancel_attack()
				b.preparing=NONE
				timed(f,b,k,2.0)
			record(f,b,k,save.detail)
		else: resolve(f,b,k)

func add_zone(f:Fighter,k:int,point:Vector2) -> void:
	if k==MINE:
		var mines:=zones.filter(func(z): return z.source==f.id and z.kind==MINE)
		if mines.size()>=maxi(1,modifier(f.scores[WIS])): zones.erase(mines[0])
	zones.append({"kind":k,"side":f.side,"pos":point,"end":elapsed+AREA_TIME[k],"source":f.id,"inside":{}})
	record(f,f,k,"持续 %d 秒"%AREA_TIME[k])

func release(f:Fighter,k:int,t:int,point:Vector2) -> void:
	var slot:=f.skills.find(k)
	var follow:=k==HOOK and f.has(HOOK)
	if slot<0 or (f.cd[slot]>0 and not follow) or not target_ok(f,k,t) or f.uses.get(k,1)<=0: return
	if k in MOVEMENT:
		if f.has(NET): return
		if k!=HOOK or follow:
			point=blink_point(f,point,RANGE[k])
			if point.distance_to(f.pos)<1 and k not in [CHARGE,HOOK]: return
	if not follow: f.cd[slot]=CD[k]
	if k in f.uses: f.uses[k]-=1
	f.timers.erase(INVIS)
	f.timers.erase(VEIL)
	if f.tree and k in CONCENTRATION:
		stop_focus(f)
		f.focus=k
	if f.role==MAGE: f.used_spells[k]=true
	f.last=SKILLS[k]
	if k==BURN and point!=f.pos: f.facing=f.pos.direction_to(point)
	skill_released.emit(k,f.pos,units[t].pos if k in ENEMY or k in FRIEND else point)
	if WINDUP.has(k):
		f.recovery=BACKSWING
		f.casting=k
		f.pose=BACKSWING
	elif f.victim==NONE:
		f.begin_motion()
		f.casting=k
		f.pose=0.38
	match k:
		POWER_HIT,HASTE:
			f.timers[k]=DURATION[k]
			cue.emit("buff",f.pos,f.id,SKILLS[k])
			record(f,f,k,"生效")
		WIND,HEAL,LAY_HANDS:
			var ally := f if k==WIND else units[t]
			var amount := mini(ally.max_hp-ally.hp,dice(2,8)+(f.con+4 if k==WIND else f.main))
			if k==LAY_HANDS: amount=mini(ally.max_hp-ally.hp,amount+4)
			ally.hp+=amount
			cue.emit("heal",ally.pos,ally.id,"+%d"%amount)
			record(f,ally,k,"+%d"%amount)
		BLESS,ENLARGE:
			for ally in units:
				if ally.side!=f.side or ally.hp<=0: continue
				if (ally.id==t if k==ENLARGE else ally.pos.distance_to(point)<=AREA[BLESS]):
					timed(f,ally,k,DURATION[k])
					cue.emit("buff",ally.pos,ally.id,SKILLS[k])
					record(f,ally,k,"生效")
		CLEAVE,ICE,FAN:
			var center := point if k==ICE else f.pos
			cue.emit("ice" if k==ICE else ("fan" if k==FAN else "cleave"),center,f.id,"")
			for b in units:
				if b.side!=f.side and b.hp>0 and center.distance_to(b.pos)<=AREA[k]: resolve(f,b,k)
		GREASE,WEB,SLEET,MINE,DARK: add_zone(f,k,point)
		CHARGE,HOOK:
			if k==HOOK and not follow:
				resolve(f,units[t],k)
				f.pos=blink_point(f,f.pos+point.direction_to(f.pos)*140,140)
			else:
				f.pos=point
				if k==CHARGE: timed(f,f,k,TIMED[k])
				else: f.timers.erase(HOOK)
				record(f,units[t],k,"突进")
			cue.emit("blink",f.pos,f.id,"")
		MUTAGEN,OVERLOAD:
			if k==MUTAGEN:
				timed(f,f,k,4.0)
				mutate(f,3)
			else:
				timed(f,f,k,f.timers[MUTAGEN])
				f.overload_tick=1.0
				mutate(f,6)
			record(f,f,k,ABILITY_NAMES[f.agent]+str(f.scores[f.agent]))
			cue.emit("buff",f.pos,f.id,SKILLS[k])
		SHIELD,ARMOR,INVIS,VEIL,MIRROR,QUICKEN,FALSE_LIFE:
			var ally:=units[t] if k in FRIEND else f
			if k==FALSE_LIFE: ally.buffer=maxi(ally.buffer,dice(1,4)+6)
			else: timed(f,ally,k,TIMED[k])
			if k==MIRROR: ally.images=3
			cue.emit("buff",ally.pos,ally.id,SKILLS[k])
			record(f,ally,k,"生效")
		FIREBALL,BURN,THUNDER,SLEEP,DECOY: burst(f,k,point)
		PHANTASM,FROST: resolve(f,units[t],k)
		COUNTER:
			units[t].preparing=NONE
			record(f,units[t],k,"打断")
		DISPEL:
			var victim:=units[t]
			stop_focus(victim)
			for effect in [BLESS,ENLARGE,QUICKEN,SHIELD,ARMOR,MIRROR,INVIS,VEIL]:
				victim.timers.erase(effect)
			victim.buffer=0
			record(f,victim,k,"驱散")
		MAGIC,DART,NET:
			for index in (missile_count(f.level) if k==MAGIC else 1):
				launch(f,t,k)
				shots.back().delay=index*0.1
		SMITE_EVIL:
			f.marked=t
			cue.emit("oath",units[t].pos,t,SKILLS[k])
			record(f,units[t],k,"命中 +%d  伤害 +%d"%[f.main,SMITE_DAMAGE])
		DIVINE_SMITE:
			cue.emit("divine",units[t].pos,t,SKILLS[k])
			resolve(f,units[t],k)
		HOLD: resolve(f,units[t],k)
		BLINK,MIST,DANCE:
			if k==DANCE: burst(f,k,point)
			cue.emit("blink",f.pos,f.id,"")
			f.pos=point
			cue.emit("blink",point,f.id,"")
			record(f,f,k,"位移")

func execute_spell(f:Fighter,k:int,t:int,point:Vector2,started:bool,dt:float) -> void:
	if not target_ok(f,k,t):
		f.preparing=NONE
		f.reset_action()
		return
	if k in ENEMY or k in FRIEND: point=units[t].pos
	var reach:float=RANGE[k]+(35 if k==DIVINE_SMITE and f.has(ENLARGE) else 0)
	if (k in ENEMY or k in FRIEND or (k in GROUND and k not in [BLINK,MIST,DANCE])) and f.pos.distance_to(point)>reach:
		f.preparing=NONE
		f.order="cast"
		f.target=t
		f.skill=k
		f.dest=point
		walk(f,point,dt,t)
		return
	if started:
		f.preparing=NONE
		release(f,k,t,point)
	else:
		start_cast(f,k,t,point)

func status_tick(f:Fighter,dt:float) -> void:
	f.chase_time=maxf(0.0,f.chase_time-dt)
	if f.has(OVERLOAD):
		f.overload_tick-=dt
		if f.overload_tick<=0.00001:
			f.overload_tick+=1.0
			wound(f,3,"过载")
			record(f,f,OVERLOAD,"生命 −3")
			if f.hp<=0: return
	for k in f.timers.keys():
		f.timers[k]-=dt
		if f.timers[k]<=0.00001:
			f.timers.erase(k)
			if k==MUTAGEN: mutate(f,0)
			if k==QUICKEN: f.slow=maxf(f.slow,1.0)
	f.oily=false
	f.sleet=false
	for zone in zones.duplicate():
		var source:=units[zone.source]
		var kind:int=zone.kind
		if kind==DARK or not affected(source,f): continue
		var distance:=f.pos.distance_to(zone.pos)
		if distance>AREA[kind]:
			zone.inside.erase(f.id)
			continue
		if kind==MINE:
			if distance<=90:
				zones.erase(zone)
				burst(source,MINE,zone.pos)
				if f.hp<=0: return
			continue
		if not zone.inside.has(f.id):
			var save:=saving_throw(source,f,kind)
			zone.inside[f.id]=not save.saved
			record(source,f,kind,save.detail)
		if not zone.inside[f.id]: continue
		if kind==WEB: timed(source,f,WEB,dt*1.1)
		else:
			f.oily=true
			if kind==SLEET: f.sleet=true
	if f.poison_left>0:
		f.poison_next-=dt
		if f.poison_next<=0.00001:
			f.poison_next+=1
			f.poison_left-=1
			var amount := dice(1,4)
			deal(units[f.poison_source],f,DART,{DamageRules.POISON:amount},"毒伤")

func tactics(side:int) -> void:
	for f in units:
		if f.side!=side or f.hp<=0 or f.has(HOLD) or f.preparing!=NONE or f.order=="cast": continue
		var t:=f.marked if enemy(f,f.marked) else nearest(f)
		if t<0: continue
		var d:=f.pos.distance_to(units[t].pos)
		for k in f.skills:
			if f.uses.get(k,1)<=0 or (f.cd[f.skills.find(k)]>0 and not (k==HOOK and f.has(HOOK))): continue
			if k in CONCENTRATION and maintaining(f): continue
			if k==CHARGE and d<=140: continue
			if k==MIST and d<290: continue
			var target:=NONE
			var p:=f.pos
			if k in FRIEND:
				var score:=-1.0
				for ally in units:
					if ally.side!=side or ally.hp<=0 or ally.has(k) or ally.pos.distance_to(f.pos)>RANGE[k]: continue
					var priority:=float(ally.max_hp-ally.hp) if k in [HEAL,LAY_HANDS] else (2.0 if ally.role in [WARRIOR,PALADIN] else 1.0)
					if priority>score:
						score=priority
						target=ally.id
				if target<0 or (k in [HEAL,LAY_HANDS] and score<7): continue
				p=units[target].pos
			elif k in ENEMY:
				if d>RANGE[k] or units[t].has(k): continue
				if k==SMITE_EVIL and f.marked==t: continue
				if k==DIVINE_SMITE and f.marked!=t and SMITE_EVIL in f.skills and f.cd[f.skills.find(SMITE_EVIL)]<=0: continue
				target=t
				p=units[t].pos
			elif k in GROUND:
				if d>RANGE[k] or (k==BLINK and (d<300 or f.has(NET))): continue
				p=units[t].pos
			elif k==WIND:
				if f.max_hp-f.hp<12: continue
			elif k in [SHIELD,VEIL,OVERLOAD,MUTAGEN,MIRROR,FALSE_LIFE]:
				if d>450: continue
			elif k in [POWER_HIT,HASTE]:
				if d>235 or f.has(NET): continue
			elif d>RANGE[k]: continue
			if command(f.id,"cast",p,target,k,true): break

func strike(a: Fighter,b: Fighter,k: int,damage: int) -> void:
	if b.hp <= 0: return
	var die := rng.randi_range(1,20)
	var add: int = HIT_BONUS[k] if k >= 0 and HIT_BONUS[k] >= 0 else BONUS[a.role]
	var armor: int = AC[b.role]
	var hit := die+add >= armor
	var prefix := ""
	if k >= 0: prefix = ["飞锤 ","敲地 ","冰风暴 ","","刀扇 ",""][k]
	if not hit:
		damage = floori(damage * ON_MISS[k]) if k >= 0 else 0
		if damage > 0: prefix += "半伤 "
	a.last = "%d+%d/%d" % [die,add,armor]
	b.hp = maxi(0,b.hp-damage)
	if damage > 0: b.flash = 0.17
	cue.emit("hit" if damage > 0 else "miss",b.pos,b.id,prefix+("−%d"%damage if damage else "未中"))
	if b.hp == 0:
		b.reset_action()
		b.velocity = Vector2.ZERO
		b.stun = 0.0
		cue.emit("down",b.pos,b.id,"")
	elif hit and k == HAMMER:
		b.stun = STUN_TIME
		b.cancel_attack()
		b.velocity = Vector2.ZERO
	elif hit and k == CLAP:
		b.slow = SLOW_TIME

func launch(f: Fighter,t: int,k: int) -> void:
	var m := Missile.new()
	m.a = f.id
	m.b = t
	m.generation = units[t].generation
	m.skill = k
	m.pos = f.pos
	m.speed = HAMMER_SPEED if k == HAMMER else (900.0 if k in [NET,MAGIC] else (1000.0 if k==DART else MISSILE_SPEED))
	m.add=f.bonus
	m.blessed=f.has(BLESS)
	shots.append(m)

func projectiles(dt: float) -> void:
	for i in range(shots.size()-1,-1,-1):
		var m := shots[i]
		var a := units[m.a]
		var b := units[m.b]
		if b.hp <= 0 or b.generation != m.generation:
			shots.remove_at(i)
			continue
		if m.delay>0.00001:
			m.delay-=dt
			continue
		m.pos = m.pos.move_toward(b.pos,dt*m.speed)
		if m.pos.distance_to(b.pos) <= 18:
			shots.remove_at(i)
			projectile_arrived.emit(m.skill,b.pos)
			if custom:
				resolve(a,b,m.skill,m)
				continue
			strike(a,b,m.skill,POWER[HAMMER] if m.skill == HAMMER else DAMAGE[a.role])

func summon(f: Fighter) -> void:
	var i := 6+f.side
	var w := Fighter.new()
	w.id = i
	w.side = f.side
	w.role = WATER
	w.generation = units[i].generation+1
	w.pos = (f.pos+Vector2(105 if f.side == 0 else -105,-80)).limit_length(RADIUS)
	w.facing = f.facing
	w.hp = HP[WATER]
	w.max_hp = w.hp
	w.base_ac = AC[WATER]
	w.bonus = BONUS[WATER]
	w.life = WATER_LIFE
	units[i] = w
	cue.emit("water",w.pos,i,"")

func cast(f: Fighter,k: int,t: int,point: Vector2) -> void:
	if f.stun > 0 or f.hp <= 0 or f.cd[k%2] > 0: return
	if k == HAMMER and not enemy(f,t): return
	f.cd[k%2] = CD[k]
	f.cancel_attack()
	f.begin_motion()
	f.casting = k
	f.pose = 0.38
	f.last = SKILLS[k]
	skill_released.emit(k,f.pos,units[t].pos if k==HAMMER else point)
	if point.distance_to(f.pos) > 1: f.facing = f.pos.direction_to(point)
	match k:
		HAMMER:
			launch(f,t,k)
		SUMMON:
			summon(f)
		BLINK:
			cue.emit("blink",f.pos,f.id,"")
			f.pos = blink_point(f,point)
			cue.emit("blink",f.pos,f.id,"")
		_:
			var center := point if k == ICE else f.pos
			var radius: float = ICE_RADIUS if k == ICE else RANGE[k]
			cue.emit("ice" if k == ICE else ("clap" if k == CLAP else "fan"),center,f.id,"")
			for b in units:
				if enemy(f,b.id) and center.distance_to(b.pos) <= radius:
					strike(f,b,k,POWER[k])

func red_turn() -> void:
	for i in range(3,6):
		var f := units[i]
		if f.hp == 0 or f.stun > 0: continue
		var t := nearest(f)
		if t < 0: continue
		var p := units[t].pos
		var d := f.pos.distance_to(p)
		match f.role:
			WARRIOR:
				if f.cd[0] <= 0 and d <= RANGE[HAMMER]: cast(f,HAMMER,t,p)
				elif f.cd[1] <= 0 and d <= RANGE[CLAP]: cast(f,CLAP,t,f.pos)
			MAGE:
				if f.cd[1] <= 0: cast(f,SUMMON,t,f.pos)
				elif f.cd[0] <= 0 and d <= RANGE[ICE]: cast(f,ICE,t,p)
			ROGUE:
				if f.cd[0] <= 0 and d <= RANGE[FAN]: cast(f,FAN,t,f.pos)
				elif f.cd[1] <= 0 and d > RANGE[FAN] and d <= RANGE[BLINK]: cast(f,BLINK,t,p)

# Open-ground steering. Walk around an intervening body; resolve overlap
# separately so an attack target can't be pushed away indefinitely.
func walk(f: Fighter, goal: Vector2, dt: float, ignore := NONE) -> void:
	if f.has(NET) or f.has(HOLD): return
	var dir := f.pos.direction_to(goal)
	var reach := minf(195.0,f.pos.distance_to(goal))
	for b in units:
		if b == f or b.id == ignore or b.hp <= 0: continue
		var off := b.pos-f.pos
		var along := dir.dot(off)
		var across := dir.cross(off)
		if along <= 0 or along >= reach or absf(across) > 103: continue
		var turn := -1.0 if across > 0 else 1.0
		dir = dir.rotated(turn*clampf((SEPARATION+1.0-absf(across))/maxf(along,45.0),0,1.15))
	if not f.turn_toward(dir,dt,MOVE_HALF_ANGLE): return
	var speed:float=SPEED[f.role]
	if MOBILE in f.feats: speed*=1.08
	if f.has(VEIL) or f.has(QUICKEN): speed*=1.30
	if f.chase_time>0 and dir.dot(f.pos.direction_to(units[f.chase].pos))>0.7: speed*=1.15
	f.velocity = f.facing*minf(speed*(SLOW_FACTOR if f.slow > 0 or f.oily or f.preparing==CLEAVE else 1.0),f.pos.distance_to(goal)/dt)
	f.pos = (f.pos+dt*f.velocity).limit_length(RADIUS)

func separate() -> void:
	for a in units:
		if a.hp <= 0: continue
		for j in range(a.id+1,units.size()):
			var b := units[j]
			if b.hp <= 0: continue
			var diff := b.pos-a.pos
			var d := diff.length()
			if d >= SEPARATION: continue
			var push := (diff/d if d > 0.001 else Vector2.UP)*(SEPARATION-d)
			var share := 0.5
			if a.velocity.length_squared() > 0 and b.velocity == Vector2.ZERO: share = 0.92
			elif b.velocity.length_squared() > 0 and a.velocity == Vector2.ZERO: share = 0.08
			a.pos = (a.pos-push*share).limit_length(RADIUS)
			b.pos = (b.pos+push*(1.0-share)).limit_length(RADIUS)

func step_attack(f: Fighter,dt: float) -> void:
	# The damage point can pass while turning. Keep the original target locked
	# until facing is valid again, or cancel if it dies or escapes the buffer.
	if f.victim != NONE:
		var b := units[f.victim]
		if not enemy(f,b.id) or b.generation != f.victim_generation or f.pos.distance_to(b.pos) > f.reach()+MOTION_BUFFER:
			f.cancel_attack()
			return
		var ready := f.turn_toward(b.pos-f.pos,dt,ATTACK_HALF_ANGLE)
		f.wind = maxf(0.0,f.wind-dt)
		f.pose = f.wind + BACKSWING
		if f.wind > 0.00001: return
		f.wind=0.0
		if not ready:
			# Wait just short of contact when an enemy crosses behind the attacker.
			f.motion_age=maxf(0.0,float(ATTACK_MARKERS[f.role][f.attack_index][1])-dt)
			return
		f.victim = NONE
		f.victim_generation = NONE
		f.recovery = BACKSWING
		if f.role == MAGE or f.role == WATER:
			launch(f,b.id,NONE)
		else:
			if custom: resolve(f,b,NONE)
			else: strike(f,b,NONE,DAMAGE[f.role])
		return
	if f.recovery > 0.0:
		f.recovery = maxf(0.0,f.recovery-dt)
		if f.recovery > 0.0: return
	if f.order == "attack" and not enemy(f,f.target): f.reset_action()
	var target := f.target if f.order == "attack" else nearest(f)
	if f.order=="" and enemy(f,f.marked): target=f.marked
	if target < 0: return
	var p := units[target].pos
	var dist := f.pos.distance_to(p)
	if dist > f.reach():
		if f.order == "advance" and dist > 430 and f.pos.distance_to(f.dest) > 28:
			walk(f,f.dest,dt)
		elif f.order != "hold":
			walk(f,p,dt,target)
		return
	if not f.turn_toward(p-f.pos,dt,ATTACK_HALF_ANGLE) or f.swing > 0.0: return
	f.timers.erase(VEIL)
	f.timers.erase(INVIS)
	f.swing = PERIOD[f.role]
	f.victim = target
	f.victim_generation = units[target].generation
	f.attack_index=(f.attack_index+1)%ATTACK_MARKERS[f.role].size()
	f.begin_motion()
	f.wind = ATTACK_MARKERS[f.role][f.attack_index][1]
	f.casting = NONE
	f.pose = f.wind+BACKSWING

func step_fighter(f: Fighter,dt: float) -> void:
	f.velocity = Vector2.ZERO
	if f.hp <= 0:
		f.dead_time += dt
		return
	if f.role == WATER:
		f.life -= dt
		if f.life <= 0.00001:
			f.hp = 0
			f.reset_action()
			cue.emit("water",f.pos,f.id,"")
			return
	for j in f.cd.size():
		f.cd[j] = maxf(0,f.cd[j]-dt)
		if f.cd[j] < 0.00001: f.cd[j] = 0.0
	f.pose = maxf(0,f.pose-dt)
	f.flash = maxf(0,f.flash-dt)
	f.slow = maxf(0,f.slow-dt)
	f.swing = maxf(0,f.swing-dt*(1.5 if f.has(HASTE) else 1.0)*(1.3 if f.has(QUICKEN) else 1.0))
	if f.swing < 0.00001: f.swing = 0.0
	if f.stun > 0:
		f.stun = maxf(0,f.stun-dt)
		return
	if f.has(HOLD): return
	if f.has(DECOY):
		walk(f,f.lure,dt)
		return
	f.motion_age+=dt
	if f.queued: apply_command(f)
	if custom:
		if not f.pending.is_empty():
			if f.preparing==NONE and f.order=="" and f.recovery>0:
				f.recovery=maxf(0.0,f.recovery-dt)
				return
			progress_plan(f,dt)
		if f.preparing!=NONE:
			f.remaining-=dt
			if f.preparing==CLEAVE and f.order=="move": walk(f,f.dest,dt)
			if f.remaining<=0.00001: execute_spell(f,f.preparing,f.aim_id,f.aim,true,dt)
			return
		if f.order=="cast":
			if f.has(NET) and f.skill in MOVEMENT: return
			execute_spell(f,f.skill,f.target,f.dest,false,dt)
			return
		if f.has(NET): return
	if f.order == "cast":
		var k := f.skill
		var point := f.dest
		if k == HAMMER:
			if not enemy(f,f.target):
				f.reset_action()
				return
			point = units[f.target].pos
		if (k == HAMMER or k == ICE) and f.pos.distance_to(point) > RANGE[k]:
			walk(f,point,dt,f.target)
			return
		var t := f.target
		f.reset_action()
		cast(f,k,t,point)
		return
	if f.order == "move" or f.order == "follow":
		if f.order == "follow":
			if units[f.target].hp <= 0:
				f.reset_action()
				return
			f.dest = units[f.target].pos
			if f.pos.distance_to(f.dest) <= 160: return
		if f.pos.distance_to(f.dest) <= 30:
			f.reset_action()
		else:
			walk(f,f.dest,dt,f.target)
		return
	if f.order == "stop": return
	step_attack(f,dt)

func tick(dt: float) -> void:
	if paused: return
	if winner != NONE:
		if auto_next:
			restart -= dt
			if restart <= 0.00001: new_round()
		return
	elapsed += dt
	if custom:
		for i in range(zones.size()-1,-1,-1):
			if zones[i].end<=elapsed+0.00001: zones.remove_at(i)
		for f in units:
			if f.hp>0: status_tick(f,dt)
	projectiles(dt)
	for f in units: step_fighter(f,dt)
	separate()
	if elapsed+0.00001 >= next_ai:
		next_ai += AI_PERIOD
		if custom:
			tactics(1)
			if auto_blue: tactics(0)
		else: red_turn()
	if custom:
		var alive:=[false,false]
		for f in units:
			if f.hp>0: alive[f.side]=true
		if not alive[0] or not alive[1]:
			winner=0 if alive[0] else (1 if alive[1] else 2)
			if winner<2: scores[winner]+=1
			restart=RESTART_TIME
		return
	for team in 2:
		var j := team*3
		if units[j].hp + units[j+1].hp + units[j+2].hp == 0:
			winner = 1-team
			scores[winner] += 1
			restart = RESTART_TIME
			return
