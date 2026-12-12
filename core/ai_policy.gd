class_name AiPolicy
extends RefCounted
# Policy is narrower than WorldCore.act(). Never expose the generic dispatcher to a model.
const NAMES = ["faction.relation","faction.declare_war","faction.make_peace","faction.ally","faction.break_alliance","faction.tribute","faction.power","faction.wealth","region.transfer","region.price_shock","region.disaster","region.prosperity","player.karma","player.res","event.spawn","world.tension","chronicle.write"]
const QUOTA = {"faction.declare_war":"war","region.transfer":"land","region.disaster":"dis","player.res":"res","event.spawn":"ev"}
const LIMITS = {"faction.relation":{"delta":[-15,15]},"faction.tribute":{"amt":[20,200],"days":[6,20]},"faction.power":{"pct":[-0.12,0.12]},"faction.wealth":{"amt":[-400,400]},"region.price_shock":{"mul":[0.6,1.8],"days":[1,10]},"region.prosperity":{"delta":[-10,10]},"player.karma":{"delta":[-5,5]},"world.tension":{"delta":[-25,25]}}
var world: WorldSystem
func _init(w:WorldSystem)->void:world=w
func fac_id(value:Variant)->Variant:
	if value in ["P","p","player","玩家","浮空仙门"]:return "P"
	if value is String:
		if value.is_valid_int() and not value.begins_with("-"):return int(value)
		for i in world.defs["FAC"].size():
			var label:String=world.defs["FAC"][i]["name"]
			if value in label or label in value:return i
	return value
func reg_id(value:Variant)->Variant:
	if value is String:
		if value.is_valid_int() and not value.begins_with("-"):return int(value)
		for i in world.defs["REG"].size():
			if world.defs["REG"][i]["name"] in value:return i
	return value
static func is_player(value:Variant)->bool:
	return value is String and value=="P"
static func number(value:Variant)->float:
	if value is String:
		var re:=RegEx.new()
		re.compile("^[\\s]*([+-]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?)")
		var hit:=re.search(value)
		return float(hit.get_string(1)) if hit else 0.0
	if value is int or value is float:return float(value) if is_finite(float(value)) else 0.0
	return 0.0
func policy(action:String,params:Variant,used:Dictionary)->Dictionary:
	if not action in NAMES:return {"err":"不在天道白名单"}
	if not params is Dictionary:return {"err":"参数无效"}
	var p:Dictionary=params.duplicate(true)
	p.erase("data")
	for k in ["a","b","f","from","to"]:
		if p.has(k):p[k]=fac_id(p[k])
	if p.has("r"):p.r=reg_id(p.r)
	var limits:Dictionary=LIMITS.get(action,{}).duplicate(true)
	if action=="faction.relation" and (is_player(p.get("a")) or is_player(p.get("b"))):limits.delta=[-8,8]
	if action=="player.res":
		var cap:float=40 if p.get("res")=="rep" else minf(300,80*world.S.level+100)
		limits.amt=[-cap,cap]
	for k in limits:
		if p.has(k):p[k]=clampf(number(p[k]),limits[k][0],limits[k][1])
	match action:
		"faction.declare_war":
			if is_player(p.get("a")):return {"err":"天道不能替玩家宣战"}
			if is_player(p.get("b")):
				var f:Variant=p.get("a")
				if not (f is int or f is float) or f<0 or f>=world.W.fac.size():return {"err":"参数无效"}
				if world.relation(f,"P") > -30:return {"err":"对玩家宣战需双方交恶（好感 < -30）"}
		"faction.ally":
			if is_player(p.get("a")) or is_player(p.get("b")):return {"err":"与玩家结盟须由玩家亲自谈成"}
		"faction.break_alliance":
			if is_player(p.get("a")) or is_player(p.get("b")):return {"err":"玩家的盟约不能由天道解除"}
		"faction.tribute":
			if is_player(p.get("from")) or is_player(p.get("to")):return {"err":"涉及玩家的朝贡须由玩家同意"}
		"player.res":
			if not p.get("res") in ["stone","herb","wood","qi","rep"]:return {"err":"只能调整灵石/灵药/灵木/灵气/声望"}
		"event.spawn":
			if not p.get("id") is String or not world.event_defs.has(p.id):return {"err":"未知事件"}
			var e:Dictionary=world.event_defs[p.id]
			if e.get("sys",false) or e.get("chain",false):return {"err":"该事件只能由引擎触发"}
	if QUOTA.has(action):
		var k:String=QUOTA[action]
		used[k]=int(used.get(k,0))+1
		if used[k]>1:return {"err":"本期此类动作已达上限"}
	used.total=int(used.get("total",0))+1
	if used.total>5:return {"err":"超过每期动作数上限"}
	return {"name":action,"p":p}
func schema_lines()->String:
	var lines:PackedStringArray=[]
	for action in NAMES:
		lines.append(action+" "+JSON.stringify(world.schemas[action]["p"])+" caps="+JSON.stringify(LIMITS.get(action,{})))
	return "\n".join(lines)
func apply_actions(actions:Variant)->Dictionary:
	var result:Dictionary={"accepted":[],"rejected":[]}
	var used:Dictionary={}
	if not actions is Array:return result
	for item in actions.slice(0,8):
		var action:String=""
		var params:Variant={}
		if item is Array and not item.is_empty():
			action=str(item[0]);params=item[1] if item.size()>1 else {}
		elif item is Dictionary:
			action=str(item.get("action",item.get("name",item.get("type",""))))
			params=item.get("params",item.get("args",item.get("p",item.duplicate(true))))
			if params is Dictionary:
				params=params.duplicate(true)
				for k in ["action","name","type"]:params.erase(k)
		var checked:Dictionary=policy(action,params,used)
		if checked.has("err"):
			result.rejected.append({"action":action,"err":checked.err});continue
		var applied:Dictionary=world.act(checked.name,checked.p,"llm")
		result["accepted" if applied.ok else "rejected"].append(applied)
	return result
