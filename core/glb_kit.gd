class_name GlbKit
extends RefCounted
## R2：部分建筑用现成模型（CC BY 4.0，署名见 models/CREDITS.txt，设置页可看）。
## 载入 GLB 场景，把所有网格按材质合并成一个 ArrayMesh，缩放到占地宽度、底面 y=0、居中、正面朝 +Z。
## 找不到文件时返回 null，调用方退回程序化模型。

const SPECS := {
	"arena": {"path": "res://models/glb/arena_zhuoyi.glb", "w": 3.9, "yaw": 0.0},
	"corridor": {"path": "res://models/glb/corridor_shinesuu.glb", "w": 2.1, "yaw": 90.0},
	# v77：第二批 CC BY 4.0 中式建筑（署名见 models/CREDITS.txt）。g_ 开头的不自动顶替程序化建筑，由调用方按需取用。
	# w 为占地宽（米，缩放到 1 米宽再由调用方放大时写 1.0）；flat 去掉模型自带的大片地面/水面
	"g_palace": {"path": "res://models/glb2/palace.glb", "w": 1.0, "yaw": 0.0},
	"g_tower": {"path": "res://models/glb2/tower.glb", "w": 1.0, "yaw": 0.0},
	"g_city_gate": {"path": "res://models/glb2/city_gate.glb", "w": 1.0, "yaw": 90.0, "flat": true},
	"g_paifang": {"path": "res://models/glb2/paifang.glb", "w": 1.0, "yaw": 0.0},
	"g_courtyard": {"path": "res://models/glb2/courtyard_house.glb", "w": 1.0, "yaw": 0.0},
	"g_house": {"path": "res://models/glb2/house.glb", "w": 1.0, "yaw": 0.0},
	"g_estate": {"path": "res://models/glb2/estate.glb", "w": 1.0, "yaw": 0.0},
	"g_painter": {"path": "res://models/glb2/painter_house.glb", "w": 1.0, "yaw": 0.0},
	"g_store": {"path": "res://models/glb2/scroll_store.glb", "w": 1.0, "yaw": 0.0},
	"g_teahouse": {"path": "res://models/glb2/tea_pavilion.glb", "w": 1.0, "yaw": 0.0, "flat": true},
	# v82：一对石狮（Yu 实物扫描 Lion-dog Komainu，CC BY 4.0）
	"sf_komainu": {"path": "res://models/sf/komainu_pair.glb", "w": 1.0, "yaw": 0.0},
	"g_gatehouse": {"path": "res://models/glb2/bridge.glb", "w": 1.0, "yaw": 0.0, "flat": true},
	# v96：第三批 CC BY 4.0 写实古建筑（Thost 殿宇、andertan 官式殿、Aaron Huo 佛塔；减面后用）
	"g_temple": {"path": "res://models/glb3/temple_thost.glb", "w": 1.0, "yaw": 0.0},
	"g_imperial": {"path": "res://models/glb3/imperial.glb", "w": 1.0, "yaw": 0.0, "flat": true},
	"g_pagoda": {"path": "res://models/glb3/pagoda.glb", "w": 1.0, "yaw": 0.0},
	# v97：法阵类建筑、莲池、石灯（CC BY 4.0，Sketchfab；pond 由睡莲 + 荷花 + Poly Haven 石块拼成）
	"x_crystal": {"path": "res://models/glb4/crystal.glb", "w": 0.85, "yaw": 0.0},
	"x_armillary": {"path": "res://models/glb4/armillary.glb", "w": 0.8, "yaw": 0.0},
	"x_pillar": {"path": "res://models/glb4/dragon_pillar.glb", "w": 0.55, "yaw": 0.0},
	"x_portal": {"path": "res://models/glb4/portal_ring.glb", "w": 1.0, "yaw": 0.0},
	"x_rune": {"path": "res://models/glb4/rune_dais.glb", "w": 1.0, "yaw": 0.0},
	"x_arch": {"path": "res://models/glb4/rock_arch.glb", "w": 1.0, "yaw": 0.0},
	"x_lantern": {"path": "res://models/glb4/stone_lantern.glb", "w": 0.4, "yaw": 0.0},
	"x_pond": {"path": "res://models/glb4/pond.glb", "w": 1.0, "yaw": 0.0},
	# v98：飞升台（符文石盘 + 盘龙石柱 + 晶簇）、护山大阵（符文石盘 + 六面旗）、灵田、牌坊（均 CC BY 4.0，Sketchfab）
	"x_ascend": {"path": "res://models/glb4/ascend.glb", "w": 1.0, "yaw": 0.0},
	"x_shield": {"path": "res://models/glb4/shield_flags.glb", "w": 1.0, "yaw": 0.0},
	"x_field": {"path": "res://models/glb4/field.glb", "w": 1.0, "yaw": 0.0},
	"x_archway": {"path": "res://models/glb4/archway.glb", "w": 1.0, "yaw": 0.0},
}


