extends SceneTree
## 批次 4c 测试：多存档位（文件级，格式与主存档完全一致）+ ShareKit 降级路径。
## 运行：godot --headless --path . --script tests/slot_test.gd

var fails := 0


func _init() -> void:
	print("=== slot_test start ===")
	# 幂等：清理上次运行残留（s5 会重写 slot3 做导入测试，不清则二次运行必炸）
	for n in [2, 3]:
		SaveData.slot_clear(n)
	# ---- 1. 槽键：槽1 就是主存档，key 一字不变（格式兼容） ----
	check(SaveData.slot_key(1) == SaveData.SAVE_KEY, "slot1 == main save key")
	check(SaveData.slot_key(2) == SaveData.SAVE_KEY + "-slot2", "slot2 file name")
	check(SaveData.SLOT_N == 3, "3 slots")

	# ---- 2. 写读往返：槽文件与主存档同格式（parse 全链路通过） ----
	var rt := GameRuntime.new()
	rt.start(2024)
	rt.state["day"] = 66
	rt.save_game()  # 确保主存档（槽1）存在
	var raw := rt.export_game()
	check(SaveData.parse(raw) != null, "export is valid save format")
	check(SaveData.slot_write(2, raw), "slot2 write")
	check(SaveData.slot_read(2) == raw, "slot2 read back identical")
	var parsed: Variant = SaveData.parse(SaveData.slot_read(2))
	check(parsed != null and int(parsed.get("day", 0)) == 66, "slot2 parses as save (day 66)")
	var info := SaveData.slot_info(2)
	check(not info.is_empty() and int(info["day"]) == 66, "slot_info day=66")
	check(int(info["disc"]) == rt.state["disciples"].size(), "slot_info disciples count")
	check(int(info["savedAt"]) > 0, "slot_info savedAt present")

	# ---- 3. 空槽与损坏槽 ----
	check(SaveData.slot_info(3).is_empty(), "empty slot3 -> {}")
	SaveData.slot_write(3, "not json at all")
	var ci := SaveData.slot_info(3)
	check(bool(ci.get("corrupt", false)), "corrupt slot flagged")

	# ---- 4. 删除：槽1 拒绝删（主存档保护），槽2/3 可删 ----
	check(not SaveData.slot_clear(1), "slot1 clear refused")
	check(not SaveData.slot_read(1).is_empty(), "main save intact after clear(1)")
	check(SaveData.slot_clear(2), "slot2 deleted")
	check(SaveData.slot_read(2).is_empty(), "slot2 now empty")
	check(SaveData.slot_info(2).is_empty(), "slot2 info empty")
	check(SaveData.slot_clear(3), "slot3 deleted (corrupt ok)")

	# ---- 5. 跨「存档位」导入：槽 → import_game 全链路 ----
	SaveData.slot_write(3, rt.export_game())
	var rt2 := GameRuntime.new()
	check(rt2.import_game(SaveData.slot_read(3)), "import from slot3")
	check(int(rt2.state["day"]) == 66, "imported day=66")

	# ---- 6. ShareKit 降级（headless 无插件） ----
	var r := ShareKit.share("测试", "{\"v\":4}")
	check(bool(r.get("ok", false)) and str(r.get("how", "")) in ["clipboard", "intent"],
		"share falls back to clipboard (%s)" % str(r.get("how", "")))
	var d := ShareKit.save_downloads("x.json", "y")
	check(not bool(d.get("ok", true)) and str(d.get("err", "")) != "",
		"downloads refused off-android with reason")
	var tmp := "user://slot_test_export.json"
	var fr := ShareKit.save_file(tmp, raw)
	check(bool(fr.get("ok", false)), "save_file ok")
	check(FileAccess.get_file_as_string(tmp) == raw, "save_file content matches")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))

	if fails == 0:
		print("SLOT_TEST_ALL_PASS")
	else:
		print("SLOT_TEST_FAILED count=", fails)
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)
