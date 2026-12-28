extends "balance.gd"
## Pathfinder 1e single-class progression. NvN only. The classic arena has
## its own fixed attack, AC and spell rules.
enum { STR, DEX, CON, INTEL, WIS, CHA }
enum { FORT, REFLEX, WILL }
const ABILITY_NAMES := ["力量","敏捷","体质","智力","感知","魅力"]
const SAVE_NAMES := ["强韧","反射","意志"]
const SAVE_ABILITIES := [CON,DEX,WIS]
const DEFAULT_LEVEL := 5
const SCORE_TOTAL := 74
const MIN_SCORE := 8
const MAX_SCORE := 18
const PRIMARY := [STR,INTEL,DEX,STR,STR,DEX]
const PRESETS := [
	[16,14,14,10,12,8], # warrior
	[8,14,14,16,12,10], # wizard
	[12,16,14,14,10,8], # rogue
	[],                 # legacy summon
	[16,12,14,8,10,14], # paladin
	[12,16,14,8,14,10] # ranger
]
# BAB numerator over 4, good saves. The rogue uses the core rogue table.
const PROGRESSION := {
	WARRIOR:[4,[FORT]], MAGE:[2,[WILL]],
	ROGUE:[3,[REFLEX]], PALADIN:[4,[FORT,WILL]], RANGER:[4,[FORT,REFLEX]]
}
const SAVE_SPELL_LEVEL := {GREASE:1,HOLD:3,ICE:4,WEB:2,SLEET:3,PHANTASM:3,THUNDER:1,FIREBALL:3,BURN:1,DECOY:1}
const SAVE_TYPE := {GREASE:REFLEX,HOLD:WILL,ICE:REFLEX,FAN:REFLEX,DART:FORT,DANCE:REFLEX,MINE:REFLEX,WEB:REFLEX,SLEET:REFLEX,
	PHANTASM:WILL,THUNDER:FORT,FIREBALL:REFLEX,BURN:REFLEX,DECOY:WILL}

static func modifier(score:int) -> int:
	return floori((score-10)/2.0)

static func bab_for(role:int,level:int) -> int:
	return floori(level*int(PROGRESSION[role][0])/4.0)

static func base_save(role:int,level:int,kind:int) -> int:
	return 2+floori(level/2.0) if kind in PROGRESSION[role][1] else floori(level/3.0)

static func save_dc(skill:int,level:int,casting_mod:int) -> int:
	# For martial abilities use half class level in place of spell level.
	return 10+int(SAVE_SPELL_LEVEL.get(skill,floori(level/2.0)))+casting_mod

static func succeeds(die:int,bonus:int,dc:int) -> bool:
	return die==20 or (die!=1 and die+bonus>=dc)

static func missile_count(level:int) -> int:
	return mini(5,1+floori((level-1)/2.0))

static func derived(role:int,level:int,scores:Array) -> Dictionary:
	var mods:=[]
	for score in scores: mods.append(modifier(score))
	var main:int=PRIMARY[role]
	var bab:=bab_for(role,level)
	var grace:int=maxi(0,mods[CHA]) if role==PALADIN else 0
	var saves:=[]
	for kind in SAVE_ABILITIES.size():
		saves.append(base_save(role,level,kind)+mods[SAVE_ABILITIES[kind]]+grace)
	# The prototype uses fixed starting armor. Normalize it to the default
	# agility for each template so the starting AC remains unchanged.
	var armor:int=AC[role]-modifier(PRESETS[role][DEX])
	var attack_stat:=DEX if role in [ROGUE,MAGE,RANGER] else STR
	return {"role":role,"level":level,"scores":scores.duplicate(),"mods":mods,
		"mod_main":mods[main],"mod_con":mods[CON],"saves":saves,"grace":grace,
		"hp":HP[role]+8*(mods[CON]-2),"ac":armor+mods[DEX],"bab":bab,
		"bonus":bab+mods[attack_stat],"attack_stat":attack_stat}

static func skill_hint(k:int,level:int,main_mod:int) -> String:
	var extra:=""
	if SAVE_TYPE.has(k):
		extra="  ·  %s DC %d"%[SAVE_NAMES[SAVE_TYPE[k]],save_dc(k,level,main_mod)]
	elif k==MAGIC:
		extra="  ·  %d 枚"%missile_count(level)
	return hint(k)+extra
