extends RefCounted
## Balance preset. Role and skill columns follow the enums below.
enum { WARRIOR, MAGE, ROGUE, WATER, PALADIN, RANGER }
enum { HAMMER, CLAP, ICE, SUMMON, FAN, BLINK, CLEAVE, POWER_HIT, WIND, HASTE, BLESS, GREASE, MAGIC, ENLARGE, HOLD, NET, DART, HEAL, LAY_HANDS, DIVINE_SMITE, SMITE_EVIL,
	CHARGE, MUTAGEN, OVERLOAD, DANCE, HOOK, VEIL, MINE, FROST, WEB, INVIS, SLEET, PHANTASM, SHIELD, SLEEP, FALSE_LIFE, ARMOR, BURN, THUNDER, DECOY, MIST, MIRROR, DARK, COUNTER, FIREBALL, QUICKEN, DISPEL }
const ROLES = ["战士", "法师", "盗贼", "水元素", "圣武士","游侠"]
const SKILLS = ["风暴之锤", "雷霆一击", "冰风暴", "召唤水元素", "刀扇", "闪烁",
	"顺势斩","强力斩","回气","疾风斩","祝福术","油腻术","魔法飞弹","变巨术","人类定身术","捕获网","毒镖","治疗术","圣疗","至圣斩","辟邪斩",
	"炽锋突进","突变剂","过载","利刃之舞","追影刃","疾风步","地雷","冷冻射线","蛛网术","隐形术","雪雨暴","魅影杀手","护盾术","睡眠术","虚假生命","法师护甲","燃烧之手","雷鸣波","无声幻影","迷踪步","镜影术","黑暗术","法术反制","火球术","加速术","解除魔法"]
const HP = [96, 54, 68, 35, 88,68]
const AC = [16, 12, 14, 12, 19,14]
const BONUS = [6, 5, 7, 5, 6,7]
const DAMAGE = [8, 5, 7, 5, 8,7]
# Level 1, no bonuses: Darius, Soraka, Akali, water summon, Leona.
# One point of movement speed is one simulation unit per second.
const HERO_PERIOD := 1.0 / 0.625
const PERIOD = [HERO_PERIOD, HERO_PERIOD, HERO_PERIOD, 1.8, HERO_PERIOD,HERO_PERIOD]
const SPEED = [340.0, 325.0, 345.0, 230.0, 335.0,345.0]
const REACH = [131.0, 600.0, 125.0, 450.0, 135.0,125.0]
# Warsmash behavior model (see README). These are local tuning values.
const TURN_SPEED := 10.0 # radians/second, independent of simulation tick rate
const MOVE_HALF_ANGLE := PI / 4.0
const ATTACK_HALF_ANGLE := PI / 8.0
const MOTION_BUFFER := 50.0
# Weapon contact / projectile release in the retargeted clips, seconds at 1x.
# Stable order for both rigs. PERIOD gates the next attack, not the animation speed.
const ATTACK_MARKERS = [
	[["Attack1",20.0/60],["Attack2",24.0/60]],
	[["Attack1",18.0/60],["Attack2",18.0/60]],
	[["Attack1",21.0/60],["Attack2",20.0/60]],
	[["Attack",0.27]],
	[["Attack1",24.0/60],["Attack2",24.0/60],["Attack3",30.0/60]],
	[["Attack1",21.0/60],["Attack2",20.0/60]]
]
# Legacy procedural motion preview and fallback models only.
const DAMAGE_POINT := 0.27
const BACKSWING := 0.19
const ATTACK_DURATION := DAMAGE_POINT + BACKSWING
const CD = [7.0, 8.0, 8.0, 18.0, 6.0, 5.0, 7,6,12,11,10,9,6,12,10,9,7,7,10,6,12,
	8,8,14,7,9,11,5,3,10,10,12,12,7,10,9,12,6,7,8,8,10,10,9,12,12,10]
