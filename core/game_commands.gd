class_name GameCommands
extends RefCounted
## Single UI command boundary. Existing tested rule modules remain authoritative.
var runtime: GameRuntime
func _init(value: GameRuntime) -> void:
	runtime = value
## R1 撤销：建造 / 搬迁 / 拆除前拍快照，UNDO_SEC 秒内可撤销一次。
const UNDO_SEC := 12.0
var _undo: Dictionary = {}
func _snap(kind: String) -> Dictionary:
	var s := runtime.state
	return {"kind": kind, "b": s["buildings"].duplicate(true), "res": s["res"].duplicate(true), "next": s["nextId"], "built": s["stats"].get("built", 0), "t": Time.get_ticks_msec()}
func can_undo() -> bool:
	return not _undo.is_empty() and (Time.get_ticks_msec() - int(_undo["t"])) < UNDO_SEC * 1000.0
func undo_kind() -> String:
	return str(_undo.get("kind", "")) if can_undo() else ""
func undo_left() -> float:
	return maxf(0.0, UNDO_SEC - (Time.get_ticks_msec() - int(_undo.get("t", 0))) / 1000.0) if can_undo() else 0.0
func result(ok: bool, text := "") -> Dictionary:
	return {"ok": ok, "txt": text if not text.is_empty() else ("操作完成" if ok else "条件不足，操作未执行")}
