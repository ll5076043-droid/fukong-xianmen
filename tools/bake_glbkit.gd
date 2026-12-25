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
	for k in SV.PROPS:
		for e in SV.PROPS[k]: kinds[e[0]] = true
	for opt in SV.DORM_PROPS:
		for e in opt: kinds[e[0]] = true
	for lv in range(1, 11):
		var g: String = SV.variant_of("hall", lv, 0)
		if g != "": kinds[g] = true
	for a in [Mainland.VILLAGE_SET, Mainland.TEMPLE_SET, Mainland.HOUSE_SET, Mainland.SMALL_SET, Mainland.OUTSKIRT_SET, Mainland.LANDMARK, ["vn_city-gate-tower", "vn_painted-memorial-archway", "g_palace", "g_tower", "g_paifang", "g_store"]]:
		for k in a: kinds[k] = true
	for k in FactionLook.all_kinds(): kinds[k] = true   # v101：八方势力观摩浮岛
	for camp in WorldIsles.STYLE:
		for e in WorldIsles.STYLE[camp]: kinds[e[0]] = true
	var n := 0
	for k in kinds:
		if not GlbKit.has(k):
			print("MISSING ", k)
			continue
		var m := GlbKit.mesh(k)
		if str(k).begins_with("sh_"):
			_remap(m)
		var err := ResourceSaver.save(m, GlbKit.BAKED_DIR + k + ".res", ResourceSaver.FLAG_COMPRESS)
		if err != OK: print("SAVEFAIL ", k, " ", err)
		n += 1
	print("BAKE_GLBKIT_DONE ", n)
	quit()


## Seahill 每个模型都自带一份同样的贴图（1100 张里只有 97 种），改指向 models/seahill_tex 里去重后的那张（按内容 md5）
const TEX_PARAMS := ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "emission_texture", "ao_texture"]
func _remap(m: ArrayMesh) -> void:
	for si in m.get_surface_count():
		var mat := m.surface_get_material(si) as BaseMaterial3D
		if mat == null:
			continue
		mat = mat.duplicate() as BaseMaterial3D
		for prm in TEX_PARAMS:
			var t: Texture2D = mat.get(prm)
			if t == null or not t.resource_path.begins_with("res://models/seahill/"):
				continue
			var h := FileAccess.get_md5(t.resource_path).substr(0, 12)
			var cand := "res://models/seahill_tex/%s.%s" % [h, t.resource_path.get_extension()]
			if ResourceLoader.exists(cand):
				mat.set(prm, load(cand))
			else:
				print("NOTEX ", t.resource_path)
		m.surface_set_material(si, mat)
