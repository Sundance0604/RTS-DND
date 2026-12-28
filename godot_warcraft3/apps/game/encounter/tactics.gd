extends RefCounted
## One request per instance. Selectors and SQL are evaluated on submission.
## No combat state changes until all stages have been checked for every actor.
const B = preload("battle.gd")
const Query = preload("UnitQuery.cs")
const ROLES := {"warrior":0,"战士":0,"mage":1,"法师":1,"rogue":2,"盗贼":2,"ranger":B.RANGER,"游侠":B.RANGER,"paladin":B.PALADIN,"圣武士":B.PALADIN}
const SPELLS := {"cleave":B.CLEAVE,"power":B.POWER_HIT,"wind":B.WIND,"haste":B.HASTE,
	"bless":B.BLESS,"grease":B.GREASE,"magic":B.MAGIC,"ice":B.ICE,"enlarge":B.ENLARGE,
	"hold":B.HOLD,"heal":B.HEAL,"fan":B.FAN,"blink":B.BLINK,"net":B.NET,"dart":B.DART,
	"lay":B.LAY_HANDS,"divine":B.DIVINE_SMITE,"smite":B.SMITE_EVIL}
const ACTIONS := ["move","attack","cast","stop","hold","follow","queue","clear"]
var game:B
var selected:Array
var cursor:Vector2
var issue := ""
var queries := {}

func fail(reason:String) -> Dictionary:
	return {"ok":false,"lines":[reason],"ids":[]}

func success(lines:Array,ids:=[]) -> Dictionary:
	return {"ok":true,"lines":lines,"ids":ids}

func tag(id:int) -> String:
	return ("蓝" if game.units[id].side==0 else "红")+str(id%game.team_size+1)

func describe(ids:Array) -> String:
	var names:=PackedStringArray()
	for id in ids:
		var f=game.units[id]
		names.append("%s%s %d/%d"%[tag(id),B.ROLES[f.role],f.hp,f.max_hp])
	return "  ".join(names)

func sql(statement:String) -> Array:
	if queries.has(statement): return queries[statement]
	var rows:=PackedInt32Array()
	for f in game.units:
		if f.hp<=0 or (f.side==1 and f.hidden()): continue
		rows.append_array(PackedInt32Array([f.id+1, f.id%game.team_size+1, f.side, f.role, f.hp,
			f.max_hp, f.ac(), roundi(f.pos.x), roundi(f.pos.y), int(f.preparing!=B.NONE),
			int(f.id in selected), int(f.has(B.NET) or f.has(B.HOLD))]))
	var result:Dictionary=Query.new().Run(statement,rows)
	if result.has("error"):
		issue="SQL  "+str(result.error)
		return []
	var ids:=Array(result.ids)
	for id in ids:
		if id<0 or id>=game.units.size() or game.units[id].hp<=0:
			issue="SQL 返回了无效编号"
			return []
	queries[statement]=ids
	return ids

func best(ids:Array,metric:String,actor:int) -> Array:
	if ids.is_empty(): return []
	if metric=="nearest" and actor<0:
		issue="nearest 用于指令目标，例如 attack enemy.nearest"
		return []
	var chosen: int=ids[0]
	var score:=INF
	for id in ids:
		var f=game.units[id]
		var value:=float(f.hp)
		match metric:
			"lowest_pct": value/=f.max_hp
			"highest_hp": value=-value
			"nearest": value=game.units[actor].pos.distance_squared_to(f.pos)
		if value<score:
			score=value
			chosen=id
	return [chosen]

func resolve(raw:String,default_side:=0,actor:=-1) -> Array:
	var s:=raw.strip_edges().to_lower()
	if s.begins_with("(") and s.ends_with(")"): s=s.substr(1,s.length()-2).strip_edges()
	if s.begins_with("select "): return sql(s)
	if s=="self" and actor>=0: return [actor]
	var parts:=s.split(".")
	var side:=default_side
	if parts[0] in ["ally","allies","enemy","enemies"]:
		side=int(parts[0] in ["enemy","enemies"])
		parts.remove_at(0)
	var ids:=[]
	for f in game.units:
		if f.hp>0 and f.side==side: ids.append(f.id)
	for key in parts:
		if key=="all": continue
		if key=="selected":
			ids=selected.filter(func(id): return id in ids)
		elif ROLES.has(key):
			ids=ids.filter(func(id): return game.units[id].role==ROLES[key])
		elif key in ["lowest_hp","lowest_pct","highest_hp","nearest"]:
			ids=best(ids,key,actor)
		elif key=="casting":
			ids=ids.filter(func(id): return game.units[id].preparing!=B.NONE)
		elif key.trim_prefix("#").is_valid_int() or key.contains(","):
			var group:=[]
			for raw_slot in key.split(","):
				var n:=raw_slot.trim_prefix("#")
				if not n.is_valid_int() or int(n)<1 or int(n)>game.team_size:
					issue="请使用队伍内编号 1 到 %d"%game.team_size
					return []
				var id:=side*game.team_size+int(n)-1
				if id in ids and id not in group: group.append(id)
			ids=group
		else:
			issue="不认识选择器「%s」，输入 help 查看示例"%key
			return []
	return ids