func run(id: String, p: Dictionary = {}) -> Dictionary:
	var s := runtime.state
	var a := runtime.actions
	var w := runtime.world
	var out: Variant
	match id:
		"diplomacy": return diplomacy(p["kind"],int(p["f"]),p.get("compensate",false))
		"ai_deal":
			if runtime.ai == null or not p.get("deal") is Dictionary:
				return result(false,"交易不可用")
			var deal_out: Dictionary = runtime.ai.deal_exec(str(p.get("target","")), p["deal"])
			if deal_out.has("err"): return result(false, str(deal_out["err"]))
			return result(true, str(deal_out.get("txt","交易完成")))
		"sect_event": return resolve_sect_event(int(p["uid"]),p["mode"])
		"defend": return defend_request(str(p.get("from", "menu")))
		"orb":
			var found:Dictionary={}
			for orb in runtime.sim.orb_payloads:
				if int(orb["uid"])==int(p["uid"]):found=orb
			if found.is_empty():return result(false,"灵光已消散")
			runtime.sim.orb_payloads.erase(found)
			s["_orbs"]=maxi(0,int(s["_orbs"])-1)
			var amount:=12+4*int(s["level"])
			# R5 灵光连击：3.5 秒内接连拾取，每连一次额外 +25%（最多 8 连）；灵潮中再加
			var now:=float(p.get("now", Time.get_ticks_msec()/1000.0))
			var cb:Dictionary=runtime.combo
			cb["n"]=int(cb["n"])+1 if now-float(cb["t"])<3.5 else 0
			cb["t"]=now
			var extra:=int(round(amount*0.25*mini(int(cb["n"]),8))) if int(cb["n"])>0 else 0
			if int(s["_tide"].get("on",0))==1:extra+=8+2*int(s["level"])
			amount+=extra
			s["res"]["qi"]=minf(runtime.sim.qi_cap(),s["res"]["qi"]+amount)
			s["stats"]["orb"]=s["stats"].get("orb",0)+1
			var bonus:=runtime.sim.rnd()<0.3
			if bonus:s["res"]["pill"]+=1
			var r:=result(true,"%s拾得灵光：灵气 +%d%s" % ["连击×%d · " % (int(cb["n"])+1) if int(cb["n"])>0 else "",amount,"、灵丹 +1" if bonus else ""])
			r["gain"]=amount
			r["combo"]=int(cb["n"])+1
			return r
		"crystal":
			# R5 灵晶簇：轻触聚气，30 秒冷却
			var cbd:Dictionary=a.find_building(int(p["id"]))
			if cbd.is_empty() or str(cbd["type"])!="crystal":return result(false,"不是灵晶簇")
			var now2:=float(p.get("now", Time.get_ticks_msec()/1000.0))
			var ready:=float(runtime.crystal_cd.get(int(cbd["id"]),0.0))
			if now2<ready:return result(false,"晶簇还在回气（%d 秒）" % int(ceil(ready-now2)))
			runtime.crystal_cd[int(cbd["id"])]=now2+30.0
			var q:=int(round((30.0+15.0*float(s["level"]))*SectSim.mult(float(cbd["lvl"]))))
			s["res"]["qi"]=minf(runtime.sim.qi_cap(),s["res"]["qi"]+q)
			var r2:=result(true,"晶簇汇聚灵气 +%d（30 秒后可再聚）" % q)
			r2["gain"]=q
			r2["id"]=int(cbd["id"])
			return r2
		"layout":
			var lr:Dictionary=a.auto_layout()
			return result(bool(lr["ok"]),str(lr["txt"]))
		"ascend":
			if s["ascended"] or a.count_building("gate")==0 or s["rep"]<5000 or s["res"]["pill"]<300:return result(false,"需飞升台、声望5000、灵丹300")
			s["res"]["pill"]-=300;s["ascended"]=true
			return result(true,"举宗飞升，全宗产出永久 +50%")
		"recruit": out = a.recruit()
		"promote": out = a.promote(int(p["index"]))
		"lord": return result(a.assign_lord(int(p["index"]), int(p["island"])))
		"place":
			var snap := _snap("place")
			var nb := a.place(p["kind"], int(p["x"]), int(p["z"]), int(p.get("rot", 0)))
			if nb.is_empty():
				return result(false, a.place_check(p["kind"], int(p["x"]), int(p["z"])))
			_undo = snap
			return result(true, "已建造" + str(runtime.sim.B[p["kind"]]["name"]))
		"move":
			var snap := _snap("move")
			if not a.move_building(int(p["id"]), int(p["x"]), int(p["z"]), int(p.get("rot", -1))):
				return result(false, "这里放不下")
			_undo = snap
			return result(true, "已搬迁")
		"demolish":
			var snap := _snap("demolish")
			if not a.demolish(int(p["id"])):
				return result(false)
			_undo = snap
			return result(true, "已拆除，返还一半材料")
		"undo":
			if not can_undo():
				return result(false, "没有可撤销的操作")
			s["buildings"] = _undo["b"].duplicate(true)
			s["res"] = _undo["res"].duplicate(true)
			s["nextId"] = _undo["next"]
			s["stats"]["built"] = _undo["built"]
			var what: String = {"place": "建造", "move": "搬迁", "demolish": "拆除"}.get(_undo["kind"], "操作")
			_undo = {}
			return result(true, "已撤销" + what)
		"upgrade":
			var text := a.upgrade_building(int(p["id"]))
			return result(text.is_empty(), "建筑已升级" if text.is_empty() else text)
		"level":
			var text := a.upgrade_sect()
			return result(text.is_empty(), "宗门已升阶" if text.is_empty() else text)
		"explore": return result(a.explore(p["indices"]))
		"competition": return result(a.competition())
		"commission": return result(a.complete_commission(int(p["index"])))
		"world_act": return w.act(p["name"], p.get("params", {}), "player")
		"relief":
			if runtime.realms == null: return result(false, "旧版规则下不可用")
			var rr: Dictionary = runtime.realms.relief(int(p["r"]))
			return result(bool(rr["ok"]), str(rr["text"]))
		"suppress":
			if runtime.realms == null: return result(false, "旧版规则下不可用")
			var rs: Dictionary = runtime.realms.suppress()
			return result(bool(rs["ok"]), str(rs["text"]))
		"xianjie":
			var xw: String = runtime.sim.xj_up()
			return result(xw == "", xw if xw != "" else "登上第 %d 重仙阶：仓储上限 +20%%、全宗产出 +10%%" % runtime.sim.xj())
		"fabao":
			var fk := str(p.get("kind", ""))
			var fw: String = runtime.sim.fabao_block(fk)
			if fw != "": return result(false, fw)
			runtime.sim.pay(runtime.sim.fabao_cost(fk))
			if fk == "hu":
				w.act("player.buff", {"k": "def", "amt": 30, "days": 10}, "rules")
			else:
				runtime.state["zm_until"] = maxf(float(runtime.state.get("zm_until", 0.0)), float(w.W["d"])) + 10.0
			runtime.state["stats"]["fabao"] = int(runtime.state["stats"].get("fabao", 0)) + 1
			return result(true, "炼成%s：%s" % [str(SectSim.FABAO[fk]["n"]), str(SectSim.FABAO[fk]["d"])])
		"branch", "branch_up":
			if runtime.realms == null: return result(false, "旧版规则下不可用")
			var rb: Dictionary = runtime.realms.found_branch(int(p["r"])) if id == "branch" else runtime.realms.upgrade_branch(int(p["r"]))
			return result(bool(rb["ok"]), str(rb["text"]))
		"palace":
			if runtime.realms == null: return result(false, "旧版规则下不可用")
			var rp: Dictionary = runtime.realms.build_palace(int(p["r"]))
			return result(bool(rp["ok"]), str(rp["text"]))
		"dispatch": out = w.dispatch(p["kind"], int(p["r"]), p.get("options", {}))
		"recall": return result(w.recall(int(p["id"])))
		"event": return w.resolve_event(int(p["uid"]), int(p["choice"]))
		"bid": out = w.auction_bid()
		"auction_close": out = w.auction_close()
		"siege": return w.siege(int(p["r"]))
		"black": out = w.black_buy(int(p["r"]), int(p["index"]))
		"contract":
			w.sign_contract(p["offer"])
			return result(true, "契约已签订")
		"break_contract":
			for contract in w.W["contracts"].duplicate():
				if int(contract["id"]) == int(p["id"]): w.break_contract(contract, "主动解约")
			return result(true, "契约已解除")
		"exp_start": return w.exp_start(p["seeds"], int(p.get("deep", 0)))
		"exp_choose": return w.exp_choose(p["mode"])
		"protect": w.ensure()["protect"] = bool(p["value"])
		"hard": w.ensure()["hard"] = bool(p["value"])
		"trade":
			var good: String = p["good"]
			var qty: int = int(p["qty"])
			if qty <= 0 or not w.defs["GOODS"].has(good): return result(false, "货物或数量无效")
			var sell: bool = p["sell"]
			var value := w.quote(4, good, qty, sell)
			if (sell and w.have(good) < qty) or (not sell and s["res"]["stone"] < value): return result(false, "资源不足")
			w.trade(4, good, qty, sell)
			w.add_good(good, -qty if sell else qty)
			s["res"]["stone"] += value if sell else -value
			return result(true, ("卖出" if sell else "买入") + str(qty) + "，灵石 " + str(value))
		"island":
			var i := int(p["index"])
			if i < 1 or i >= s["owned"].size(): return result(false)
			var price := SectSim.isle_price(i)
			var cost: int = price[0]
			var rep: int = price[1]
			if s["owned"][i] or s["res"]["stone"] < cost or s["rep"] < rep: return result(false, "需声望 %d、灵石 %d，且未购入此峰" % [rep, cost])
			s["res"]["stone"] -= cost
			s["owned"][i] = true
		"pick_isle":
			var t1: String = runtime.sim.pick_unlock()
			return result(t1.is_empty(), "新岛已从云海升起" if t1.is_empty() else t1)
		"grow_isle":
			var t2: String = runtime.sim.pick_grow(int(p.get("index", 0)))
			return result(t2.is_empty(), "此岛已扩大一圈" if t2.is_empty() else t2)
		"recipe":
			if not int(p["index"]) in [0, 1, 2]: return result(false)
			s["recipe"] = int(p["index"])
		"edict":
			if not p["mode"] in ["growth", "insight", "ward"]: return result(false)
			s["edict"]["mode"] = p["mode"]
		"steward":
			if p.has("rule"):
				if not str(p["rule"]) in Steward.RULES: return result(false)
				Steward.set_rule(s, str(p["rule"]), bool(p.get("on", false)))
				return result(true, "%s：%s" % [Steward.RULE_NAMES[str(p["rule"])], "开" if bool(p.get("on", false)) else "关"])
			if p.has("reserve"):
				var k := str(p["reserve"])
				if not Steward.DEF_RESERVE.has(k): return result(false)
				Steward.set_reserve(s, k, int(p.get("v", 0)))
				return result(true, "储备线已改")
			return result(false)
		"pulse":
			if s["edict"]["charge"] < 100: return result(false, "灵机尚未圆满")
			s["edict"].merge({"charge": 0, "buff": s["edict"]["mode"], "buffT": 30, "pulses": s["edict"]["pulses"] + 1}, true)
		"pray":
			var opt: Variant = pray_option(str(p.get("w", "")))
			if opt == null: return result(false, "未知天象")
			var cost := pray_cost(opt)
			if int(s["res"]["stone"]) < cost[0] or int(s["res"]["pill"]) < cost[1]: return result(false, "资源不足：需灵石 %d%s" % [cost[0], ("、灵丹 %d" % cost[1]) if cost[1] > 0 else ""])
			s["res"]["stone"] -= cost[0]
			s["res"]["pill"] -= cost[1]
			runtime.sim.set_wx(str(opt["id"]), PRAY_SEC)
			s["stats"]["pray"] = int(s["stats"].get("pray", 0)) + 1
			return result(true, "天象转为「%s」：%s，持续约 %d 秒" % [opt["wx"], opt["fx"], int(PRAY_SEC)])
		"reset":
			runtime.reset_game()
			return result(true, "已重置为新宗门")
		"speed":
			if not int(p["value"]) in [1, 2, 4]: return result(false)
			s["speed"] = int(p["value"])
		"pause": runtime.running = not runtime.running
		"save":
			var saved := runtime.save_game()
			return result(saved, "保存成功" if saved else "保存失败，请检查存储空间")
		"import":
			var imported := runtime.import_game(p["text"])
			return result(imported, "已载入存档" if imported else "存档格式或版本无效，当前进度未替换")
		_: return result(false, "未知操作：" + id)
	if out is Dictionary:
		if out.has("err"): return result(false, str(out["err"]))
		if out.has("ok") and not out["ok"]: return result(false, str(out.get("reason", "条件不足")))
		return result(true, str(out.get("txt", "操作完成")))
	return result(true)

