extends RefCounted
## Each hit has one or more typed components. Only weapon attack rolls can
## crit. Percentage resistance is evaluated per type, after critical/half.
enum { SLASH, PIERCE, BLUNT, FIRE, COLD, LIGHTNING, ACID, POISON, FORCE, THUNDER, MIND, HOLY }
const NAMES:=["挥砍","穿刺","钝击","火焰","寒冷","闪电","酸蚀","毒素","力场","雷鸣","心灵","神圣"]
const CRIT_MULTIPLIER:=2

static func interval(low:int) -> String:
	return "%d–20"%low if low<20 else "20"

static func summary(resists:Dictionary) -> String:
	var parts:=PackedStringArray()
	for kind in resists: parts.append("%s %d%%"%[NAMES[kind],resists[kind]])
	return "   ".join(parts) if parts.size() else "无"

static func threshold(two_handed:bool,improved:bool) -> int:
	return 20-int(two_handed)-int(improved)

static func critical(roll:int,hit:bool,minimum:int) -> bool:
	return hit and roll>=minimum and roll<=20

static func result(parts:Dictionary,resists:Dictionary,crit:=false,half:=false) -> Dictionary:
	var amount:=0
	var prevented:=0
	var labels:=PackedStringArray()
	for kind in parts:
		var raw:=maxi(0,int(parts[kind]))*(CRIT_MULTIPLIER if crit else 1)
		if half: raw=floori(raw*0.5)
		var rate:=0 if kind==HOLY else clampi(resists.get(kind,0),0,100)
		# Round the reduction down: 1 poison damage still deals 1 at 50%.
		var blocked:=floori(raw*rate/100.0)
		amount+=raw-blocked
		prevented+=blocked
		labels.append("%s%d%s"%[NAMES[kind],raw-blocked,"(抗%d%%)"%rate if rate>0 else ""])
	return {"amount":amount,"prevented":prevented,"crit":crit,"label":"+".join(labels)}
