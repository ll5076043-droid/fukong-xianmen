class_name FactionLook
extends RefCounted
## v101：八方势力各自的建筑与服饰（owner 2026-12-26：每个势力的衣服和建筑要分开设计，要有辨识度）。
## 建筑：每个势力一套互不重复的主殿 / 山门 / 配殿 / 楼塔 / 镇物，屋顶墙柱各有底色；
## 服饰：袍色、滚边、腰带、衣纹、头饰各不相同（头饰挂在头骨上，自建小网格）。
## 序号与 world_data.json 的 FAC 一致：0 天剑宗 1 玄女宫 2 血煞教 3 青丘狐族 4 万妖山 5 大周王朝 6 万宝商会 7 散修联盟

## 建筑：main 主殿, gate 山门, side 左右配殿, tower 前方一对楼塔, wing 后方一对偏殿, feature 广场中央镇物；数字为占地宽（米）
## roof / wall / wood：旧的乘色（不再用）；dye_*：屋顶 / 墙 / 柱去色后染成的颜色（core/faction_tint.gdshader）
const LOOKS := [
	{"name": "天剑宗", "theme": 3, "main": ["g_temple", 22.0], "gate": ["vn_painted-memorial-archway", 12.0], "side": ["sh_academy_age4", 11.0],
		"tower": ["g_pagoda", 7.0], "wing": ["sh_archery_range_age4", 10.0], "feature": ["arena", 9.0], "deco": "x_pillar",
		"roof": Color(0.70, 0.84, 1.05), "wall": Color(1.0, 1.0, 1.02), "wood": Color(0.90, 0.92, 0.96),
		"dye_roof": Color(0.30, 0.42, 0.58), "dye_wall": Color(0.92, 0.93, 0.95), "dye_wood": Color(0.75, 0.78, 0.82),
		"robe": [Color(0.93, 0.95, 0.97), Color(0.30, 0.56, 0.86), Color(0.24, 0.40, 0.70)], "pat": 1, "hat": "jian", "sword": true, "belt": 1},
	{"name": "玄女宫", "theme": 5, "main": ["vn_palace-hall", 20.0], "gate": ["vn_moon-gate-garden-wall", 12.0], "side": ["vn_water-town-house", 11.0],
		"tower": ["vn_hexagonal-garden-pavilion", 7.0], "wing": ["g_teahouse", 11.0], "feature": ["x_pond", 9.0], "deco": "x_lantern",
		"roof": Color(1.08, 0.80, 0.90), "wall": Color(1.04, 0.96, 0.98), "wood": Color(1.05, 0.82, 0.86),
		"dye_roof": Color(0.80, 0.45, 0.58), "dye_wall": Color(0.97, 0.92, 0.94), "dye_wood": Color(0.85, 0.55, 0.62),
		"robe": [Color(0.97, 0.86, 0.92), Color(0.86, 0.42, 0.62), Color(0.70, 0.30, 0.50)], "pat": 1, "hat": "xuannv", "sword": false, "belt": 1, "female": true},
	{"name": "血煞教", "theme": 2, "main": ["sh_barracks_age5", 20.0], "gate": ["sh_wall_gate_age4", 10.0], "side": ["sh_siege_workshop_age4", 11.0],
		"tower": ["sh_watch_tower_age4", 6.0], "wing": ["sh_barracks_age3", 10.0], "feature": ["x_rune", 9.0], "deco": "cz_ceremonial_banner_pole",
		"roof": Color(0.42, 0.30, 0.32), "wall": Color(0.70, 0.52, 0.50), "wood": Color(0.70, 0.24, 0.22),
		"dye_roof": Color(0.12, 0.09, 0.10), "dye_wall": Color(0.42, 0.22, 0.20), "dye_wood": Color(0.62, 0.10, 0.08),
		"robe": [Color(0.14, 0.11, 0.12), Color(0.78, 0.14, 0.12), Color(0.55, 0.08, 0.08)], "pat": 2, "hat": "xuesha", "sword": true, "belt": 0},
	{"name": "青丘狐族", "theme": 7, "main": ["vn_round-earthen-ring-house", 20.0], "gate": ["x_portal", 10.0], "side": ["vn_stilt-house", 10.0],
		"tower": ["g_painter", 8.0], "wing": ["vn_stilt-house", 9.0], "feature": ["x_crystal", 6.0], "deco": "cz_standing_garden_lantern",
		"roof": Color(1.12, 0.84, 0.60), "wall": Color(1.06, 0.92, 0.78), "wood": Color(1.10, 0.76, 0.56),
		"dye_roof": Color(0.88, 0.48, 0.20), "dye_wall": Color(0.95, 0.86, 0.70), "dye_wood": Color(0.75, 0.40, 0.20),
		"robe": [Color(0.98, 0.72, 0.40), Color(0.98, 0.95, 0.90), Color(0.70, 0.30, 0.18)], "pat": 3, "hat": "fox", "sword": false, "belt": 2},
	{"name": "万妖山", "theme": 1, "main": ["vn_loess-cave-dwelling", 22.0], "gate": ["x_arch", 14.0], "side": ["sh_stable_age4", 11.0],
		"tower": ["sh_lumber_camp_age2", 9.0], "wing": ["sh_mining_camp_age4", 10.0], "feature": ["x_ascend", 8.0], "deco": "cz_scholars_stone",
		"roof": Color(0.80, 0.92, 0.70), "wall": Color(0.92, 0.88, 0.76), "wood": Color(0.78, 0.70, 0.56),
		"dye_roof": Color(0.30, 0.42, 0.22), "dye_wall": Color(0.62, 0.52, 0.38), "dye_wood": Color(0.40, 0.28, 0.18),
		"robe": [Color(0.42, 0.52, 0.28), Color(0.56, 0.40, 0.22), Color(0.30, 0.24, 0.14)], "pat": 2, "hat": "yao", "sword": false, "belt": 2},
	{"name": "大周王朝", "theme": 0, "main": ["g_imperial", 24.0], "gate": ["g_city_gate", 16.0], "side": ["g_palace", 12.0],
		"tower": ["vn_drum-tower", 8.0], "wing": ["sh_town_center_age2", 11.0], "feature": ["x_armillary", 6.0], "deco": "sf_komainu",
		"roof": Color(1.15, 0.98, 0.58), "wall": Color(1.04, 0.90, 0.80), "wood": Color(1.05, 0.70, 0.62),
		"dye_roof": Color(0.95, 0.72, 0.20), "dye_wall": Color(0.72, 0.20, 0.14), "dye_wood": Color(0.70, 0.15, 0.10),
		"robe": [Color(0.86, 0.70, 0.30), Color(0.62, 0.16, 0.12), Color(0.45, 0.12, 0.10)], "pat": 3, "hat": "zhou", "sword": false, "belt": 1},
	{"name": "万宝商会", "theme": 6, "main": ["g_estate", 20.0], "gate": ["g_gatehouse", 12.0], "side": ["g_store", 11.0],
		"tower": ["vn_chinese-teahouse", 9.0], "wing": ["sh_market_age5", 11.0], "feature": ["cz_bronze_tripod_cauldron", 4.0], "deco": "cz_pennant_pair_on_poles",
		"roof": Color(0.88, 0.76, 1.08), "wall": Color(1.02, 0.96, 0.88), "wood": Color(0.86, 0.66, 0.92),
		"dye_roof": Color(0.46, 0.30, 0.62), "dye_wall": Color(0.95, 0.90, 0.80), "dye_wood": Color(0.80, 0.62, 0.25),
		"robe": [Color(0.50, 0.34, 0.66), Color(0.90, 0.72, 0.32), Color(0.30, 0.20, 0.40)], "pat": 1, "hat": "shang", "sword": false, "belt": 2},
	{"name": "散修联盟", "theme": 4, "main": ["g_courtyard", 18.0], "gate": ["g_paifang", 11.0], "side": ["g_house", 10.0],
		"tower": ["sh_mill_age2", 8.0], "wing": ["sh_farm_age3", 11.0], "feature": ["cz_courtyard_well", 3.0], "deco": "cz_bamboo_clump",
		"roof": Color(0.92, 0.90, 0.82), "wall": Color(0.96, 0.92, 0.84), "wood": Color(0.84, 0.76, 0.64),
		"dye_roof": Color(0.50, 0.44, 0.36), "dye_wall": Color(0.85, 0.80, 0.70), "dye_wood": Color(0.55, 0.45, 0.32),
		"robe": [Color(0.60, 0.66, 0.60), Color(0.42, 0.38, 0.30), Color(0.36, 0.42, 0.34)], "pat": 0, "hat": "san", "sword": true, "belt": 2},
]