## 去掉模型自带的大片薄地面（高度不到总尺寸 3%、占地超过一半）
static func _is_ground(mi: MeshInstance3D, xf: Transform3D, total: AABB) -> bool:
	var b: AABB = xf * mi.mesh.get_aabb()
	var big := maxf(total.size.x, total.size.z)
	return b.size.y < big * 0.03 and b.size.x * b.size.z > total.size.x * total.size.z * 0.5

static var _cache: Dictionary = {}
const BAKED_DIR := "res://models/glbkit/"
static var _no_baked := false   # 烘焙工具用：强制从 GLB 现合并


## v78：按前缀找的模型库（不用逐个写 SPECS）
## sh_<种类>_age<N>  Seahill Buildings 中式建筑（CC0，五个时代 = 升级外观）
## vn_<名字>         vinish.dev 中式建筑（CC BY 4.0）
## cz_<名字>         3DAssets.dev《Imperial China Palace and Garden》摆件（CC0）
static func spec_of(kind: String) -> Dictionary:
	if SPECS.has(kind):
		return SPECS[kind]
	if kind.begins_with("sh_"):
		return {"path": "res://models/seahill/chinese_%s.glb" % kind.substr(3), "w": 1.0, "yaw": 0.0}
	if kind.begins_with("cz_"):
		return {"path": "res://models/cn3d/%s.glb" % kind.substr(3), "w": 1.0, "yaw": 0.0}
	if kind.begins_with("vn_"):
		return {"path": "res://models/vinish_cn/%s.glb" % kind.substr(3), "w": 1.0, "yaw": 0.0}
	return {}


static func has(kind: String) -> bool:
	if not _no_baked and ResourceLoader.exists(BAKED_DIR + kind + ".res"):
		return true    # 导出包里只带烘焙好的网格，不带原始 GLB（见 export_presets 排除项）
	var sp := spec_of(kind)
	return not sp.is_empty() and ResourceLoader.exists(String(sp["path"]))


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	var t: Transform3D = xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.visible:
			out.append([mi, t])
	for c in n.get_children():
		_collect(c, t, out)


static func mesh(kind: String) -> ArrayMesh:
	if _cache.has(kind):
		return _cache[kind]
	if not has(kind):
		return null
	# v78：合并后的网格预先烘焙（tools/bake_glbkit.gd），省掉运行时实例化整棵模型场景再合并（城池一次要几十个）
	var baked := BAKED_DIR + kind + ".res"
	if not _no_baked and ResourceLoader.exists(baked):
		var bm: ArrayMesh = load(baked)
		if bm != null:
			_cache[kind] = bm
			return bm
	var spec: Dictionary = spec_of(kind)
	var ps: PackedScene = load(String(spec["path"]))
	if ps == null:
		return null
	var root: Node = ps.instantiate()
	var parts: Array = []
	_collect(root, Transform3D.IDENTITY, parts)
	var rot := Basis(Vector3.UP, deg_to_rad(float(spec["yaw"])))
	if spec.get("flat", false):
		var tb := AABB()
		var f0 := true
		for p in parts:
			var b0: AABB = (p[1] as Transform3D) * (p[0] as MeshInstance3D).mesh.get_aabb()
			tb = b0 if f0 else tb.merge(b0)
			f0 = false
		parts = parts.filter(func(p): return not _is_ground(p[0], p[1], tb))
	# 先求合并后的包围盒
	var box := AABB()
	var first := true
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var b: AABB = Transform3D(rot, Vector3.ZERO) * (p[1] as Transform3D) * mi.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var k: float = float(spec["w"]) / maxf(0.001, maxf(box.size.x, box.size.z))
	var c: Vector3 = box.get_center()
	var fix := Transform3D(Basis().scaled(Vector3.ONE * k), Vector3(-c.x * k, -box.position.y * k, -c.z * k)) * Transform3D(rot, Vector3.ZERO)
	var by_mat: Dictionary = {}
	var order: Array = []
	for p in parts:
		var mi: MeshInstance3D = p[0]
		var xf: Transform3D = fix * (p[1] as Transform3D)
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.get_active_material(s)
			var key: Variant = mat if mat != null else "none"
			if not by_mat.has(key):
				var st := SurfaceTool.new()
				by_mat[key] = st
				order.append(key)
			(by_mat[key] as SurfaceTool).append_from(mi.mesh, s, xf)
	var out := ArrayMesh.new()
	for key in order:
		var st: SurfaceTool = by_mat[key]
		out = st.commit(out)
		if key is Material:
			out.surface_set_material(out.get_surface_count() - 1, key)
	root.free()
	_cache[kind] = out
	return out
