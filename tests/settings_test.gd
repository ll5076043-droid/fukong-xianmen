extends SceneTree
## 批次 4d 测试：独立设置文件（钳制/损坏兜底/与存档零关联）+ 错误环形日志 + 导入失败挂钩。
## 运行：godot --headless --path . --script tests/settings_test.gd

var fails := 0


func _init() -> void:
	print("=== settings_test start ===")
	# 清掉上一次运行遗留的设置文件，从干净默认值开始
	if FileAccess.file_exists(AppSettings.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AppSettings.PATH))
	AppSettings._loaded = false

	# ---- 1. 默认值 ----
	AppSettings.load_settings()
	check(absf(AppSettings.get_f("volume") - 0.8) < 0.001, "default volume 0.8")
	check(AppSettings.get_s("quality") == "medium", "default quality medium")
	check(AppSettings.get_b("vibrate"), "default vibrate on")
	check(absf(AppSettings.get_f("font_scale") - 1.0) < 0.001, "default font 1.0")
	check(not AppSettings.get_b("colorblind"), "default colorblind off")

	# ---- 2. 写入 + 钳制 ----
	AppSettings.setv("volume", 0.35)
	AppSettings.setv("quality", "high")
	AppSettings.setv("vibrate", false)
	AppSettings.setv("font_scale", 1.2)
	AppSettings.setv("colorblind", true)
	AppSettings.setv("volume", 5.0)        # 越界 → 1.0
	AppSettings.setv("font_scale", 99.0)   # 越界 → 1.3
	AppSettings.setv("quality", "bogus")   # 非法值 → medium
	check(absf(AppSettings.get_f("volume") - 1.0) < 0.001, "volume clamped to 1.0")
	check(absf(AppSettings.get_f("font_scale") - 1.3) < 0.001, "font clamped to 1.3")
	check(AppSettings.get_s("quality") == "medium", "quality fallback medium")
	check(AppSettings.get_s("quality") != "high", "bogus quality did not stick")

	# ---- 3. 落盘重读 ----
	AppSettings.setv("volume", 0.35)
	AppSettings.setv("quality", "high")
	AppSettings.setv("font_scale", 1.2)
	AppSettings.setv("vibrate", false)
	AppSettings.setv("colorblind", true)
	check(FileAccess.file_exists(AppSettings.PATH), "settings file created")
	AppSettings._loaded = false
	AppSettings.load_settings()
	check(absf(AppSettings.get_f("volume") - 0.35) < 0.001, "volume persisted")
	check(AppSettings.get_s("quality") == "high", "quality persisted")
	check(absf(AppSettings.get_f("font_scale") - 1.2) < 0.001, "font persisted")
	check(not AppSettings.get_b("vibrate"), "vibrate persisted")
	check(AppSettings.get_b("colorblind"), "colorblind persisted")

	# ---- 4. 损坏设置文件 → 回退默认，不崩 ----
	var f := FileAccess.open(AppSettings.PATH, FileAccess.WRITE)
	f.store_string("{not json!!")
	f.close()
	AppSettings._loaded = false
	AppSettings.load_settings()
	check(absf(AppSettings.get_f("volume") - 0.8) < 0.001, "corrupt file -> defaults")
	AppSettings.setv("volume", 0.5)
	AppSettings._loaded = false
	AppSettings.load_settings()
	check(absf(AppSettings.get_f("volume") - 0.5) < 0.001, "recovered after corrupt")

	# ---- 5. 与存档零关联：存档 JSON 不含任何设置键；SAVE_KEY 不变 ----
	check(SaveData.SAVE_KEY == "xianxia-floating-sect-v1", "SAVE_KEY untouched")
	var rt := GameRuntime.new()
	rt.start(2024)
	var parsed: Variant = SaveData.parse(rt.export_game())
	check(parsed != null, "save parses")
	if parsed is Dictionary:
		for k in ["volume", "quality", "vibrate", "font_scale", "colorblind"]:
			check(not parsed.has(k), "save has no settings key: %s" % k)

	# ---- 6. 错误环形日志 ----
	ErrorLog.clear()
	check(ErrorLog.size() == 0, "cleared")
	for i in 210:
		ErrorLog.push("t", "m%d" % i)
	check(ErrorLog.size() == ErrorLog.CAP, "ring capped at %d (got %d)" % [ErrorLog.CAP, ErrorLog.size()])
	var txt := ErrorLog.text()
	check("] [t] m209" in txt, "newest kept")
	check(not ("] [t] m0" in txt), "oldest dropped from ring")
	var t2 := ErrorLog.tail(2).split("\n")
	check(t2.size() == 2 and t2[0].ends_with("m208") and t2[1].ends_with("m209"), "tail(2) order")
	ErrorLog.clear()
	check(ErrorLog.size() == 0 and ErrorLog.text() == "", "clear empties")

	# ---- 7. 挂钩：导入失败进日志 ----
	var before := ErrorLog.size()
	check(not rt.import_game("definitely not json"), "bad import rejected")
	check(ErrorLog.size() > before, "import failure logged")
	check(rt.state is Dictionary and rt.state.size() > 0, "state intact after bad import")

	if fails == 0:
		print("SETTINGS_TEST_ALL_PASS")
	else:
		print("SETTINGS_TEST_FAILED count=", fails)
	AudioKit.quit_tree(self, 0 if fails == 0 else 1)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)