func sect_event_choices(event: Dictionary) -> Array:
	var a:=runtime.actions
	var n:int=event.get("n",runtime.state["disciples"].size())
	match event["id"]:
		"ausp":return [{"label":"收下灵石（+%d）" % event["gold"],"mode":"accept"}]
		"beast":
			var choices:=[{"label":"弟子迎战（损失 %d 灵石、%d 灵木）" % [n*12,n*6],"mode":"fight"}]
			if a.count_building("beast")>0:choices.push_front({"label":"灵兽园出战（无损，声望 +%d、灵丹 +2）" % [15+5*a.count_building("beast")],"mode":"garden"})
			if a.count_building("lingguan")>0:choices.push_front({"label":"请灵官显圣（无损，声望 +12）","mode":"guardian"})
			if a.count_building("pillar")>0:choices.push_front({"label":"启动护山大阵（无损，声望 +10）","mode":"array"})
			if runtime.state["res"]["pill"]>=3:choices.append({"label":"投喂灵丹（-3 灵丹，声望 +5）","mode":"feed"})
			# R4：亲自坐镇守山（实战），放在倒数第二项
			if runtime.state["disciples"].size() > 0:
				choices.append({"label":"⚔ 亲自坐镇守山（实战：点屏出剑、施放天雷，奖励丰厚）","mode":"defend"})
			# v30：御剑迎战放最后一项（对照测试取第 1 项，不受影响）
			choices.append({"label":"⚔ 御剑迎战（胜率约 %d%%）" % int(raid_chance()*100),"mode":"duel"})
			return choices
		"wander":
			# v29：散修可收入门下（放在第 2 项；第 1 项与 three.js 原版一致，对照测试取第 1 项）
			var w:=wanderer_of(event)
			var cap_ok:bool=runtime.state["disciples"].size()<runtime.actions.capacity()
			return [{"label":"赠 50 灵石结缘（声望 +25）","mode":"gift"},{"label":("收入门下（%s · %s期）" % [w["name"],["练气","筑基","金丹"][int(w["realm"])]]) if cap_ok else "收入门下（弟子已满）","mode":"recruit"},{"label":"婉拒","mode":"decline"}]
		"realm":return [{"label":"派弟子探索（获得 2～6 灵丹）","mode":"explore"},{"label":"稳妥为上，不去","mode":"decline"}]
		"merchant":return [{"label":"100 灵石买 70 灵木","mode":"buy"},{"label":"40 灵木换 90 灵石","mode":"sell"},{"label":"离开","mode":"decline"}]
	return []
