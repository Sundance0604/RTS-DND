extends RefCounted
## Simulation coordinates use the map's original units. Positive Y is north.
## No Node timers: one stopped simulation clock freezes every combat action.
signal cue(kind: String, at: Vector2, actor: int, detail: String)

enum { WARRIOR, MAGE, ROGUE, WATER }
enum { HAMMER, CLAP, ICE, SUMMON, FAN, BLINK }
const ROLES = ["战士", "法师", "刺客", "水元素"]
const SKILLS = ["风暴之锤", "雷霆一击", "冰风暴", "召唤水元素", "刀扇", "闪烁"]
const HP = [96, 54, 68, 35]
const AC = [16, 12, 14, 12]
const BONUS = [6, 5, 7, 5]
const DAMAGE = [8, 5, 7, 5]
const PERIOD = [1.6, 1.9, 1.25, 1.8]
const SPEED = [265.0, 270.0, 300.0, 230.0]
const REACH = [131.0, 600.0, 125.0, 450.0]
# Warsmash behavior model (see README). These are local tuning values.
const TURN_SPEED := 10.0 # radians/second, independent of simulation tick rate
const MOVE_HALF_ANGLE := PI / 4.0
const ATTACK_HALF_ANGLE := PI / 8.0
const MOTION_BUFFER := 50.0
const DAMAGE_POINT := 0.27
const BACKSWING := 0.19
const ATTACK_DURATION := DAMAGE_POINT + BACKSWING
const CD = [7.0, 8.0, 8.0, 18.0, 6.0, 5.0]
const RANGE = [600.0, 300.0, 800.0, 0.0, 350.0, 600.0]
const RADIUS = 878.0
const SPAWN = [Vector2(-235,0), Vector2(-470,165), Vector2(-320,-205)]
const NONE = -1

class Fighter:
	var id: int
	var role: int
	var side: int
	var pos: Vector2
	var hp := 0
	var facing := Vector2.RIGHT
	var velocity := Vector2.ZERO
	var cd := [0.0, 0.0]
	var stun := 0.0
	var slow := 0.0
	var life := 0.0
	var swing := 0.0
	var wind := 0.0
	var victim := -1
	var victim_generation := -1
	var recovery := 0.0
	var pose := 0.0
	var flash := 0.0
	var order := ""
	var target := -1
	var dest := Vector2.ZERO
	var skill := -1
	var last := ""
	var queued := false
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

var units: Array[Fighter] = []
var shots: Array[Missile] = []
var rng := RandomNumberGenerator.new()
var paused := true
var auto_next := true
var winner := NONE
var scores := [0,0]
var bout := 0
var elapsed := 0.0
var next_ai := 1.8
var restart := 0.0

func _init() -> void:
	new_round()

func new_round() -> void:
	units.clear()
	shots.clear()
	bout += 1
	winner = NONE
	paused = true
	elapsed = 0.0
	next_ai = 1.8
	restart = 0.0
	for i in 8:
		var f := Fighter.new()
		f.id = i
		f.side = int(i >= 3 and i < 6 or i == 7)
		f.role = i % 3 if i < 6 else WATER
		f.facing = Vector2.RIGHT if f.side == 0 else Vector2.LEFT
		if i < 6:
			f.pos = SPAWN[f.role]
			f.pos.x *= f.facing.x
			f.hp = HP[f.role]
		else:
			f.dead_time = 2.0
		units.append(f)

func enemy(a: Fighter, b: int) -> bool:
	return b >= 0 and b < units.size() and units[b].hp > 0 and units[b].side != a.side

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

func command(id: int, action: String, pos := Vector2.ZERO, target := NONE, skill := NONE) -> bool:
	if id < 0 or id >= units.size() or winner != NONE: return false
	var f := units[id]
	if f.hp <= 0 or f.side != 0: return false
	if action == "cast":
		if f.role == WATER or skill < 0 or skill / 2 != f.role or f.cd[skill%2] > 0: return false
		if skill == HAMMER and not enemy(f,target): return false
		if skill == BLINK: pos = blink_point(f,pos)
	elif action == "attack":
		if not enemy(f,target): return false
		if f.order == "attack" and f.target == target: return true
	elif action == "follow" and (id == target or target < 0 or target >= units.size() or units[target].hp <= 0): return false
	f.order = action
	f.dest = pos.limit_length(RADIUS)
	f.target = target
	f.skill = skill
	f.queued = paused or f.stun > 0.0
	if not f.queued: f.apply_order()
	f.last = ""
	return true

