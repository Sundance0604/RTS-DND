extends "career_rules.gd"

const MAX_N := 8
const LEGACY_SAVE := "user://encounter_teams_v1.cfg"
const FREE_SAVE := "user://encounter_teams_v2.cfg"
const SAVE := "user://encounter_teams_v3.cfg"
# Legacy fallback, portrait fallback, call sign, role, local face.
const CHARACTERS = [
	["king","heromountainking","铁砧",WARRIOR,"Halfling1Masc"],
	["unit_heropaladin","heropaladin","霜刃",WARRIOR,"Dione"],
	["unit_footman","footman","铜岩",WARRIOR,"Halfling2Masc"],
	["unit_grunt","grunt","赤焰",WARRIOR,"Elfling2"],
	["mage","heroarchmage","星辉",MAGE,"Lyssa"],
	["unit_sorceress","sorceress","月纱",MAGE,"Elfling1"],
	["unit_priest","priest","流火",MAGE,"Halfling3Masc"],
	["unit_herolich","herolich","寒潮",MAGE,"Ligeia"],
	["rogue","herowarden","夜鸦",ROGUE,"Amunet"],
	["unit_herodemonhunter","herodemonhunter","雾影",ROGUE,"Elfling3"],
	["unit_heroblademaster","heroblademaster","猎隼",ROGUE,"Halfling2Masc"],
	["unit_bandit","bandit","银狐",ROGUE,"Elfling2Alt"],
	["unit_heropaladin","heropaladin","晨曦",PALADIN,"Dione"],
	["unit_heropaladin","heropaladin","誓盾",PALADIN,"Halfling3Masc"],
	["unit_heropaladin","heropaladin","曙光",PALADIN,"Lyssa"],
	["unit_heropaladin","heropaladin","岩卫",PALADIN,"Halfling1Masc"]
]
const PLAYABLE = [WARRIOR,MAGE,ROGUE,PALADIN]
const GEAR_SLOTS = ["armor","helmet","weapon","shield"]

static func member(face:int) -> Dictionary:
	var role:int = CHARACTERS[face][3]
	return {"face":face,"equipment":{},"scores":PRESETS[role].duplicate(),"level":DEFAULT_LEVEL,"skills":DEFAULTS[role].duplicate()}

static func career_member(face:int) -> Dictionary:
	var c:=member(face)
	new_build(c)
	return c

static func role_of(c:Dictionary) -> int:
	return CAREERS[c.face/4] if c.has("branch") else CHARACTERS[c.face][3]

static func defaults(n:=3,tree:=false) -> Array:
	var teams := [[],[]]
	for side in 2:
		for i in n:
			var face:=(i%3)*4+((i/3+side)%4)
			teams[side].append(career_member(face) if tree else member(face))
	return teams

static func stats(card:Dictionary) -> Dictionary:
	var role:=role_of(card)
	var st:=derived(role,card.level,card.scores)
	st.branch=card.branch if card.has("branch") and card.level>=2 else NONE
	st.feats=card.feats.slice(0,card.level/2) if card.has("branch") else []
	st.crit=DamageRules.threshold(st.branch==HEAVY,IMPROVED in st.feats)
	st.resists={}
	if st.branch==MUTANT: st.resists[DamageRules.POISON]=50
	if FIRE_WARD in st.feats: st.resists[DamageRules.FIRE]=25
	if COLD_WARD in st.feats: st.resists[DamageRules.COLD]=25
	for i in 3:
		if FORTITUDE+i in st.feats: st.saves[i]+=2
	if TOUGH in st.feats: st.hp+=2*card.level
	return st

static func active_skills(card:Dictionary) -> Array:
	var role:=role_of(card)
	if card.has("branch"):
		var result:Array=card.skills.slice(0,direct_count(role,card.level))
		if role==MAGE:
			for i in 4:
				if card.level>=BOOK_LEVEL[i]: result.append(BOOK[i][card.book[i]])
		return result
	if role!=MAGE and card.level<3: return []
	if role==PALADIN and card.level<5: return card.skills.slice(0,2)
	return card.skills.duplicate()

static func migrate(card:Dictionary) -> Dictionary:
	if not card.get("face") is int or card.face<0 or card.face>=CHARACTERS.size(): return {}
	var p=card.get("points")
	if not p is Array or p.size()!=3: return {}
	for x in p:
		if not x is int or x<0 or x>2: return {}
	if p[0]+p[1]+p[2]!=3: return {}
	var role:int=CHARACTERS[card.face][3]
	var scores:Array=PRESETS[role].duplicate()
	# Legacy rogue used dexterity as main. Convert its separate defense
	# investment into strength rather than overwriting the main attribute.
	for i in 3:
		var stat:int=[PRIMARY[role],CON,STR if role==ROGUE else DEX][i]
		scores[stat]+=2*(p[i]-1)
	var c:=card.duplicate(true)
	c.erase("points")
	c.scores=scores
	c.level=DEFAULT_LEVEL
	if not c.has("equipment"): c.equipment={}
	return c

static func valid(teams:Variant) -> bool:
	if not teams is Array or teams.size()!=2: return false
	for team in teams:
		if not team is Array or team.is_empty() or team.size()>MAX_N: return false
		for c in team:
			if not c is Dictionary or not c.get("face") is int or c.face<0 or c.face>=CHARACTERS.size(): return false
			if not c.get("scores") is Array or c.scores.size()!=6 or not c.get("skills") is Array: return false
			if not c.get("level") is int or c.level<1 or c.level>6: return false
			var gear = c.get("equipment",{})
			if not gear is Dictionary: return false
			for key in gear:
				if key not in GEAR_SLOTS or not gear[key] is String or gear[key].length()>180: return false
			var total := 0
			for x in c.scores:
				if not x is int or x<MIN_SCORE or x>MAX_SCORE: return false
				total += x
			var role:int = CHARACTERS[c.face][3]
			if total!=SCORE_TOTAL: return false
			if c.has("branch"):
				if not legal_build(c,role_of(c)): return false
				continue
			if c.skills.size()!=DEFAULTS[role].size(): return false
			for k in c.skills:
				if not k is int or k not in POOLS[role] or c.skills.count(k)!=1: return false
	return teams[0].size()==teams[1].size()

static func restore(file:=SAVE) -> Array:
	var cfg := ConfigFile.new()
	var source:=LEGACY_SAVE if file==FREE_SAVE and not FileAccess.file_exists(FREE_SAVE) else file
	if cfg.load(source)!=OK: return defaults(3,file==SAVE)
	var data = cfg.get_value("draft","teams",[])
	if not data is Array: return defaults()
	for team in data:
		if not team is Array: return defaults()
		for i in team.size():
			if not team[i] is Dictionary: return defaults()
			if team[i].has("points") and not team[i].has("scores"):
				team[i]=migrate(team[i])
			if not team[i].has("equipment"): team[i].equipment={}
	if valid(data): return data
	return defaults(3,file==SAVE)

static func save_teams(teams:Array,file:=SAVE) -> bool:
	if not valid(teams): return false
	var cfg := ConfigFile.new()
	cfg.set_value("draft","teams",teams)
	return cfg.save(file)==OK
