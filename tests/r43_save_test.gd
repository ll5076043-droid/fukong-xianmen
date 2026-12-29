extends SceneTree
## P0 存档可靠性：godot --headless --path . --script res://tests/r43_save_test.gd
## 首次启动、主档有效、零字节、JSON 损坏、主备全坏、版本迁移 / 更新版本、重置后启动、写盘失败、备份轮换不吞好备份、另存数量上限。
var fails := 0


func ok(name: String, c: bool, info := "") -> void:
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


func _init() -> void:
	call_deferred("run")


func fresh(tag: String) -> void:
	SaveData.dir = "/tmp/r43-save/%s/" % tag
	if DirAccess.dir_exists_absolute(SaveData.dir):
		for f in DirAccess.get_files_at(SaveData.dir):
			DirAccess.remove_absolute(SaveData.dir.path_join(f))
		for d in DirAccess.get_directories_at(SaveData.dir):
			DirAccess.remove_absolute(SaveData.dir.path_join(d))
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	SaveData._last_bak = 0


func put(name: String, text: String) -> void:
	var f := FileAccess.open(SaveData.dir.path_join(name + ".json"), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func game(day: int) -> Dictionary:
	var s := SaveData.new_state()
	s["buildings"].append({"id": 1, "type": "hall", "x": 0, "z": 0, "lvl": 1, "rot": 0})
	s["day"] = day
	return s


func files(pat: String) -> Array:
	return Array(DirAccess.get_files_at(SaveData.dir)).filter(func(n: String) -> bool: return pat in n)


func run() -> void:
	var K := SaveData.SAVE_KEY
	# 1 首次启动：无主档，即使有旧备份也不拿来顶
	fresh("first")
	var r := SaveData.load_game()
	ok("first_launch_new_game", r["state"] == null and r["note"] == "")
	put(K + ".bak1", JSON.stringify(SaveData.serialize(game(9), "t")))
	r = SaveData.load_game()
	ok("missing_main_no_auto_restore", r["state"] == null and r["note"] == "" and r["from"] == "")
	# 2 主档有效
	fresh("valid")
	ok("save_ok", SaveData.save(game(5), "t", true))
	r = SaveData.load_game()
	ok("valid_loads", r["state"] != null and int(r["state"]["day"]) == 5 and r["from"] == "main")
	# 3 零字节主档 + 有效备份
	fresh("zero")
	SaveData.save(game(7), "t", true)
	SaveData.save(game(8), "t", true)     # bak1 = 第 7 天
	put(K, "")
	r = SaveData.load_game()
	ok("zero_byte_uses_backup", r["state"] != null and int(r["state"]["day"]) == 7 and r["from"] == "bak1", str(r["note"]))
	ok("zero_byte_note", str(r["note"]).begins_with("主存档损坏") and str(r["note"]).contains("空文件") and str(r["note"]).contains("备份一"), str(r["note"]))
	ok("zero_byte_original_kept", files(".broken-").size() == 1)
	# 4 JSON 损坏 + bak1 也坏 → bak2
	fresh("json")
	SaveData.save(game(3), "t", true)
	SaveData.save(game(4), "t", true)      # bak1=3
	SaveData.save(game(6), "t", true)      # bak2=3, bak1=4
	put(K, "{broken")
	put(K + ".bak1", "{also broken")
	r = SaveData.load_game()
	ok("json_corrupt_falls_to_bak2", r["state"] != null and int(r["state"]["day"]) == 3 and r["from"] == "bak2", str(r["note"]))
	ok("json_note", str(r["note"]).contains("内容损坏") and str(r["note"]).contains("备份二"), str(r["note"]))
	# 5 主备全坏
	fresh("allbad")
	put(K, "{x")
	put(K + ".bak1", "")
	put(K + ".bak2", "[]")
	r = SaveData.load_game()
	ok("all_bad_new_game_with_note", r["state"] == null and str(r["note"]).contains("没有可用备份"), str(r["note"]))
	ok("all_bad_original_kept", files(".broken-").size() == 1)
	# 6 迁移：v1 主档升到 v4；更新版本的主档不被当成好档、也不被覆盖丢失
	fresh("mig")
	var old := SaveData.serialize(game(2), "t")
	old["v"] = 1
	put(K, JSON.stringify(old))
	r = SaveData.load_game()
	ok("migrate_v1", r["state"] != null and int(r["state"]["day"]) == 2 and r["from"] == "main" and r["note"] == "")
	fresh("newer")
	SaveData.save(game(11), "t", true)
	SaveData.save(game(12), "t", true)
	var nw := SaveData.serialize(game(99), "t")
	nw["v"] = SaveData.SAVE_VER + 1
	put(K, JSON.stringify(nw))
	r = SaveData.load_game()
	ok("newer_version_kept_and_noted", str(r["note"]).contains("更新版本") and files(".broken-").size() == 1, str(r["note"]))
	# 7 重置后启动：读到的是重置后的新局，不回滚到旧备份
	fresh("reset")
	SaveData.save(game(30), "t", true)
	SaveData.save(game(31), "t", true)
	var ns := SaveData.new_state()
	ns["buildings"].append({"id": 1, "type": "hall", "x": 0, "z": 0, "lvl": 1, "rot": 0})
	SaveData.save(ns, "t")
	r = SaveData.load_game()
	ok("reset_then_launch_keeps_new", r["state"] != null and int(r["state"]["day"]) == 1 and r["from"] == "main")
	# 8 写盘失败：返回 false，原主档不动，不留临时文件
	fresh("wfail")
	SaveData.save(game(20), "t", true)
	SaveData.fail_next = true
	ok("write_fail_reports_false", not SaveData._write(K, "x"))
	r = SaveData.load_game()
	ok("write_fail_main_intact", r["state"] != null and int(r["state"]["day"]) == 20)
	# 改名失败（目标被同名目录占住）：返回 false、删临时文件
	DirAccess.make_dir_recursive_absolute(SaveData.dir.path_join("blocked.json"))
	ok("rename_fail_false", not SaveData._write("blocked", "{}"))
	ok("rename_fail_no_tmp", not FileAccess.file_exists(SaveData.dir.path_join("blocked.json.tmp")))
	# 9 坏备份不轮换进 bak2、坏主档不复制进 bak1
	fresh("rot")
	SaveData.save(game(40), "t", true)
	SaveData.save(game(41), "t", true)        # bak1=40
	SaveData.save(game(42), "t", true)        # bak2=40 bak1=41
	put(K + ".bak1", "{bad")
	put(K, "")
	SaveData.save(game(43), "t", true)
	var b2: Variant = SaveData.parse(FileAccess.get_file_as_string(SaveData.dir.path_join(K + ".bak2.json")))
	var b1raw := FileAccess.get_file_as_string(SaveData.dir.path_join(K + ".bak1.json"))
	ok("bad_bak1_not_rotated", b2 != null and int(b2["day"]) == 40)
	ok("bad_main_not_backed_up", b1raw == "{bad")
	# 10 另存的坏档最多留 5 份
	fresh("cap")
	for i in 8:
		put(K, "{x%d" % i)
		SaveData.load_game()
		OS.delay_msec(2)
	ok("broken_capped", files(".broken-").size() == SaveData.BROKEN_KEEP, str(files(".broken-").size()))
	print("R43_SAVE_ALL_PASS" if fails == 0 else "R43_SAVE_FAILS %d" % fails)
	quit(0 if fails == 0 else 1)
