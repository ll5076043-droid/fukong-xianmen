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
	print("R47_DIAG_ALL_PASS" if fails == 0 else "R47_DIAG_FAIL %d" % fails)
	quit()
