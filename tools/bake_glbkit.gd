extends SceneTree
## 把 GlbKit 用到的模型（SPECS 里的、宗门轮换、城池、八州岛）合并网格烘焙成 models/glbkit/<名>.res
## 换模型或改 GlbKit 合并逻辑后重跑：godot --headless -s tools/bake_glbkit.gd
func _init() -> void:
	GlbKit._no_baked = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GlbKit.BAKED_DIR))
	var kinds := {}
	for k in GlbKit.SPECS:
		kinds[k] = true
	var SV: GDScript = load("res://scenes/sect.gd")
	for k in SV.VARIANTS:
		for lv in range(1, 11):
			for id in 8:
				var g: String = SV.variant_of(k, lv, id)
				if g != "": kinds[g] = true
	for lv in range(1, 11):
		var g: String = SV.variant_of("hall", lv, 0)
		if g != "": kinds[g] = true
	for a in [Mainland.HOUSE_SET, Mainland.SMALL_SET, Mainland.OUTSKIRT_SET, Mainland.LANDMARK, ["vn_city-gate-tower", "vn_painted-memorial-archway", "g_palace", "g_tower", "g_paifang", "g_store"]]:
		for k in a: kinds[k] = true
	for camp in WorldIsles.STYLE:
		for e in WorldIsles.STYLE[camp]: kinds[e[0]] = true
	var n := 0
	for k in kinds:
		if not GlbKit.has(k):
			print("MISSING ", k)
			continue
		var m := GlbKit.mesh(k)
		var err := ResourceSaver.save(m, GlbKit.BAKED_DIR + k + ".res", ResourceSaver.FLAG_COMPRESS)
		if err != OK: print("SAVEFAIL ", k, " ", err)
		n += 1
	print("BAKE_GLBKIT_DONE ", n)
	quit()
