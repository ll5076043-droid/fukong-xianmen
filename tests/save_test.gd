extends SceneTree
## 2a 存档测试：godot --headless --path . --script res://tests/save_test.gd -- <fixtures 目录>

var pass_n := 0
var fail_n := 0


func ok(name: String, cond: bool, info := "") -> void:
	if cond:
		pass_n += 1
		print("PASS ", name)
	else:
		fail_n += 1
		print("FAIL ", name, " ", info)


func fixture(dirp: String, v: int) -> Dictionary:
	var j := JSON.new()
	j.parse(FileAccess.get_file_as_string(dirp.path_join("v%dsave.json" % v)))
	return j.data


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var fx: String = args[0] if args.size() > 0 else "res://tests/fixtures"
	SaveData.dir = "user://save_test"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	for f in DirAccess.get_files_at(SaveData.dir):
		DirAccess.remove_absolute(SaveData.dir.path_join(f))

	# 1 v1..v3 迁移到 v4，数量/等级/天数不丢
	for v in [1, 2, 3]:
		var raw := fixture(fx, v)
		var d: Variant = SaveData.migrate(raw.duplicate(true))
		ok("v%d_migrates_to_v4" % v, d != null and d["v"] == 4 and d["migratedFrom"] == v)
		var S := SaveData.apply(d)
		ok("v%d_lossless" % v, S["buildings"].size() == raw["buildings"].size() and S["disciples"].size() == raw["disciples"].size()
			and S["level"] == raw["level"] and int(S["day"]) == int(raw["day"]), "b=%d d=%d" % [S["buildings"].size(), S["disciples"].size()])
		ok("v%d_res_kept" % v, is_equal_approx(S["res"]["stone"], float(raw["res"]["stone"])))
		ok("v%d_world_kept" % v, (S["_world"] == null) == (raw.get("world") == null))

	# 2 建筑等级恢复（修复旧版 bug），越界钳制到 1..5
	var raw3 := fixture(fx, 3)
	for i in raw3["buildings"].size():
		raw3["buildings"][i]["lvl"] = [3, 9, 0, 5][i % 4]
	var S3 := SaveData.apply(SaveData.migrate(raw3))
	var lv: Array = S3["buildings"].map(func(b): return b["lvl"])
	ok("building_level_restored", lv[0] == 3 and lv[3] == 5, str(lv))
	ok("building_level_clamped", lv[1] == 5 and lv[2] == 1, str(lv))

	# 3 弟子名字与 JS dname 一致
	var dd := SaveData.make_disciple(1.234)
	ok("dname_matches_js", dd["name"] == "高月子", dd["name"])
	ok("disciple_traits_match_js", dd["comp"] == 14 and dd["bone"] == 2)

	# 4 非法存档拒绝
	ok("reject_v0", SaveData.migrate({"v": 0, "buildings": [], "res": {}}) == null)
	ok("reject_v5", SaveData.migrate({"v": 5, "buildings": [], "res": {}}) == null)
	ok("reject_no_res", SaveData.migrate({"v": 3, "buildings": []}) == null)
	ok("reject_garbage", SaveData.parse("{broken") == null)

	# 5 存-读往返，字段名和 three.js 版一致
	var S1 := SaveData.apply(SaveData.migrate(fixture(fx, 3)))
	S1["buildings"][0]["lvl"] = 4
	ok("save_ok", SaveData.save(S1, "0.2.0-test", true))
	var r := SaveData.load_game()
	var S2: Dictionary = r["state"]
	ok("roundtrip_level", S2 != null and S2["buildings"][0]["lvl"] == 4)
	ok("roundtrip_counts", S2["buildings"].size() == S1["buildings"].size() and S2["disciples"].size() == S1["disciples"].size())
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveData.dir.path_join(SaveData.SAVE_KEY + ".json")))
	var keys: Array = saved.keys()
	keys.sort()
	ok("saved_keys_match_js", keys == ["ach", "app", "ascended", "buildings", "day", "disciples", "edict", "evT", "exp", "level", "nextId", "owned", "recipe", "rep", "res", "savedAt", "sc", "stats", "t", "v", "world", "wx", "wxT"], str(keys))
	ok("saved_v4", saved["v"] == 4)

	# 6 主档损坏 → 从备份恢复，原数据另存
	var f := FileAccess.open(SaveData.dir.path_join(SaveData.SAVE_KEY + ".json"), FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	var r2 := SaveData.load_game()
	var broken: Array = Array(DirAccess.get_files_at(SaveData.dir)).filter(func(n: String): return ".broken-" in n)
	ok("corrupt_recovers_from_backup", r2["state"] != null and r2["note"].begins_with("主存档损坏"), r2["note"])
	ok("corrupt_original_kept", broken.size() >= 1)

	# 7 mulberry32 与 JS 逐位一致，期望值由 node 运行 game.js 同一函数得到
	for c in [[1, 0.627073940588, 0.123666538624], [42, 0.601103751920, 0.642511138925], [4294967295, 0.896422614111, 0.396330089075]]:
		var rr := Mulberry32.new(c[0])
		var first := rr.next()
		var last := first
		for i in 999:
			last = rr.next()
		ok("mulberry32_seed_%d" % c[0], absf(first - c[1]) < 1e-11 and absf(last - c[2]) < 1e-11)

	# 8 全部 32 种建筑读写不丢（2a 补漏：原列表只有 21 种）
	var all := ["hall", "field", "wood", "mine", "dorm", "tree", "lamp", "array", "train", "pond", "alchemy",
		"forge", "library", "shield", "pillar", "gate", "market", "beast", "mystic", "tele", "resonance",
		"corridor", "crystal", "shanmen", "bell", "lingguan", "arena", "merit", "chuangong", "law", "ancestor", "cave"]
	ok("btypes_count_32", SaveData.BTYPES.size() == 32 and all.all(func(x): return x in SaveData.BTYPES))
	var raw8 := fixture(fx, 3)
	raw8["buildings"] = []
	for i in all.size():
		raw8["buildings"].append({"id": i + 1, "type": all[i], "x": i, "z": 0, "lvl": 1 + i % 5, "rot": 0})
	var S8 := SaveData.apply(SaveData.migrate(raw8))
	ok("all_types_survive_load", S8["buildings"].size() == 32, str(S8["buildings"].size()))
	SaveData.save(S8, "0.2.1-test", true)
	var S9: Dictionary = SaveData.load_game()["state"]
	var types9: Array = S9["buildings"].map(func(b): return b["type"])
	var lv9: Array = S9["buildings"].map(func(b): return b["lvl"])
	ok("all_types_survive_roundtrip", types9 == all, str(types9.size()))
	ok("all_types_levels_kept", lv9 == range(32).map(func(i): return 1 + i % 5))
	ok("unknown_type_dropped", SaveData.apply(SaveData.migrate({"v": 4, "res": {}, "buildings": [{"type": "nope", "x": 0, "z": 0, "lvl": 1}]}))["buildings"].is_empty())

	print("SUMMARY %d / %d" % [pass_n, pass_n + fail_n])
	quit(0 if fail_n == 0 else 1)
