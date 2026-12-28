extends "ability_rules.gd"
const DamageRules=preload("damage.gd")
enum { HEAVY, MUTANT, LIGHT, SLAYER, SPY, MASTER, SHADOW }
enum { IMPROVED, TOUGH, MOBILE, FORTITUDE, EVASION, RESOLVE, FIRE_WARD, COLD_WARD }
const CAREERS:=[WARRIOR,MAGE,RANGER,PALADIN]
const PATHS:={WARRIOR:[HEAVY,MUTANT],PALADIN:[LIGHT],RANGER:[SLAYER,SPY],MAGE:[MASTER,SHADOW]}
const BRANCHES:=["双手战士","突变战士","圣光斗士","屠魔游侠","谍报专家","法术大师","暗影秘使"]
const TRAITS:=[
	"双手武器重击范围扩大 1，与精通重击相叠加。",
	"青草试炼 · 毒素抗性 50%，包括毒镖和持续毒伤。",
	"惩恶 · 命中后 2 秒内朝该敌人移动加速 15%。",
	"宿敌 · 对指定种族的武器攻击命中和伤害 +2。",
	"察言 · 对敌方法术的豁免额外加感知调整值。",
	"甄选超魔 · 己方法术的负面范围效果豁免所有友军。",
	"幻术专精 · 敌人对你的幻术豁免掷两次取低。"]
const FEATS:=["精通重击","健壮","机动","强韧专精","反射专精","意志专精","火焰防护","寒冷防护"]
const FEAT_HINTS:=["当前武器重击范围扩大 1。","最大生命 +2 × 等级。","移速提高 8%。","强韧 +2。","反射 +2。","意志 +2。","火焰抗性 25%。","寒冷抗性 25%。"]
const RACES:=["人类","精灵","矮人","半身人"]
const PATH_SKILLS:=[
	[WIND,POWER_HIT,CLEAVE,HASTE],[WIND,MUTAGEN,CLEAVE,OVERLOAD],
	[LAY_HANDS,CHARGE,DIVINE_SMITE,SMITE_EVIL],
	[DANCE,NET,HOOK,VEIL],[DANCE,DART,HOOK,MINE],
	[FROST,MAGIC,WEB,SLEET],[FROST,MAGIC,INVIS,PHANTASM]]
const BOOK:=[[SHIELD,GREASE,SLEEP,FALSE_LIFE],[ARMOR,BURN,THUNDER,DECOY],[MIST,MIRROR,ENLARGE,DARK],[COUNTER,FIREBALL,QUICKEN,DISPEL]]
const BOOK_LEVEL:=[1,3,3,5]
const LIMITS:={WIND:1,MUTAGEN:2,OVERLOAD:1,HASTE:2,LAY_HANDS:2,DIVINE_SMITE:2,
	MAGIC:2,WEB:2,SLEET:1,INVIS:2,PHANTASM:1,SHIELD:2,SLEEP:2,FALSE_LIFE:2,ARMOR:1,
	MIST:2,MIRROR:2,ENLARGE:2,DARK:2,COUNTER:1,FIREBALL:1,QUICKEN:1,DISPEL:2}
const CONCENTRATION:=[WEB,SLEET,INVIS,DECOY,ENLARGE,DARK,QUICKEN]
const MOVEMENT:=[DANCE,MIST,BLINK,CHARGE,HOOK]
const AREAS:=[GREASE,WEB,SLEET,DARK,MINE]
const WEAPON_TYPE:=[DamageRules.SLASH,DamageRules.BLUNT,DamageRules.PIERCE,DamageRules.BLUNT,DamageRules.SLASH,DamageRules.PIERCE]
const WEAPON_ATTACK:=[NONE,CLEAVE,DIVINE_SMITE,HOOK]
const TIMED:={SHIELD:2.0,ARMOR:8.0,INVIS:5.0,VEIL:4.0,MIRROR:6.0,QUICKEN:4.0,CHARGE:4.0}
const AREA_TIME:={WEB:4.0,SLEET:5.0,DARK:4.0,MINE:20.0,GREASE:5.0}

static func new_build(c:Dictionary) -> void:
	var role:int=CAREERS[c.face/4]
	c.branch=PATHS[role][0]
	c.feats=[IMPROVED,TOUGH,MOBILE]
	c.race=0
	c.prey=0
	c.agent=STR
	c.book=[1,2,0,1]
	c.scores=PRESETS[role].duplicate()
	c.skills=PATH_SKILLS[c.branch].duplicate()

static func legal_build(c:Dictionary,role:int) -> bool:
	if not c.get("branch") is int or c.branch not in PATHS[role]: return false
	if c.skills!=PATH_SKILLS[c.branch]: return false
	if not c.get("feats") is Array or c.feats.size()!=3: return false
	for feat in c.feats:
		if not feat is int or feat<0 or feat>=FEATS.size() or c.feats.count(feat)>1: return false
	if not c.get("book") is Array or c.book.size()!=4: return false
	for col in c.book:
		if not col is int or col<0 or col>=4: return false
	for key in ["race","prey"]:
		if not c.get(key) is int or c[key]<0 or c[key]>=RACES.size(): return false
	return c.get("agent") is int and c.agent in [STR,DEX,CON]

static func direct_count(role:int,level:int) -> int:
	if role==MAGE: return 2+int(level>=3)+int(level>=5)
	return 2*int(level>=3)+2*int(level>=5)

static func describe_skill(k:int,level:int,main_mod:int) -> String:
	var uses:="每战 %d 次"%LIMITS[k] if k in LIMITS else "不限次"
	return skill_hint(k,level,main_mod)+"  ·  "+uses+("  ◆专注" if k in CONCENTRATION else "")