func resolve_sect_event(uid:int,mode:String)->Dictionary:
	var events:Array=runtime.sim.event_payloads
	var event:Dictionary={}
	for e in events:
		if e["uid"]==uid:event=e
	if event.is_empty():return result(false,"事件已结束")
	var valid:=false
	for c in sect_event_choices(event):
		if c["mode"]==mode:valid=true
	if not valid:return result(false,"此选项当前不可用")
	var s:=runtime.state
	var n:int=event.get("n",s["disciples"].size())
	match event["id"]+":"+mode:
		"ausp:accept":s["res"]["stone"]+=event["gold"]
		"beast:fight":s["res"]["stone"]=maxf(0,s["res"]["stone"]-n*12);s["res"]["wood"]=maxf(0,s["res"]["wood"]-n*6)
		"beast:garden":s["rep"]+=15+5*runtime.actions.count_building("beast");s["res"]["pill"]+=2
		"beast:guardian":s["rep"]+=12
		"beast:array":s["rep"]+=10
		"beast:feed":s["res"]["pill"]-=3;s["rep"]+=5
		"wander:gift":
			if s["res"]["stone"]<50:return result(false,"灵石不足")
			s["res"]["stone"]-=50;s["rep"]+=25
		"beast:duel":
			return raid_duel(event)
		"beast:defend":
			events.erase(event)
			return defend_request("event")
		"wander:recruit":
			if s["disciples"].size()>=runtime.actions.capacity():return result(false,"弟子已满，请建弟子舍或升级宗门")
			var w:=wanderer_of(event)
			var d:=SaveData.make_disciple(float(w["seed"]))
			d["realm"]=int(w["realm"]);d["rank"]=0
			s["disciples"].append(d)
			events.erase(event)
			return result(true,"散修「%s」拜入山门" % d["name"])
		"realm:explore":s["res"]["pill"]+=2+int(runtime.sim.rnd()*5)
		"merchant:buy":
			if s["res"]["stone"]<100:return result(false,"灵石不足")
			s["res"]["stone"]-=100;s["res"]["wood"]+=70
		"merchant:sell":
			if s["res"]["wood"]<40:return result(false,"灵木不足")
			s["res"]["wood"]-=40;s["res"]["stone"]+=90
	events.erase(event)
	return result(true,"因果已了结")