const RANGE = [600.0, 300.0, 800.0, 0.0, 350.0, 600.0, 300,0,0,0,650,750,800,600,650,600,700,650,165,150,800,
	370,0,0,410,580,0,450,680,720,540,800,660,0,650,0,600,280,235,520,460,0,650,660,760,620,660]
const RADIUS = 878.0
const SPAWN = [Vector2(-235,0), Vector2(-470,165), Vector2(-320,-205)]
const NONE = -1

## Per-skill values, ordered HAMMER .. BLINK. Negative bonus uses the caster's.
const POWER = [12, 10, 16, 0, 13, 0]
const HIT_BONUS = [-1, -1, 7, -1, -1, -1]
const ON_MISS = [0.0, 0.0, 0.5, 0.0, 0.0, 0.0]
const ICE_RADIUS := 260.0
const STUN_TIME := 1.5
const SLOW_TIME := 2.0
const SLOW_FACTOR := 0.5
const WATER_LIFE := 15.0
const HAMMER_SPEED := 1280.0
const MISSILE_SPEED := 840.0
const SEPARATION := 103.0
const AI_START := 1.8
const AI_PERIOD := 1.0
const RESTART_TIME := 8.0

# Custom encounter rules. Legacy damage tables above remain available in classic mode.
const SMITE_DAMAGE := 4
const OATH = [LAY_HANDS,DIVINE_SMITE,SMITE_EVIL]
const POOLS = [[CLEAVE,POWER_HIT,WIND,HASTE],[BLESS,GREASE,MAGIC,ICE,ENLARGE,HOLD,HEAL],[FAN,BLINK,NET,DART],[],OATH]
const DEFAULTS = [[CLEAVE,POWER_HIT],[ICE,BLESS,MAGIC,HEAL],[NET,DART],[],OATH]
const MAIN_STAT = ["力量","智力","敏捷","","力量","敏捷"]
const WEAPON = [8,4,6,0,8,6]
const HOTKEYS = ["Q","W","E","R"]
const ENEMY = [HAMMER,HOLD,NET,DART,MAGIC,DIVINE_SMITE,SMITE_EVIL,CHARGE,HOOK,FROST,PHANTASM,COUNTER,DISPEL]
const FRIEND = [BLESS,ENLARGE,HEAL,LAY_HANDS,INVIS,ARMOR,QUICKEN]
const GROUND = [BLINK,GREASE,ICE,DANCE,MINE,WEB,SLEET,SLEEP,BURN,DECOY,MIST,DARK,FIREBALL]
const AREA = {BLESS:260,GREASE:240,ICE:ICE_RADIUS,CLEAVE:300,FAN:350,
	DANCE:240,WEB:180,SLEET:260,SLEEP:170,DARK:185,MINE:155,THUNDER:235,FIREBALL:220,DECOY:190}
const WINDUP = {CLEAVE:0.45,BLESS:0.25,GREASE:0.35,MAGIC:0.20,ICE:0.50,ENLARGE:0.30,HOLD:0.40,FAN:0.15,NET:0.20,DART:0.15,HEAL:0.30,LAY_HANDS:0.30,DIVINE_SMITE:0.32,SMITE_EVIL:0.55,
	CHARGE:0.15,DANCE:0.15,HOOK:0.12,MINE:0.16,FROST:0.18,WEB:0.3,INVIS:0.25,SLEET:0.45,PHANTASM:0.5,
	SLEEP:0.3,ARMOR:0.2,BURN:0.2,THUNDER:0.15,DECOY:0.25,DARK:0.3,FIREBALL:0.55,QUICKEN:0.3,DISPEL:0.15}