func filtered(ids:Array,s:String) -> Array:
	if ids.is_empty(): return []
	if s in ["lowest_hp","highest_hp","lowest_pct"]: return best(ids,s,-1)
	if s.begins_with("where ") or s.begins_with("order by ") or s.begins_with("limit "):
		var keys:=PackedStringArray()
		for id in ids: keys.append(str(id+1))
		return sql("select id from (select * from units where id in ("+",".join(keys)+")) "+s)
	var subset:=resolve(s)
	return ids.filter(func(id):return id in subset)

func ability(f:B.Fighter,key:String) -> int:
	var slot:=f.keys().find(key.to_upper())
	if slot>=0: return f.skills[slot] if slot<f.direct_size() else B.NONE
	var code:=key.to_upper()
	if f.tree and f.role==B.MAGE and code.length()==3 and code[0]=="F":
		var row:=B.HOTKEYS.find(code[1])
		var col:=B.HOTKEYS.find(code[2])
		if row>=0 and col>=0 and B.BOOK[row][col] in f.skills: return B.BOOK[row][col]
	return SPELLS.get(key,B.SKILLS.find(key))

func location(s:String,actor:int) -> Vector2:
	if s=="here": return cursor.limit_length(B.RADIUS)
	if s.is_empty() or s.is_valid_float():
		issue="请填写两个坐标，如 -200 80，或用 here / enemy.2"
		return Vector2.ZERO
	var coords:=s.replace(","," ").split(" ",false)
	if coords.size()==2 and coords[0].is_valid_float() and coords[1].is_valid_float():
		var p:=Vector2(float(coords[0]),float(coords[1]))
		if not p.is_finite() or p.length()>B.RADIUS:
			issue="坐标超出战场，距中心最多 %d"%B.RADIUS
		return p
	var targets:=resolve(s,1,actor)
	if not targets.is_empty(): return game.units[targets[0]].pos
	if issue=="": issue="请指定坐标、here 或一个存活目标"
	return Vector2.ZERO

func step_for(f:B.Fighter,stage:String,index:int,count:int) -> Dictionary:
	var op:=stage.get_slice(" ",0)
	var arg:=stage.substr(op.length()).strip_edges()
	var step:={"action":op,"pos":Vector2.ZERO,"target":B.NONE,"skill":B.NONE}
	var side:=-1
	match op:
		"move":
			step.pos=location(arg,f.id)
			if count>1:
				var spacing:=maxf(82.0,56.0/sin(PI/count))
				step.pos=(step.pos+Vector2.from_angle(TAU*index/count)*spacing).limit_length(B.RADIUS)
		"attack","follow": side=int(op=="attack")
		"cast":
			var key:=arg.get_slice(" ",0)
			var k:=ability(f,key)
			if k==B.NONE or k not in f.skills:
				issue=tag(f.id)+" 未装备该技能，请核对技能名或 QWER"
				return {}
			step.skill=k
			arg=arg.substr(key.length()).strip_edges()
			if k in B.GROUND: step.pos=location(arg,f.id)
			elif k in B.ENEMY or k in B.FRIEND: side=int(k in B.ENEMY)
			elif arg!="" and arg!="self": issue=B.SKILLS[k]+" 只作用于自身"
			else: step.pos=f.pos
		"stop","hold":
			if arg!="": issue=op+" 不需要参数"
		_: issue="未知动作，请使用 move、attack、cast、follow、stop 或 hold"
	if side>=0:
		if arg=="":
			issue=op+" 缺少目标"
			return {}
		var targets:=resolve(arg,side,f.id)
		if issue!="": return {}
		if targets.is_empty() or game.units[targets[0]].side!=side:
			issue="未找到存活的"+("敌方" if side==1 else "友方")+"目标"
			return {}
		step.target=targets[0]
		step.pos=game.units[step.target].pos
		if op=="follow" and step.target==f.id: issue="不能跟随自己"
	return step

func label(step:Dictionary) -> String:
	var name:String=step.action
	if name=="cast": name=B.SKILLS[step.skill]
	if step.target>=0: name+=" "+tag(step.target)
	elif step.action=="move" or step.skill in B.GROUND: name+=" (%d,%d)"%[step.pos.x,step.pos.y]
	return name