func blink_point(f: Fighter, to: Vector2) -> Vector2:
	var desired := (f.pos + (to-f.pos).limit_length(RANGE[BLINK])).limit_length(RADIUS)
	if landing_clear(f,desired): return desired
	# Sample from the near side first. A teleport must not displace a bystander.
	var back := desired.direction_to(f.pos)
	if back == Vector2.ZERO: back = -f.facing
	for r in range(12,361,12):
		for i in 24:
			var p := desired+back.rotated(i*TAU/24)*r
			if p.length() <= RADIUS and f.pos.distance_to(p) <= RANGE[BLINK] and landing_clear(f,p):
				return p
	return f.pos

func landing_clear(f: Fighter,p: Vector2) -> bool:
	for other in units:
		if other != f and other.hp > 0 and other.pos.distance_squared_to(p) < 104.0*104.0:
			return false
	return true

func strike(a: Fighter,b: Fighter,k: int,damage: int) -> void:
	if b.hp <= 0: return
	var die := rng.randi_range(1,20)
	var add: int = 7 if k == ICE else BONUS[a.role]
	var armor: int = AC[b.role]
	var hit := die+add >= armor
	var prefix := ""
	if k >= 0: prefix = ["飞锤 ","敲地 ","冰风暴 ","","刀扇 ",""][k]
	if not hit:
		damage = damage / 2 if k == ICE else 0
		if k == ICE: prefix += "半伤 "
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
		b.stun = 1.5
		b.cancel_attack()
		b.velocity = Vector2.ZERO
	elif hit and k == CLAP:
		b.slow = 2.0

func launch(f: Fighter,t: int,k: int) -> void:
	var m := Missile.new()
	m.a = f.id
	m.b = t
	m.generation = units[t].generation
	m.skill = k
	m.pos = f.pos
	m.speed = 1280.0 if k == HAMMER else 840.0
	shots.append(m)

func projectiles(dt: float) -> void:
	for i in range(shots.size()-1,-1,-1):
		var m := shots[i]
		var a := units[m.a]
		var b := units[m.b]
		if b.hp <= 0 or b.generation != m.generation:
			shots.remove_at(i)
			continue
		m.pos = m.pos.move_toward(b.pos,dt*m.speed)
		if m.pos.distance_to(b.pos) <= 18:
			shots.remove_at(i)
			strike(a,b,m.skill,12 if m.skill == HAMMER else DAMAGE[a.role])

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
	w.life = 15.0
	units[i] = w
	cue.emit("water",w.pos,i,"")

func cast(f: Fighter,k: int,t: int,point: Vector2) -> void:
	if f.stun > 0 or f.hp <= 0 or f.cd[k%2] > 0: return
	if k == HAMMER and not enemy(f,t): return
	f.cd[k%2] = CD[k]
	f.cancel_attack()
	f.pose = 0.38
	f.last = SKILLS[k]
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
			var radius: float = 260.0 if k == ICE else RANGE[k]
			cue.emit("ice" if k == ICE else ("clap" if k == CLAP else "fan"),center,f.id,"")
			for b in units:
				if enemy(f,b.id) and center.distance_to(b.pos) <= radius:
					strike(f,b,k,16 if k == ICE else (10 if k == CLAP else 13))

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
				if f.cd[0] <= 0 and d <= 600: cast(f,HAMMER,t,p)
				elif f.cd[1] <= 0 and d <= 300: cast(f,CLAP,t,f.pos)
			MAGE:
				if f.cd[1] <= 0: cast(f,SUMMON,t,f.pos)
				elif f.cd[0] <= 0 and d <= 800: cast(f,ICE,t,p)
			ROGUE:
				if f.cd[0] <= 0 and d <= 350: cast(f,FAN,t,f.pos)
				elif f.cd[1] <= 0 and d > 350 and d <= 600: cast(f,BLINK,t,p)

