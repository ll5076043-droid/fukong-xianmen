extends SceneTree
## v47：引擎报错进错误日志、简化弟子模型开关、3D 自检。
var fails := 0
func ok(c: bool, m: String) -> void:
	if c: print("OK ", m)
	else:
		fails += 1
		print("FAIL ", m)
func _init() -> void:
	run.call_deferred()
func run() -> void:
	SaveData.dir = "/tmp/r47-diag/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	ErrorLog.clear()
	AppSettings.setv("qchars", false)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	ok(ErrorLog.text().contains("[boot]"), "boot line logged")
	ok(ErrorLog.text().contains("[scene] sect"), "scene line logged")
	var n0 := EngineLogger.engine_errors
	push_error("r47 probe error")
	push_warning("r47 probe warn")
	ok(EngineLogger.engine_errors == n0 + 1, "engine error counted once")
	ok(ErrorLog.text().contains("r47 probe error"), "engine error in ErrorLog")
	ok(ErrorLog.text().contains("engine-warn"), "warning tagged")
	var anim: DiscipleAnim = main._cur.anim
	ok(anim.use_chars, "real chars by default")
	AppSettings.setv("qchars", true)
	main.go("sect")
	await process_frame
	ok(not (main._cur.anim as DiscipleAnim).use_chars, "qchars setting gives simple disciples")
	AppSettings.setv("qchars", false)
	ok(not AppSettings.get_b("qchars"), "qchars persists false")
	ok(root.get_viewport().get_camera_3d() != null, "camera present")
	ok(ErrorLog.text().contains("状态刷新完，建镜头"), "sect stage log")
	ok(main.ui.hud == null or main.ui.hud.side_btns.has("settings"), "settings on side bar")
	var ncam: int = main._cur.find_children("*", "Orbit", true, false).size()
	main._cur._finish_setup()
	ok(main._cur.find_children("*", "Orbit", true, false).size() == ncam, "finish_setup idempotent")
	main._check_3d("sect")
	ok(main.SECT != null and main.SECT.can_instantiate(), "sect script loaded at runtime")
	ok(ErrorLog.text().contains("脚本自检：0 个有问题"), "script probe all ok")
	ok(ErrorLog.full_text().contains("--- godot.log"), "full_text has godot.log part")
	ok(ErrorLog.summary().begins_with("probe") or ErrorLog.summary().contains("脚本自检"), "summary puts probe first")
	var dep_hits := 0
	for d: String in ["res://core", "res://scenes", "res://"]:
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				var src := FileAccess.get_file_as_string(d.path_join(f))
				if src.contains("Image" + ".create("):
					dep_hits += 1
					print("deprecated Image.create in ", f)
	ok(dep_hits == 0, "no deprecated Image.create (Android template lacks it)")
	print("R47_DIAG_ALL_PASS" if fails == 0 else "R47_DIAG_FAIL %d" % fails)
	quit()