static func of(fac: int) -> Dictionary:
	return LOOKS[clampi(fac, 0, LOOKS.size() - 1)]


## 一个势力用到的全部建筑模型名（烘焙与测试用）
static func kinds(fac: int) -> Array:
	var L := of(fac)
	var out: Array = []
	for k in ["main", "gate", "side", "tower", "wing", "feature"]:
		out.append(str(L[k][0]))
	out.append(str(L["deco"]))
	return out


static func all_kinds() -> Array:
	var out: Array = []
	for f in LOOKS.size():
		for k in kinds(f):
			if not k in out:
				out.append(k)
	return out


## 按材质名（屋顶 / 墙 / 柱）给建筑染上势力底色；材质复制一份（按势力缓存），不改共享网格
static var _tinted: Dictionary = {}
static var _tsh: Shader


## 材质名 → 0 屋顶 / 1 墙石 / 2 木作；地面铺装、水、植物、金饰不染
static func part_of(mat_name: String) -> int:
	var n := mat_name.to_lower()
	for w in ["paving", "water", "leaf", "lily", "gold", "glass", "paper", "lantern", "fire", "path"]:
		if n.contains(w):
			return -1
	if n.contains("roof") or n.contains("ridge") or n.contains("tile"):
		return 0
	for w in ["plaster", "wall", "brick", "stone", "earth", "loess", "gable", "marble"]:
		if n.contains(w):
			return 1
	for w in ["pillar", "beam", "wood", "door", "lattice", "rafter", "trim"]:
		if n.contains(w):
			return 2
	if n.begins_with("red"):
		return 2
	return -1