func diplomacy(kind:String,f:int,compensate:=false)->Dictionary:
	var w:=runtime.world
	var s:=runtime.state
	if f<0 or f>=w.W["fac"].size():return result(false,"势力不存在")
	var faction:Dictionary=w.W["fac"][f]
	if not faction["alive"]:return result(false,"该势力已覆灭")
	var definition:Dictionary=w.defs["FAC"][f]
	var war:=w.war_of("P",f)
	var power:=w.player_power()
	var relation:=w.relation(f,"P")
	match kind:
		"gift":
			if not war.is_empty():return result(false,"交战中无法赠礼")
			var cost:=150+50*int(s["level"])
			if s["res"]["stone"]<cost:return result(false,"灵石不足")
			s["res"]["stone"]-=cost
			var delta:=w.model.ri(6,10)+(5 if definition["trait"]=="tan" else 0)
			w.act("faction.relation",{"a":f,"b":"P","delta":delta},"player")
			return result(true,w.fname(f)+"收下厚礼，好感 +"+str(delta))
		"ally":
			if not war.is_empty() or relation<50 or not w.treaty("ally","P",f).is_empty():return result(false,"结盟需好感≥50，且未交战、未结盟")
			var probability:=clampf((relation-40)/40.0+power/faction["pow"]*0.3,0.1,0.95)
			if w.model.rnd()<probability:return w.act("faction.ally",{"a":"P","b":f},"player")
			w.act("faction.relation",{"a":f,"b":"P","delta":-2},"player")
			return result(true,w.fname(f)+"婉拒结盟：时机未到（好感 -2）")
		"war":
			var r:=w.act("faction.declare_war",{"a":"P","b":f},"player")
			if r["ok"] and definition["camp"] in ["zheng","fan","shang"] and w.relation(f,"P")>-50:w.act("player.karma",{"delta":-6},"player")
			return r
		"peace":
			if war.is_empty():return result(false,"当前未交战")
			var accepted:bool=w.pscore(war)>=2 or faction["weary"]>4 or power>faction["pow"]*0.9
			if not accepted:
				if not compensate:return {"ok":false,"txt":"对方要求赔偿400灵石才肯停战","compensation":true}
				if s["res"]["stone"]<400:return result(false,"灵石不足")
				s["res"]["stone"]-=400
			return w.act("faction.make_peace",{"a":"P","b":f,"days":10},"player")
		"demand":
			if power<faction["pow"]*1.5:return result(false,"需战力至少为对方1.5倍")
			if w.model.rnd()<0.75:
				w.act("faction.tribute",{"from":f,"to":"P","amt":maxf(30,WorldState.jround(faction["wealth"]*0.05)),"days":15},"player")
				w.act("faction.relation",{"a":f,"b":"P","delta":-15},"player")
				return result(true,w.fname(f)+"答应朝贡"+DayClock.dur(15, ""))
			w.act("faction.relation",{"a":f,"b":"P","delta":-10},"player")
			return result(true,w.fname(f)+"拒绝朝贡，好感 -10")
		"offer":
			w.act("faction.tribute",{"from":"P","to":f,"amt":80,"days":12},"player")
			w.act("faction.relation",{"a":f,"b":"P","delta":18},"player")
			if not war.is_empty():w.act("faction.make_peace",{"a":"P","b":f,"days":12},"player")
			return result(true,"已称臣纳贡：每"+DayClock.dur(3, "")+"80灵石，好感 +18")
		"duel":
			if not war.is_empty():return result(false,"交战中无法邀约大比")
			if s["res"]["stone"]<100:return result(false,"灵石不足")
			s["res"]["stone"]-=100
			var c:=w.pc(faction["pow"]*0.3)
			w.act("player.res",{"res":"rep","amt":100 if c["ok"] else 15},"player")
			w.act("faction.relation",{"a":f,"b":"P","delta":5 if c["ok"] else 3},"player")
			if c["ok"]:w.chron("🏆 浮空仙门与"+w.fname(f)+"切磋论道，技高一筹。","ev")
			return result(true,"大比获胜，声望 +100" if c["ok"] else "惜败，声望 +15")
	return result(false,"未知外交操作")


