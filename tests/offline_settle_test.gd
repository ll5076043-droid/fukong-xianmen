extends SceneTree
## 任务4-1 离线结算测试：封顶、摘要=真实差值、短离线跳过、缺 savedAt 跳过、
## 结算后立即落盘（不重复结算）、全程不触网。

const TMP := "user://offline_test_dir"
var fails := 0
var passes := 0


func check(ok: bool, msg: String) -> void:
	if ok:
		passes += 1
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	# ---------- 场景1：离线100小时 → 封顶3天，摘要与真实差值一致 ----------
	_reset()
	var old := _old_save()
	var saved_at := int(Time.get_unix_time_from_system() * 1000.0) - 100 * 3600000
	old["savedAt"] = saved_at
	SaveData._write(SaveData.SAVE_KEY, JSON.stringify(old))
	var w_day0: int = int(old.get("world", {}).get("d", 0)) if typeof(old.get("world")) == TYPE_DICTIONARY else 0
	var rt := GameRuntime.new()
	rt.start()
	check(not rt.offline_summary.is_empty(), "summary produced for100h away")
	var s: Dictionary = rt.offline_summary
	check(int(s.get("days", -1)) == 3, "capped at3 days (got %s)" % str(s.get("days")))
	check(int(s["world_day_after"]) - int(s["world_day_before"]) == 3, "world advanced exactly3")
	check(int(s["sect_day_after"]) - int(s["sect_day_before"]) == 3, "sect advanced exactly3")
	# 摘要资源差值 == 推进后状态与存档原值的真实差值
	var res_now: Dictionary = rt.state["res"]
	var delta_ok := true
	for k in ["stone", "wood", "pill", "qi", "herb"]:
		var expect: float = float(res_now[k]) - float(old["res"][k])
		var got: float = float(s["res_delta"].get(k, 0.0))
		if absf(expect - got) > 0.01:
			delta_ok = false
			print("  delta mismatch ", k, " expect=", expect, " got=", got)
	check(delta_ok, "res_delta matches actual state diff")
	check(absf(float(s["rep_delta"]) - (float(rt.state["rep"]) - float(old["rep"]))) <= 0.01, "rep_delta matches actual")
	# 摘要里的编年史条目必须真实存在于世界编年史尾部
	var chron: Array = rt.world.W["chron"]
	var chron_ok := true
	for e in s["chron_new"]:
		if not chron.has(e):
			chron_ok = false
	check(chron_ok, "chron_new entries all exist in W.chron")
	# 立即落盘：savedAt 已刷新为当下 → 同一文件再结算必须为空
	var raw_now := SaveData._read(SaveData.SAVE_KEY)
	var j := JSON.new()
	check(j.parse(raw_now) == OK and int(j.data.get("savedAt", 0)) > saved_at, "savedAt refreshed after settle")
	var rt2 := GameRuntime.new()
	rt2.start()
	check(rt2.offline_summary.is_empty(), "same save not settled twice")

	# ---------- 场景2：离线30分钟 → 不结算 ----------
	_reset()
	var short := _old_save()
	short["savedAt"] = int(Time.get_unix_time_from_system() * 1000.0) - 30 * 60000
	SaveData._write(SaveData.SAVE_KEY, JSON.stringify(short))
	var rt3 := GameRuntime.new()
	rt3.start()
	check(rt3.offline_summary.is_empty(), "30min away: no settle")
	check(int(rt3.state["day"]) == int(short["day"]), "30min away: day unchanged")

	# ---------- 场景3：缺 savedAt → 不结算 ----------
	_reset()
	var nos := _old_save()
	nos.erase("savedAt")
	SaveData._write(SaveData.SAVE_KEY, JSON.stringify(nos))
	var rt4 := GameRuntime.new()
	rt4.start()
	check(rt4.offline_summary.is_empty(), "missing savedAt: no settle")

	# ---------- 场景4：无存档（新游戏）→ 无摘要、正常开局 ----------
	_reset()
	var rt5 := GameRuntime.new()
	rt5.start()
	check(rt5.offline_summary.is_empty(), "fresh game: no summary")
	check(rt5.state["buildings"].size() >=1, "fresh game still boots")

	# ---------- 场景5：离线恰好1小时 → 结算1天 ----------
	_reset()
	var one := _old_save()
	one["savedAt"] = int(Time.get_unix_time_from_system() * 1000.0) - 3600000 -5000
	SaveData._write(SaveData.SAVE_KEY, JSON.stringify(one))
	var rt6 := GameRuntime.new()
	rt6.start()
	check(int(rt6.offline_summary.get("days", -1)) ==1, "1h away: exactly1 day")

	print("OFFLINE_SETTLE_SUMMARY passed=%d failed=%d" % [passes, fails])
	if fails == 0:
		print("OFFLINE_SETTLE_ALL_PASS")
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)


func _old_save() -> Dictionary:
	return {
		"v": 4, "app": "6.9.6", "savedAt": 1700000000000,
		"res": {"stone": 500.0, "wood": 100.0, "pill": 10.0, "qi": 5.0, "herb": 20.0},
		"rep": 30.0, "level": 2, "day": 5, "t": 0.3,
		"owned": [true, true, false, false, false], "nextId": 4,
		"ascended": false, "evT": 75.0, "recipe": 0,
		"stats": {"built": 2, "break": 0, "fail": 0, "orb": 0, "exp": 0},
		"wx": "clear", "wxT": 0.0, "exp": null, "ach": {},
		"edict": {"mode": "growth", "charge": 0.0, "buff": "", "buffT": 0.0, "pulses": 0},
		"sc": {},
		"buildings": [
			{"id": 1, "type": "hall", "x": 0, "z": 0, "lvl": 2, "rot": 0},
			{"id": 2, "type": "field", "x": 2, "z": 0, "lvl": 1, "rot": 0},
			{"id": 3, "type": "wood", "x": -2, "z": 1, "lvl": 1, "rot": 0},
		],
		"disciples": [
			{"realm": 0, "xp": 3.0, "seed": 0.11, "secl": 0.0, "rank": 1, "peak": -1},
			{"realm": 1, "xp": 20.0, "seed": 0.22, "secl": 0.0, "rank": 1, "peak": -1},
			{"realm": 0, "xp": 1.0, "seed": 0.33, "secl": 0.0, "rank": 1, "peak": -1},
		],
		"world": null,
	}


func _reset() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)
	SaveData.dir = TMP
	for n in [SaveData.SAVE_KEY, SaveData.SAVE_KEY + ".bak1", SaveData.SAVE_KEY + ".bak2"]:
		var p := TMP.path_join(n + ".json")
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