static func _tint_shader() -> Shader:
	if _tsh == null:
		_tsh = load("res://core/faction_tint.gdshader") as Shader
	return _tsh


static func tinted_mesh(kind: String, fac: int) -> Mesh:
	var key := "%s|%d" % [kind, fac]
	if _tinted.has(key):
		return _tinted[key]
	var src: ArrayMesh = GlbKit.mesh(kind)
	if src == null:
		return null
	var L := of(fac)
	var m := src.duplicate() as ArrayMesh
	for si in m.get_surface_count():
		var mat := m.surface_get_material(si) as BaseMaterial3D
		if mat == null:
			continue
		var part := part_of(str(mat.resource_name))
		if part < 0:
			continue
		var c: Color = [L["dye_roof"], L["dye_wall"], L["dye_wood"]][part] if L.has("dye_roof") else [L["roof"], L["wall"], L["wood"]][part]
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var sm := ShaderMaterial.new()
		sm.shader = _tint_shader()
		sm.set_shader_parameter("albedo_tex", mat.albedo_texture)
		sm.set_shader_parameter("has_tex", mat.albedo_texture != null)
		sm.set_shader_parameter("base_col", mat.albedo_color)
		sm.set_shader_parameter("tint", c)
		sm.set_shader_parameter("amount", [0.95, 0.55, 0.65][part])
		sm.set_shader_parameter("normal_tex", mat.normal_texture)
		sm.set_shader_parameter("has_normal", mat.normal_enabled and mat.normal_texture != null)
		sm.set_shader_parameter("rough", mat.roughness)
		sm.set_shader_parameter("uv_scale", mat.uv1_scale)
		m.surface_set_material(si, sm)
	_tinted[key] = m
	return m


## 给角色穿上势力服饰（袍色 + 头饰）；key 只决定发色与身高之类的细节
static func dress(ch: Node3D, fac: int, key: float, g: int) -> void:
	var L := of(fac)
	var col: Array = L["robe"]
	for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
		var gi := mi as GeometryInstance3D
		gi.set_instance_shader_parameter("robe_col", col[0])
		gi.set_instance_shader_parameter("trim_col", col[1])
		gi.set_instance_shader_parameter("sash_col", col[2])
		gi.set_instance_shader_parameter("pattern", float(L["pat"]))
	CharDress.set_hair_tint(ch, CharDress.HAIR_TINTS[CharDress.hair_tint_of(key)])
	CharDress.accessorize(ch, g, 0, bool(L["sword"]), int(L["belt"]), col[1])
	var sk := ch.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if sk != null:
		CharDress._attach(sk, "Head", "Dress_Hat", hat_mesh(str(L["hat"]), g))
	ch.set_meta("fac", fac)


