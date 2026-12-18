extends SceneTree
## 批次 4b 测试：图鉴数据层 + 宗门志按年 + 成就对齐（headless，不需要显示器）。
## 运行：godot --headless --path . --script tests/codex_test.gd

var fails := 0


func _init() -> void:
	print("=== codex_test start ===")
	var rt := GameRuntime.new()
	rt.start(2024)

	# ---- 1. 建筑图鉴：覆盖全部类型 ----
	var cx: Dictionary = Codex.build(rt)
	var B: Dictionary = rt.sim.B
	check(Codex.ACH.size() == 18, "18 achievements defined")
	check(cx["buildings"].size() == B.size(), "building catalog covers all types (%d)" % B.size())
	var ids := {}
	for b in cx["buildings"]:
		ids[b["id"]] = true
		check(b["name"] != "", "building %s has name" % b["id"])
	for ty in B:
		check(ids.has(ty), "type %s in catalog" % ty)

	# ---- 2. 成就：与 _ach_tests 键序完全一致 ----
	var tests: Array = rt.sim._ach_tests()
	check(tests.size() == 18, "_ach_tests has 18")
	for i in 18:
		check(str(cx["achievements"][i]["id"]) == str(tests[i][0]),
			"ach[%d] key aligns (%s)" % [i, tests[i][0]])
		check(str(cx["achievements"][i]["name"]) != "", "ach %s has name" % tests[i][0])

	# ---- 3. 事件图鉴：九州全量 + 宗门5种 + 状态合法 ----
	var w = rt.world
	check(cx["wevents"].size() == w.event_defs.size(),
		"world event catalog full (%d)" % w.event_defs.size())
	check(cx["sevents"].size() == Codex.SECT_EVENTS.size(), "sect events = 5")
	for e in cx["wevents"]:
		check(e["st"] in ["待处理", "已排期", "未触发"], "wevent %s status valid" % e["id"])
	for e in cx["sevents"]:
		check(e["st"] in ["待处理", "未触发"], "sevent %s status valid" % e["id"])

	# ---- 4. 弟子：在宗 + 陨落/出走（注入 prof 验证） ----
	check(cx["disciples"].size() == rt.state["disciples"].size(), "live disciples listed")
	var prof: Dictionary = w.ensure().get("prof", {})
	prof["dTEST1"] = {"n": "陨落甲", "fallen": 42, "h": [], "b": {}}
	prof["dTEST2"] = {"n": "出走乙", "left": {"d": 7, "to": -1}, "h": [], "b": {}}
	prof["dTEST3"] = {"n": "在宗丙", "h": [], "b": {}}  # 无 fallen/left → 不应出现
	cx = Codex.build(rt)
	check(cx["departed"].size() >= 2, "departed entries found")
	var names := {}
	var kinds := {}
	for p in cx["departed"]:
		names[p["name"]] = p["kind"]
		kinds[p["kind"]] = true
	check(names.get("陨落甲", "") == "fallen", "fallen disciple listed")
	check(names.get("出走乙", "") == "left", "defected disciple listed")
	check(not names.has("在宗丙"), "live disciple not in departed")
	check(kinds.has("fallen") and kinds.has("left"), "both kinds present")
	prof.erase("dTEST1")
	prof.erase("dTEST2")
	prof.erase("dTEST3")

	# ---- 5. 宗门志按年：分组正确 ----
	# v75：编年按可见日（4 个模拟日 = 1 日）分年，测试按对照模式（K=1）验证分组逻辑
	var _jc := WorldExtended.JS_COMPAT
	WorldExtended.JS_COMPAT = true
	check(Codex.year_of(1) == 1, "day1 -> year1")
	check(Codex.year_of(360) == 1, "day360 -> year1")
	check(Codex.year_of(361) == 2, "day361 -> year2")
	check(Codex.year_of(720) == 2, "day720 -> year2")
	check(Codex.year_of(721) == 3, "day721 -> year3")
	var chron: Array = w.W["chron"]
	chron.clear()
	chron.append({"d": 730, "t": "晚"})
	chron.append({"d": 1, "t": "早"})
	chron.append({"d": 400, "t": "中"})
	cx = Codex.build(rt)
	var ys: Array = cx["years"]
	check(ys.size() == 3, "3 year groups (got %d)" % ys.size())
	WorldExtended.JS_COMPAT = _jc
	check(Codex.year_of(1441) == 2 and Codex.year_of(1439) == 1, "v75 year = 360 visible days")
	if ys.size() == 3:
		check(int(ys[0]["y"]) == 1 and int(ys[1]["y"]) == 2 and int(ys[2]["y"]) == 3, "year order 1,2,3")
		check(ys[0]["entries"].size() == 1 and str(ys[0]["entries"][0]["t"]) == "早", "year1 has day1 entry")
		check(ys[2]["entries"].size() == 1 and int(ys[2]["entries"][0]["d"]) == 730, "year3 has day730 entry")
	check(int(cx["chron_total"]) == 3, "chron total counted")
	chron.clear()

	# ---- 6. 成就状态联动 ----
	check(int(cx["ach_count"]) == 0, "fresh: 0 unlocked")
	rt.state["ach"]["asc"] = 1
	cx = Codex.build(rt)
	check(int(cx["ach_count"]) == 1, "after unlock: 1")
	for a in cx["achievements"]:
		if a["id"] == "asc":
			check(bool(a["got"]), "asc marked got")
		else:
			check(not bool(a["got"]), "others still locked")

	# ---- 7. 弟子状态文案 ----
	for d in cx["disciples"]:
		check(d["status"] in ["外出", "闭关", "待命", "执役", "修炼"], "status %s valid" % d["status"])

	if fails == 0:
		print("CODEX_TEST_ALL_PASS")
	else:
		print("CODEX_TEST_FAILED count=", fails)
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)