## v29：游方散修的身份由事件编号决定（坐标哈希），不消耗游戏随机数，前后多次查看结果一致
func wanderer_of(event: Dictionary) -> Dictionary:
	var u := float(int(event.get("uid", 0)))
	var h1 := fposmod(sin(u * 12.9898 + 4.1) * 43758.5453, 1.0)
	var h2 := fposmod(sin(u * 78.233 + 1.7) * 24634.6345, 1.0)
	var lvl := int(runtime.state["level"])
	var realm := 0
	if h2 < 0.3 + lvl * 0.1:
		realm = mini(2, 1 + int(h2 * 10.0) % maxi(1, lvl))
	var seed := 0.05 + h1 * 9.9
	return {"seed": seed, "realm": realm, "name": SaveData.make_disciple(seed)["name"]}


# ---------------------------------------------------------------- v30 妖兽袭山 ----
## 灵兽潮升级为「妖兽袭山」：黑蛟 35 秒飞到目标浮岛。原来的应对选项全部保留；新增「御剑迎战」。
## 迎战胜负用独立随机数（事件编号 + 尝试次数 + 日期做种子），不碰游戏随机数；到达时未处理则抢掠。
const RAID_TIME := 35.0


static func _h(u: float, k: float) -> float:
	return fposmod(sin(u * 12.9898 + k * 78.233) * 43758.5453, 1.0)


func raid_target(event: Dictionary) -> int:
	var owned: Array = runtime.state.get("owned", [true])
	var ids: Array = []
	for i in owned.size():
		if owned[i]:
			ids.append(i)
	if ids.is_empty():
		return 0
	return ids[int(_h(float(event.get("uid", 0)), 3.0) * ids.size()) % ids.size()]


func raid_power() -> float:
	var p := 0.0
	for d in runtime.state.get("disciples", []):
		if not d.get("away", false):
			p += pow(int(d.get("realm", 0)) + 1, 2)
	return p


