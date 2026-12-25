extends RefCounted
## Balance preset. Role and skill columns follow the enums below.
enum { WARRIOR, MAGE, ROGUE, WATER }
enum { HAMMER, CLAP, ICE, SUMMON, FAN, BLINK, CLEAVE, POWER_HIT, WIND, HASTE, BLESS, GREASE, MAGIC, ENLARGE, HOLD, NET, DART, HEAL }
const ROLES = ["战士", "法师", "盗贼", "水元素"]
const SKILLS = ["风暴之锤", "雷霆一击", "冰风暴", "召唤水元素", "刀扇", "闪烁",
	"顺势斩","强力斩","回气","疾风斩","祝福术","油腻术","魔法飞弹","变巨术","人类定身术","捕获网","毒镖","治疗术"]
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
const CD = [7.0, 8.0, 8.0, 18.0, 6.0, 5.0, 7,6,12,11,10,9,6,12,10,9,7,7]
const RANGE = [600.0, 300.0, 800.0, 0.0, 350.0, 600.0, 300,0,0,0,650,750,800,600,650,600,700,650]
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
const POOLS = [[CLEAVE,POWER_HIT,WIND,HASTE],[BLESS,GREASE,MAGIC,ICE,ENLARGE,HOLD,HEAL],[FAN,BLINK,NET,DART]]
const DEFAULTS = [[CLEAVE,POWER_HIT],[ICE,BLESS,MAGIC,HEAL],[NET,DART]]
const MAIN_STAT = ["力量","智力","敏捷"]
const TRAINING := 2
const ACCURACY = [1,0,2]
const WEAPON = [8,4,6]
const HOTKEYS = ["Q","W","E","R"]
const ENEMY = [HAMMER,HOLD,NET,DART,MAGIC]
const FRIEND = [BLESS,ENLARGE,HEAL]
const GROUND = [BLINK,GREASE,ICE]
const AREA = {BLESS:260,GREASE:240,ICE:ICE_RADIUS,CLEAVE:300,FAN:350}
const WINDUP = {CLEAVE:0.45,BLESS:0.25,GREASE:0.35,MAGIC:0.20,ICE:0.50,ENLARGE:0.30,HOLD:0.40,FAN:0.15,NET:0.20,DART:0.15,HEAL:0.30}
const DURATION = {BLESS:6.0,GREASE:5.0,ENLARGE:7.0,HOLD:2.0,NET:2.5,HASTE:5.0,POWER_HIT:6.0}
const SHORT = {
	CLEAVE:"周围 300 横扫，外圈 +1d6，失手半伤",
	POWER_HIT:"下次普攻命中 +3，伤害 +1d8，持续 6 秒",
	WIND:"自身恢复 2d8 + 体质调整值 + 4 生命",
	HASTE:"5 秒内普攻速度提高 50%",
	BLESS:"目标周围 260 友军命中 +1d4，持续 6 秒",
	GREASE:"半径 240 的油区持续 5 秒，敌人移速减半",
	MAGIC:"追踪飞弹 ×3，每枚必中，伤害 1d4 + 1",
	ICE:"半径 260，3d8 + 智力调整值，失手半伤",
	ENLARGE:"友方武器 +1d4，近战距离 +35，持续 7 秒",
	HOLD:"命中后禁止移动、攻击、施法 2 秒",
	HEAL:"为友方恢复 2d8 + 智力调整值生命",
	FAN:"周围 350，3d6 + 敏捷调整值，失手无伤",
	BLINK:"闪至 600 内的空地，超距自动截短",
	NET:"禁移动和普攻，AC −2，持续 2.5 秒",
	DART:"命中 1d4 + 敏捷调整值，随后每秒 1d4，共 4 跳"
}
static func targeting(k:int) -> String:
	if k in FRIEND: return "友方"
	if k in ENEMY: return "敌方"
	if k in GROUND: return "地点"
	return "自身"

static func hint(k:int) -> String:
	var distance := " %d"%RANGE[k] if k in FRIEND or k in ENEMY or k in GROUND else ""
	return targeting(k)+distance+"  ·  "+str(SHORT.get(k,""))+"  ·  冷却 %s 秒"%CD[k]