# Open-ground steering. Walk around an intervening body; resolve overlap
# separately so an attack target can't be pushed away indefinitely.
func walk(f: Fighter, goal: Vector2, dt: float, ignore := NONE) -> void:
	var dir := f.pos.direction_to(goal)
	var reach := minf(195.0,f.pos.distance_to(goal))
	for b in units:
		if b == f or b.id == ignore or b.hp <= 0: continue
		var off := b.pos-f.pos
		var along := dir.dot(off)
		var across := dir.cross(off)
		if along <= 0 or along >= reach or absf(across) > 103: continue
		var turn := -1.0 if across > 0 else 1.0
		dir = dir.rotated(turn*clampf((104-absf(across))/maxf(along,45.0),0,1.15))
	if not f.turn_toward(dir,dt,MOVE_HALF_ANGLE): return
	f.velocity = f.facing*minf(SPEED[f.role]*(0.5 if f.slow > 0 else 1.0),f.pos.distance_to(goal)/dt)
	f.pos = (f.pos+dt*f.velocity).limit_length(RADIUS)

func separate() -> void:
	for a in units:
		if a.hp <= 0: continue
		for j in range(a.id+1,units.size()):
			var b := units[j]
			if b.hp <= 0: continue
			var diff := b.pos-a.pos
			var d := diff.length()
			if d >= 103: continue
			var push := (diff/d if d > 0.001 else Vector2.UP)*(103-d)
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
		if not enemy(f,b.id) or b.generation != f.victim_generation or f.pos.distance_to(b.pos) > REACH[f.role]+MOTION_BUFFER:
			f.cancel_attack()
			return
		var ready := f.turn_toward(b.pos-f.pos,dt,ATTACK_HALF_ANGLE)
		f.wind = maxf(0.0,f.wind-dt)
		f.pose = f.wind + BACKSWING
		if f.wind > 0.0 or not ready: return
		f.victim = NONE
		f.victim_generation = NONE
		f.recovery = BACKSWING
		if f.role == MAGE or f.role == WATER:
			launch(f,b.id,NONE)
		else:
			strike(f,b,NONE,DAMAGE[f.role])
		return
	if f.recovery > 0.0:
		f.recovery = maxf(0.0,f.recovery-dt)
		if f.recovery > 0.0: return
	if f.order == "attack" and not enemy(f,f.target): f.reset_action()
	var target := f.target if f.order == "attack" else nearest(f)
	if target < 0: return
	var p := units[target].pos
	var dist := f.pos.distance_to(p)
	if dist > REACH[f.role]:
		if f.order == "advance" and dist > 430 and f.pos.distance_to(f.dest) > 28:
			walk(f,f.dest,dt)
		elif f.order != "hold":
			walk(f,p,dt,target)
		return
	if not f.turn_toward(p-f.pos,dt,ATTACK_HALF_ANGLE) or f.swing > 0.0: return
	f.swing = PERIOD[f.role]
	f.victim = target
	f.victim_generation = units[target].generation
	f.wind = DAMAGE_POINT
	f.pose = ATTACK_DURATION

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
	for j in 2:
		f.cd[j] = maxf(0,f.cd[j]-dt)
		if f.cd[j] < 0.00001: f.cd[j] = 0.0
	f.pose = maxf(0,f.pose-dt)
	f.flash = maxf(0,f.flash-dt)
	f.slow = maxf(0,f.slow-dt)
	f.swing = maxf(0,f.swing-dt)
	if f.swing < 0.00001: f.swing = 0.0
	if f.stun > 0:
		f.stun = maxf(0,f.stun-dt)
		return
	if f.queued: f.apply_order()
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
	projectiles(dt)
	for f in units: step_fighter(f,dt)
	separate()
	if elapsed+0.00001 >= next_ai:
		next_ai += 1.0
		red_turn()
	for team in 2:
		var j := team*3
		if units[j].hp + units[j+1].hp + units[j+2].hp == 0:
			winner = 1-team
			scores[winner] += 1
			restart = 8.0
			return