func raid_strength() -> float:
	var st: Dictionary = runtime.state.get("stats", {})
	return 6.0 + 7.0 * float(runtime.state.get("level", 1)) + 4.0 * float(st.get("raid", 0))


func raid_chance() -> float:
	var p := raid_power()
	var s := raid_strength()
	return clampf(p / maxf(1.0, p + s) * 1.35, 0.15, 0.95)


func raid_reward() -> Dictionary:
	var L := float(runtime.state.get("level", 1))
	return {"stone": 120.0 + 90.0 * L, "wood": 80.0 + 50.0 * L, "herb": 20.0 + 10.0 * L}


func raid_shielded(event: Dictionary) -> bool:
	var t := raid_target(event)
	for b in runtime.state.get("buildings", []):
		if b["type"] == "shield" and runtime.sim.isl_of(b) == t:
			return true
	return false


func _raid_win(event: Dictionary, rep: float) -> String:
	var s := runtime.state
	var r := raid_reward()
	for k in r:
		s["res"][k] += r[k]
	s["rep"] += rep
	if not s.has("stats"):
		s["stats"] = {}
	s["stats"]["raid"] = int(s["stats"].get("raid", 0)) + 1
	s["stats"]["kill"] = int(s["stats"].get("kill", 0)) + 1
	runtime.sim.event_payloads.erase(event)
	return "缴获灵石 %d、灵木 %d、灵药 %d，声望 +%d" % [r["stone"], r["wood"], r["herb"], rep]


func raid_duel(event: Dictionary) -> Dictionary:
	var tries := int(event.get("tries", 0))
	event["tries"] = tries + 1
	var rng := Mulberry32.new(int(event.get("uid", 0)) * 7919 + tries * 104729 + int(runtime.state["day"]) * 31)
	var ch := raid_chance()
	if rng.next() < ch:
		return result(true, "⚔ 众弟子斩杀黑蛟！" + _raid_win(event, 40.0))
	var n := 0
	for d in runtime.state["disciples"]:
		if n >= 3:
			break
		if not d.get("away", false):
			d["xp"] = float(d["xp"]) * 0.8
			n += 1
	return result(false, "迎战失利，%d 名弟子修为受损（胜率 %d%%），黑蛟仍在逼近" % [n, int(ch * 100)])


## 黑蛟到达：有护山大阵的岛自动击退，否则抢走 15% 灵石、灵药、灵木
func raid_arrive(event: Dictionary) -> Dictionary:
	if raid_shielded(event):
		return result(true, "护山大阵震退黑蛟！" + _raid_win(event, 30.0))
	var s := runtime.state
	var lost := {}
	for k in ["stone", "herb", "wood"]:
		lost[k] = floor(float(s["res"][k]) * 0.15)
		s["res"][k] -= lost[k]
	runtime.sim.event_payloads.erase(event)
	return result(false, "黑蛟抢走灵石 %d、灵药 %d、灵木 %d" % [lost["stone"], lost["herb"], lost["wood"]])


# ---------------------------------------------------------------- R4 守山实战 ----
## 规则对照 three.js v6.9.6 的 DF：灵兽分波次自云海跃上主峰，扑向大殿；山门有血量，失守则受损。
## 开战只是在运行时上挂一个请求（runtime.defend_req），宗门场景看到后开打；结算走 defend_result。
const DEFEND_COOLDOWN := 120.0
var defend_last := -1e9   # 上次从菜单开「守山试炼」的时间（Time 秒）


func defend_gate_max() -> int:
	var s := runtime.state
	var pil := runtime.actions.count_building("pillar")
	var sh := runtime.actions.count_building("shield") > 0
	var mul := 1.0
	if runtime.actions.count_building("shanmen") > 0:
		mul += 0.15
	if runtime.actions.count_building("lingguan") > 0:
		mul += 0.35
	return int(round((100.0 + 10.0 * float(s["level"]) + 40.0 * pil + (120.0 if sh else 0.0)) * mul))


func defend_waves() -> int:
	return 3 if int(runtime.state["level"]) >= 3 else 2