func queue_text(f:B.Fighter) -> String:
	var entries:=PackedStringArray()
	if f.preparing!=B.NONE and not f.queued: entries.append(B.SKILLS[f.preparing])
	if f.order!="": entries.append(label({"action":f.order,"pos":f.dest,"skill":f.skill,"target":f.target}))
	for step in f.pending: entries.append(label(step))
	return tag(f.id)+"  "+(" → ".join(entries) if entries.size() else "无指定命令")

func run(sim:B,current:Array,text:String,point:=Vector2.ZERO) -> Dictionary:
	game=sim
	selected=current.duplicate()
	cursor=point
	issue=""
	queries.clear()
	var line:=text.strip_edges().to_lower().replace("｜","|").replace("，",",").replace("\t"," ")
	if line in ["help","?","帮助"]:
		return success(["单位   all / 1,3 / warrior / mage / rogue / paladin / selected    目标   enemy.2 / ally.lowest_hp",
			"指令   mage | cast q enemy.mage | cast e enemy.lowest_hp     或    move -200 80",
			"队列   + attack enemy.nearest    queue 查看    clear 清后续    stop 停止    help sql 查看查询"])
	if line=="help sql":
		return success(["SELECT id FROM allies WHERE role='warrior' ORDER BY hp LIMIT 1",
			"all | attack (SELECT id FROM enemies WHERE ac < 16 ORDER BY hp LIMIT 1)",
			"表   allies / enemies / units    字段   slot role hp max_hp hp_pct ac x y casting selected controlled"])
	if not game.custom: return fail("战术指令用于 NvN 模式，按 B 重新配队")
	if line.length()>768: return fail("命令过长")
	var append:=line.begins_with("+")
	if append: line=line.substr(1).strip_edges()
	var stages:=[]
	for piece in line.split("|"):
		var s:=piece.strip_edges()
		if s.is_empty(): return fail("指令段不能为空，输入 help 查看示例")
		stages.append(s)
	var head:String=stages[0]
	var ids:Array
	if head.get_slice(" ",0) in ACTIONS:
		ids=resolve("selected")
	else:
		ids=resolve(stages.pop_front())
		while issue=="" and not stages.is_empty() and stages[0].get_slice(" ",0) not in ACTIONS:
			ids=filtered(ids,stages.pop_front())
	if issue!="": return fail(issue)
	if ids.is_empty(): return fail("没有匹配的存活单位，原指令保留")
	var own:=ids.all(func(id): return game.units[id].side==0)
	if stages.is_empty():
		var lines:=[]
		for i in range(0,ids.size(),5):
			lines.append(("已选  " if own else "查询  ")+describe(ids.slice(i,i+5)))
		return success(lines,ids if own else [])
	if not own: return fail("只能向蓝队下达指令")
	if stages==["queue"]:
		var lines:=[]
		for id in ids: lines.append(queue_text(game.units[id]))
		return success(lines,ids)
	if stages==["clear"]:
		for id in ids: game.units[id].pending.clear()
		return success(["已清除后续指令，保留当前动作"],ids)
	if game.winner!=B.NONE: return fail("本局已结束，输入 -r 重开")
	var plans:=[]
	for i in ids.size():
		var f:B.Fighter=game.units[ids[i]]
		var later:=append and game.in_progress(f)
		if later and not f.pending.is_empty() and f.pending.back().action in ["stop","hold","follow"]:
			return fail(tag(f.id)+" 的队尾是持续指令，请先用 clear 清除后续指令")
		if stages.size()+(f.pending.size()+1 if later else 0)>B.MAX_PLAN:
			return fail("每人最多安排 %d 步"%B.MAX_PLAN)
		var plan:=[]
		for j in stages.size():
			var step:=step_for(f,stages[j],i,ids.size())
			if issue!="": return fail(issue)
			if j<stages.size()-1 and step.action in ["stop","hold","follow"]:
				return fail("停止、坚守、跟随只能放在队尾")
			if j==0 and not later:
				issue=game.order_error(f,step.action,step.target,step.skill)
				if issue!="": return fail(tag(f.id)+"  "+issue)
			plan.append(step)
		plans.append(plan)
	var names:=PackedStringArray()
	var summary:=PackedStringArray()
	for step in plans[0]: summary.append(label(step))
	for i in ids.size():
		var f:B.Fighter=game.units[ids[i]]
		names.append(tag(f.id))
		var plan:Array=plans[i]
		if not append or not game.in_progress(f):
			game.dispatch(f,plan.pop_front(),false)
		f.pending.append_array(plan)
	var state:="已追加" if append else ("待执行" if game.paused else "执行中")
	var info:=" → ".join(summary) if ids.size()==1 else " → ".join(stages)
	return success([state+"  "+" ".join(names)+"   "+info],ids)