## 头饰（头骨空间：头顶约 y 0.215，前额 +z）
static func hat_mesh(hat: String, g: int) -> Mesh:
	return CharDress._cached("fhat_%s_%d" % [hat, g], func(st: SurfaceTool) -> void:
		var top := Vector3(0, 0.215, -0.03)
		match hat:
			"jian":    # 天剑宗：银冠 + 横簪
				CharDress.crown(st, top + Vector3(0, -0.012, 0), 0.046, 0.044, CharDress.SILVER)
				CharDress.hairpin(st, top + Vector3(0, 0.012, 0), 0.09, CharDress.SILVER)
			"xuannv":  # 玄女宫：花钿 + 粉发带垂后
				CharDress.flower(st, top + Vector3(0.05, -0.01, 0.05), 0.018, Color(0.98, 0.62, 0.78))
				CharDress.flower(st, top + Vector3(-0.05, -0.01, 0.05), 0.014, Color(0.98, 0.80, 0.88))
				CharDress.ribbons(st, Vector3(0, 0.17, -0.10), Color(0.92, 0.50, 0.70), 0.36)
			"xuesha":  # 血煞教：黑额带 + 血色额珠 + 两片竖起的黑羽冠
				CharDress.band(st, Vector3(0, 0.15, -0.01), 0.098, 0.03, Color(0.10, 0.08, 0.08))
				CharDress.bead(st, Vector3(0, 0.15, 0.092), 0.014, Color(0.85, 0.10, 0.08))
				for sx in [-1.0, 1.0]:
					cone(st, top + Vector3(sx * 0.035, -0.01, -0.01), top + Vector3(sx * 0.07, 0.12, -0.04), 0.018, Color(0.12, 0.06, 0.07))
			"fox":     # 青丘狐族：一对狐耳（橘色，耳尖白）
				for sx in [-1.0, 1.0]:
					var base := top + Vector3(sx * 0.065, -0.02, 0.0)
					cone(st, base, base + Vector3(sx * 0.035, 0.11, -0.01), 0.032, Color(0.95, 0.55, 0.22))
					cone(st, base + Vector3(sx * 0.024, 0.075, -0.006), base + Vector3(sx * 0.035, 0.112, -0.01), 0.012, Color(0.98, 0.96, 0.92))
			"yao":     # 万妖山：一对弯角（骨色）+ 兽骨额带
				CharDress.band(st, Vector3(0, 0.16, -0.01), 0.096, 0.02, Color(0.42, 0.30, 0.18))
				for sx in [-1.0, 1.0]:
					var b := top + Vector3(sx * 0.06, -0.03, 0.02)
					var m := b + Vector3(sx * 0.07, 0.06, -0.02)
					cone(st, b, m, 0.024, Color(0.86, 0.80, 0.66), 0.55)
					cone(st, m, m + Vector3(sx * 0.02, 0.07, -0.05), 0.013, Color(0.80, 0.74, 0.60))
			"zhou":    # 大周王朝：乌纱官帽（帽身 + 两侧展角）
				CharDress.ellipsoid(st, top + Vector3(0, 0.0, 0), Vector3(0.10, 0.065, 0.11), Color(0.10, 0.09, 0.08), 12, 6)
				CharDress.box_along(st, top + Vector3(0, 0.05, -0.06), Vector3.UP, Vector3.RIGHT, 0.06, 0.12, 0.06, Color(0.10, 0.09, 0.08))
				for sx in [-1.0, 1.0]:
					CharDress.box_along(st, top + Vector3(sx * 0.08, 0.02, -0.06), Vector3(sx, 0, 0), Vector3(0, 1, 0), 0.20, 0.035, 0.008, Color(0.12, 0.10, 0.09))
				CharDress.bead(st, top + Vector3(0, 0.03, 0.11), 0.012, CharDress.GOLD)
			"shang":   # 万宝商会：紫色瓜皮小帽 + 金顶珠
				CharDress.ellipsoid(st, top + Vector3(0, -0.01, 0.0), Vector3(0.105, 0.06, 0.112), Color(0.42, 0.26, 0.56), 12, 6)
				CharDress.bead(st, top + Vector3(0, 0.05, 0.0), 0.016, CharDress.GOLD)
			"san":     # 散修联盟：竹斗笠
				cone(st, top + Vector3(0, -0.02, 0), top + Vector3(0, 0.12, 0), 0.26, Color(0.78, 0.66, 0.42))
	)


## 圆锥（a 底心 → b 尖），r 底半径；bend 用不上，留给弯角
static func cone(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, _bend := 0.0) -> void:
	var cc := Color(col.r, col.g, col.b, 0.0)
	var d := (b - a).normalized()
	var side := d.cross(Vector3.FORWARD if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	var up := d.cross(side).normalized()
	const SEG := 10
	for j in SEG:
		var t0 := TAU * float(j) / SEG
		var t1 := TAU * float(j + 1) / SEG
		var p0 := a + (side * cos(t0) + up * sin(t0)) * r
		var p1 := a + (side * cos(t1) + up * sin(t1)) * r
		for p in [p0, p1, b, p1, p0, a]:
			CharDress._v(st, p, Vector2.ZERO, cc)