func defend_request(from: String) -> Dictionary:
	if runtime.state["disciples"].size() < 1:
		return result(false, "宗门尚无弟子，先招募几名再来守山")
	if runtime.get_meta("defend_active", false):
		return result(false, "守山之战正在进行")
	if from == "menu":
		var now := Time.get_ticks_msec() / 1000.0
		if now - defend_last < DEFEND_COOLDOWN:
			return result(false, "弟子尚在调息，%d 秒后可再开试炼" % int(ceil(DEFEND_COOLDOWN - (now - defend_last))))
		defend_last = now
	runtime.set_meta("defend_req", from)
	return result(true, "灵兽自云海杀来，坐镇守山！")


## 结算：赢了按等级、斩杀数、妖王、灵兽园加成给声望灵石灵丹；输了（失守或撤阵）按弟子数和剩余灵兽扣灵石灵木。
func defend_result(win: bool, fled: bool, kills: int, boss: bool, left: int, gate_frac: float) -> Dictionary:
	var s := runtime.state
	var L := float(s["level"])
	var gard := runtime.actions.count_building("beast")
	var mul := 1.0 + 0.25 * gard
	if not s.has("stats"):
		s["stats"] = {}
	var st: Dictionary = s["stats"]
	st["kill"] = int(st.get("kill", 0)) + kills
	var out := {"win": win, "fled": fled, "kills": kills, "boss": boss}
	if win:
		var rep := int(round((25.0 + 12.0 * L) * mul * (1.4 if boss else 1.0)))
		var stone := int(round((120.0 + 70.0 * L + kills * 8.0) * mul))
		var pill := 1 + int(L) + (2 if boss else 0)
		s["rep"] += rep
		s["res"]["stone"] += stone
		s["res"]["pill"] += pill
		st["def"] = int(st.get("def", 0)) + 1
		out.merge({"rep": rep, "stone": stone, "pill": pill, "title": "守山大捷",
			"text": "斩杀灵兽 %d 头%s，山门剩余 %d%%。\n声望 +%d · 灵石 +%d · 灵丹 +%d%s" % [kills, "，妖王伏诛" if boss else "", int(round(gate_frac * 100.0)), rep, stone, pill,
				("\n（灵兽园驯兽加成 +%d%%）" % (gard * 25)) if gard > 0 else ""]})
	else:
		var n := int(s["disciples"].size())
		var ls := n * 14 + left * 10
		var lw := n * 7 + left * 5
		s["res"]["stone"] = maxf(0.0, float(s["res"]["stone"]) - ls)
		s["res"]["wood"] = maxf(0.0, float(s["res"]["wood"]) - lw)
		out.merge({"stone": -ls, "wood": -lw, "title": "撤阵避战" if fled else "山门失守",
			"text": "%s宗门损失灵石 %d、灵木 %d。斩杀灵兽 %d 头。\n提示：多建护山阵柱、提升弟子境界，下次更易守住。" % ["弟子退守内殿，" if fled else "灵兽冲破山门，", ls, lw, kills]})
	runtime.state_changed.emit()
	return out


## 祈天（对照 three.js prayUI）：以灵石（与灵丹）改换天象约 150 秒，花费随宗门等级提高
const PRAY_SEC := 150.0
const PRAY_OPTS := [
	{"id": "clear", "nm": "祈晴", "wx": "晴", "fx": "天朗气清", "stone": 100, "pill": 0},
	{"id": "mist", "nm": "唤雾", "wx": "薄雾", "fx": "秘境收获 +30%", "stone": 150, "pill": 0},
	{"id": "rain", "nm": "祈灵雨", "wx": "灵雨", "fx": "灵气产出 +50%", "stone": 300, "pill": 5},
	{"id": "snow", "nm": "祈飞雪", "wx": "飞雪", "fx": "修炼速度 +20%", "stone": 300, "pill": 5},
	{"id": "storm", "nm": "引雷劫", "wx": "雷暴", "fx": "突破成功率 +6%", "stone": 500, "pill": 10}]
func pray_option(id: String) -> Variant:
	for o in PRAY_OPTS:
		if str(o["id"]) == id: return o
	return null
## [灵石, 灵丹]
func pray_cost(o: Dictionary) -> Array:
	var lv := float(runtime.state["level"])
	return [int(round(float(o["stone"]) * (0.6 + 0.4 * lv))), int(o["pill"])]
