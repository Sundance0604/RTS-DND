extends "balance.gd"

const MAX_N := 8
const SAVE := "user://encounter_teams_v1.cfg"
# Internal character key, portrait, display name, role, scale.
const CHARACTERS = [
	["king","heromountainking","山丘之王",WARRIOR,1.32],
	["unit_heropaladin","heropaladin","圣骑士",WARRIOR,1.05],
	["unit_footman","footman","步兵",WARRIOR,1.25],
	["unit_grunt","grunt","兽人步兵",WARRIOR,1.15],
	["mage","heroarchmage","大法师",MAGE,1.0],
	["unit_sorceress","sorceress","女巫",MAGE,1.12],
	["unit_priest","priest","牧师",MAGE,1.15],
	["unit_herolich","herolich","巫妖",MAGE,1.0],
	["rogue","herowarden","守望者",ROGUE,1.0],
	["unit_herodemonhunter","herodemonhunter","恶魔猎手",ROGUE,1.0],
	["unit_heroblademaster","heroblademaster","剑圣",ROGUE,1.0],
	["unit_bandit","bandit","强盗",ROGUE,1.2]
]
static func member(face:int) -> Dictionary:
	var role:int = CHARACTERS[face][3]
	return {"face":face,"points":[1,1,1],"skills":DEFAULTS[role].duplicate()}

static func defaults(n:=3) -> Array:
	var teams := [[],[]]
	for side in 2:
		for i in n:
			teams[side].append(member((i%3)*4+((i/3+side)%4)))
	return teams

static func stats(card:Dictionary) -> Dictionary:
	var role:int = CHARACTERS[card.face][3]
	var p:Array = card.points
	var main:int = 14+2*p[0]
	var con:int = 12+2*p[1]
	var mod_main := floori((main-10)/2.0)
	var mod_con := floori((con-10)/2.0)
	return {"role":role,"main":main,"con":con,"mod_main":mod_main,"mod_con":mod_con,
		"hp":HP[role]+8*(mod_con-2),"ac":AC[role]+p[2]-1,"bonus":mod_main+TRAINING+ACCURACY[role]}

static func valid(teams:Variant) -> bool:
	if not teams is Array or teams.size()!=2: return false
	for team in teams:
		if not team is Array or team.is_empty() or team.size()>MAX_N: return false
		for c in team:
			if not c is Dictionary or not c.get("face") is int or c.face<0 or c.face>=CHARACTERS.size(): return false
			if not c.get("points") is Array or c.points.size()!=3 or not c.get("skills") is Array: return false
			var total := 0
			for x in c.points:
				if not x is int or x<0 or x>2: return false
				total += x
			var role:int = CHARACTERS[c.face][3]
			if total!=3 or c.skills.size()!=DEFAULTS[role].size(): return false
			for k in c.skills:
				if not k is int or k not in POOLS[role] or c.skills.count(k)!=1: return false
	return teams[0].size()==teams[1].size()

static func restore(file:=SAVE) -> Array:
	var cfg := ConfigFile.new()
	if cfg.load(file)==OK:
		var data = cfg.get_value("draft","teams",[])
		if valid(data): return data
	return defaults()

static func save_teams(teams:Array,file:=SAVE) -> bool:
	if not valid(teams): return false
	var cfg := ConfigFile.new()
	cfg.set_value("draft","teams",teams)
	return cfg.save(file)==OK