const DURATION = {BLESS:6.0,GREASE:5.0,ENLARGE:7.0,HOLD:2.0,NET:2.5,HASTE:5.0,POWER_HIT:6.0}
const SHORT = {
	CHARGE:"突向近敌，4 秒内下一次近战命中追加 1d6 火焰",
	MUTAGEN:"战前选定属性 +3，持续 4 秒",
	OVERLOAD:"激活中的突变剂提升至 +6，剩余时间每秒损失 3 生命",
	DANCE:"跃至落点，周围 240 触发刀扇",
	HOOK:"投刃后撤，命中后 3 秒内再次对目标施放可追击",
	VEIL:"隐形 4 秒，移速 +30%，出手后显形",
	MINE:"隐形布雷，感知调整值决定上限，至少一枚",
	FROST:"远程检定，寒冷 1d6，5 级 2d6，减速 2 秒",
	WEB:"蛛网持续 4 秒，入网豁免失败则束缚，火焰可烧毁",
	INVIS:"单体隐身 5 秒，攻击或施法后显形",
	SLEET:"雪区持续 5 秒，减速并干扰远程瞄准",
	PHANTASM:"幻术，意志成功免疫，失败受 4d8 心灵伤害",
	SHIELD:"2 秒内 AC +5 并抵挡魔法飞弹",
	SLEEP:"按生命升序分配 5d8 睡眠额度，2 秒，受伤苏醒",
	FALSE_LIFE:"获得 1d4+6 临时生命，不叠加",
	ARMOR:"目标 AC +3，持续 8 秒",
	BURN:"锥形 3d6 火焰，豁免半伤，烧毁蛛网",
	THUNDER:"近身 2d8 雷鸣，豁免半伤，失败被推开",
	DECOY:"幻影诱使附近未通过意志豁免的敌人向落点移动",
	MIST:"瞬移至空地",
	MIRROR:"3 个镜影分担攻击，最多持续 6 秒",
	DARK:"领域持续 4 秒，阻隔跨边界的远程锁定",
	COUNTER:"打断目标正在读条的法术",
	FIREBALL:"半径 220，5d6 火焰，豁免半伤，烧毁蛛网",
	QUICKEN:"4 秒内移动与攻速 +30%，结束后减速 1 秒",
	DISPEL:"驱散目标的法术增益、隐形和专注",
	LAY_HANDS:"接触自身或友军，恢复 2d8 + 力量调整值 + 4 生命",
	DIVINE_SMITE:"近战命中造成武器伤害，额外造成 2d8 神圣伤害",
	SMITE_EVIL:"标记单个敌人至倒下或换标，本人对其命中加力量调整值，伤害 +4",
	CLEAVE:"周围 300 横扫，外圈 +1d6，失手半伤",
	POWER_HIT:"下次普攻命中 +3，伤害 +1d8，持续 6 秒",
	WIND:"自身恢复 2d8 + 体质调整值 + 4 生命",
	HASTE:"5 秒内普攻速度提高 50%",
	BLESS:"目标周围 260 友军命中和豁免 +1d4，持续 6 秒",
	GREASE:"半径 240，入区豁免失败则移速减半，持续 5 秒",
	MAGIC:"追踪飞弹，每枚必中，伤害 1d4 + 1",
	ICE:"半径 260，3d8 + 智力调整值，豁免成功半伤",
	ENLARGE:"友方武器 +1d4，近战距离 +35，持续 7 秒",
	HOLD:"豁免失败则禁止移动、攻击、施法 2 秒",
	HEAL:"为友方恢复 2d8 + 智力调整值生命",
	FAN:"周围 350，3d6 + 敏捷调整值，豁免成功半伤",
	BLINK:"闪至 600 内的空地，超距自动截短",
	NET:"禁移动和普攻，AC −2，持续 2.5 秒",
	DART:"命中 1d4 + 敏捷调整值，豁免失败另受 4 跳 1d4 毒伤"
}
static func keys(role:int) -> Array:
	return ["Q","W","R"] if role==PALADIN else HOTKEYS

static func targeting(k:int) -> String:
	if k in FRIEND: return "友方"
	if k in ENEMY: return "敌方"
	if k in GROUND: return "地点"
	return "自身"

static func hint(k:int) -> String:
	var distance := " %d"%RANGE[k] if k in FRIEND or k in ENEMY or k in GROUND else ""
	return targeting(k)+distance+"  ·  "+str(SHORT.get(k,""))+"  ·  冷却 %s 秒"%CD[k]
