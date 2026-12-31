class_name SectThemeScape
extends Node3D
## 重制 M3 主题试点（owner 2026-12-31 "继续"）：先做两套显著不同的岛屿主题，只加美术，不改 ID、存档、峰名和加成。
## 丹霞（地貌 2）：崖肩红岩阶地（层叠砂岩台）+ 枫林（红叶枫）；玄冰（地貌 3，原"霜雪"）：崖口冰棱 + 岛上细雪。
## 每种景物一批：阶地、冰棱各一个网格一个材质；枫树一批 MultiMesh；细雪每岛一个小粒子。

const T_DANXIA := 2
const T_ICE := 3

var counts: Dictionary = {}   # 测试用：mesa / maple / icicle / snowfx
static var _maple_cache: ArrayMesh = null
static var _mesa_mat: StandardMaterial3D = null
static var _ice_mat: StandardMaterial3D = null


## rims / cens：{岛序号: 外沿点 / 岛心}。low 为流畅档（不放细雪粒子）
func setup(rims: Dictionary, cens: Dictionary, low := false) -> void:
	var mesa_st := SurfaceTool.new()
	mesa_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ice_st := SurfaceTool.new()
	ice_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_mesa := 0
	var n_ice := 0
	var maple_x: Array = []
	var mesa_x: Array = []   # [变体号, Transform3D]
	for i in rims:
		var th := SectSim.isle_theme(int(i))
		if th != T_DANXIA and th != T_ICE:
			continue
		var rim: PackedVector3Array = rims[i]
		var c: Vector3 = cens[i]
		if rim.size() < 8:
			continue
		if th == T_DANXIA:
			# 阶地：外沿每隔一段一座层叠砂岩台；台与台之间种枫
			var step := maxi(3, rim.size() / 7)
			var j0 := int(IslandGen.h2(float(i), 5.0, 7.0) * float(step))
			for j in range(j0, rim.size(), step):
				var p: Vector3 = rim[j]
				var out := Vector3(p.x - c.x, 0, p.z - c.z).normalized()
				var h := IslandGen.h2(float(j), float(i), 21.0)
				_mesa_layers(mesa_x, p + out * 0.9 + Vector3.DOWN * 1.3, 1.5 + h * 0.9, 4 + int(h * 2.5), float(j) + float(i) * 13.0)
				n_mesa += 1
				var mj := (j + step / 2) % rim.size()
				var mp: Vector3 = rim[mj]
				var mo := Vector3(mp.x - c.x, 0, mp.z - c.z).normalized()
				var yaw := IslandGen.h2(float(mj), float(i), 22.0) * TAU
				var sz := 0.55 + IslandGen.h2(float(i), float(mj), 23.0) * 0.25
				maple_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sz), mp + mo * 0.3 + Vector3.DOWN * 0.15))
		else:
			# 冰棱：沿崖口成簇倒挂，每簇 3~5 根
			var step2 := maxi(1, rim.size() / 34)
			for j in range(0, rim.size(), step2):
				var p: Vector3 = rim[j]
				var out := Vector3(p.x - c.x, 0, p.z - c.z).normalized()
				var side := out.cross(Vector3.UP)
				var nk := 3 + int(IslandGen.h2(float(j), float(i), 31.0) * 3.0)
				for k in nk:
					var hk := IslandGen.h2(float(j), float(k), 32.0 + float(i))
					var q := p + out * (0.7 + hk * 0.25) + side * ((float(k) - nk * 0.5) * 0.4 + (hk - 0.5) * 0.15) + Vector3.DOWN * 0.3
					_icicle(ice_st, q, 0.1 + hk * 0.1, 0.8 + hk * hk * 2.6, hk)
					n_ice += 1
			if not low:
				add_child(_snowfall(c + Vector3(0, 6.0, 0), rim, c))
				counts["snowfx"] = int(counts.get("snowfx", 0)) + 1
	if n_mesa > 0:
		var rv := red_rocks()
		if rv.is_empty():
			for e in mesa_x:
				var xf: Transform3D = e[1]
				_mesa(mesa_st, xf.origin, xf.basis.x.length() * 0.5, 1, float(e[0]))
			var mi := MeshInstance3D.new()
			mi.name = "DanxiaMesas"
			mi.mesh = mesa_st.commit()
			mi.material_override = mesa_material()
			add_child(mi)
		else:
			var per: Array = []
			for k in rv.size():
				per.append([])
			for e in mesa_x:
				(per[int(e[0]) % rv.size()] as Array).append(e[1])
			for k in rv.size():
				var xs: Array = per[k]
				if xs.is_empty():
					continue
				var mm2 := MultiMesh.new()
				mm2.transform_format = MultiMesh.TRANSFORM_3D
				mm2.mesh = rv[k][0]
				mm2.instance_count = xs.size()
				for q in xs.size():
					mm2.set_instance_transform(q, xs[q])
				var mmr := MultiMeshInstance3D.new()
				mmr.name = "DanxiaMesas" if k == 0 else "DanxiaMesas%d" % k
				mmr.multimesh = mm2
				mmr.material_override = rv[k][1]
				add_child(mmr)
		counts["mesa"] = n_mesa
		counts["mesa_layer"] = mesa_x.size()
	if n_ice > 0:
		ice_st.generate_normals()
		var im := MeshInstance3D.new()
		im.name = "Icicles"
		im.mesh = ice_st.commit()
		im.material_override = ice_material()
		im.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(im)
		counts["icicle"] = n_ice
	if not maple_x.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = maple_mesh()
		mm.instance_count = maple_x.size()
		for k in maple_x.size():
			mm.set_instance_transform(k, maple_x[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Maples"
		mmi.multimesh = mm
		add_child(mmi)
		counts["maple"] = maple_x.size()


## 红岩阶地一座：n 层压扁的实拍岩石由下往上收窄错位叠起，读作层叠砂岩台
static func _mesa_layers(out: Array, base: Vector3, r: float, n: int, seed: float) -> void:
	var y := base.y
	for li in n:
		var rr := r * (1.0 - float(li) * 0.13)
		var hh := 0.5 + IslandGen.h2(seed, float(li), 3.0) * 0.4
		var off := Vector3((IslandGen.h2(seed, float(li), 4.0) - 0.5) * 0.3 * r, 0, (IslandGen.h2(seed, float(li), 5.0) - 0.5) * 0.3 * r)
		var yaw := IslandGen.h2(seed, float(li), 7.0) * TAU
		# 单位岩石宽 1 米、高约 0.6~0.9 米：横向放大到台径，纵向压到层高
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(rr * 2.0, hh * 1.4, rr * 2.0))
		out.append([int(seed) + li, Transform3D(b, Vector3(base.x, y, base.z) + off)])
		y += hh * 0.85


static var _red_rocks: Array = []


## 丹霞岩：实拍岩石换赭红底色（只取无苔的两块），[网格, 材质]
static func red_rocks() -> Array:
	if not _red_rocks.is_empty():
		return _red_rocks
	var rv := Flora.rock_variants()
	var pick: Array = []
	if rv.size() >= 2:
		pick = [rv[rv.size() - 1], rv[rv.size() - 2]]
	for m in pick:
		var mesh: Mesh = m
		var src := mesh.surface_get_material(0)
		var mat: StandardMaterial3D
		if src is StandardMaterial3D:
			mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
		else:
			mat = StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.52, 0.36)
		mat.roughness = 0.95
		_red_rocks.append([mesh, mat])
	return _red_rocks


## 层叠砂岩台（无岩石素材时兜底）：n 层由下往上收窄的不规则八边台，层间颜色红 / 赭交替，台顶稍平
static func _mesa(st: SurfaceTool, base: Vector3, r: float, n: int, seed: float) -> void:
	const SIDES := 9
	var y := base.y
	var cols := [Color(0.66, 0.30, 0.20), Color(0.78, 0.46, 0.28), Color(0.58, 0.26, 0.19), Color(0.82, 0.56, 0.36)]
	for li in n:
		var rr := r * (1.0 - float(li) * 0.14)
		var hh := 0.55 + IslandGen.h2(seed, float(li), 3.0) * 0.5
		var off := Vector3((IslandGen.h2(seed, float(li), 4.0) - 0.5) * 0.25 * r, 0, (IslandGen.h2(seed, float(li), 5.0) - 0.5) * 0.25 * r)
		var ring_b: Array = []
		var ring_t: Array = []
		for s in SIDES:
			var a := TAU * float(s) / SIDES + seed
			var jr := rr * (0.8 + IslandGen.h2(seed + float(li), float(s), 6.0) * 0.35)
			var d := Vector3(cos(a), 0, sin(a))
			ring_b.append(Vector3(base.x, y, base.z) + off + d * jr * 1.04)
			ring_t.append(Vector3(base.x, y + hh, base.z) + off + d * jr * 0.94)
		var cs: Color = cols[(li + int(seed)) % cols.size()]
		for s in SIDES:
			var s2 := (s + 1) % SIDES
			var a0: Vector3 = ring_b[s]
			var a1: Vector3 = ring_b[s2]
			var b1: Vector3 = ring_t[s2]
			var b0: Vector3 = ring_t[s]
			var nrm := ((a0 + a1) * 0.5 - Vector3(base.x, y, base.z) - off).normalized()
			# 侧面下深上浅，读出岩层
			for v in [[a0, cs.darkened(0.2)], [a1, cs.darkened(0.2)], [b1, cs], [a0, cs.darkened(0.2)], [b1, cs], [b0, cs]]:
				st.set_color(v[1])
				st.set_normal(nrm)
				st.add_vertex(v[0])
		var top_c := Vector3(base.x, y + hh, base.z) + off
		var tc: Color = cs.lerp(Color(0.86, 0.66, 0.46), 0.35)
		for s in SIDES:
			var s2 := (s + 1) % SIDES
			for v in [top_c, ring_t[s2], ring_t[s]]:
				st.set_color(tc)
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		y += hh * 0.92


## 一根冰棱：六棱锥，根部略粗
static func _icicle(st: SurfaceTool, top: Vector3, r: float, length: float, h: float) -> void:
	const S := 6
	var tip := top + Vector3((h - 0.5) * 0.05, -length, 0)
	var col := Color(0.82, 0.92, 1.0).lerp(Color(0.62, 0.80, 0.96), h)
	for s in S:
		var a0 := TAU * float(s) / S + h * 3.0
		var a1 := TAU * float(s + 1) / S + h * 3.0
		var p0 := top + Vector3(cos(a0), 0, sin(a0)) * r
		var p1 := top + Vector3(cos(a1), 0, sin(a1)) * r
		for v in [p0, p1, tip]:
			st.set_color(col)
			st.add_vertex(v)
		for v in [top, p1, p0]:
			st.set_color(col)
			st.add_vertex(v)


## 岛上细雪：只罩这座岛（不全屏），数量少、慢落
static func _snowfall(at: Vector3, rim: PackedVector3Array, c: Vector3) -> CPUParticles3D:
	var rmax := 4.0
	for p in rim:
		rmax = maxf(rmax, Vector2(p.x - c.x, p.z - c.z).length())
	var pt := CPUParticles3D.new()
	pt.name = "IsleSnow"
	pt.position = at
	pt.amount = 320
	pt.lifetime = 7.0
	pt.preprocess = 7.0
	pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	pt.emission_box_extents = Vector3(rmax * 0.8, 0.5, rmax * 0.8)
	pt.direction = Vector3(0.15, -1, 0.05)
	pt.spread = 12.0
	pt.gravity = Vector3(0, -0.35, 0)
	pt.initial_velocity_min = 0.6
	pt.initial_velocity_max = 1.0
	pt.scale_amount_min = 0.6
	pt.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.85)
	m.albedo_texture = _dot_tex()
	q.material = m
	pt.mesh = q
	pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pt.visibility_aabb = AABB(Vector3(-rmax, -12, -rmax), Vector3(rmax * 2.0, 14, rmax * 2.0))
	return pt


static func _dot_tex() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.9))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	return gt


static func mesa_material() -> StandardMaterial3D:
	if _mesa_mat == null:
		_mesa_mat = StandardMaterial3D.new()
		_mesa_mat.vertex_color_use_as_albedo = true
		_mesa_mat.roughness = 0.92
	return _mesa_mat


static func ice_material() -> StandardMaterial3D:
	if _ice_mat == null:
		_ice_mat = StandardMaterial3D.new()
		_ice_mat.vertex_color_use_as_albedo = true
		_ice_mat.roughness = 0.12
		_ice_mat.metallic_specular = 0.8
		_ice_mat.rim_enabled = true
		_ice_mat.rim = 0.6
		_ice_mat.emission_enabled = true
		_ice_mat.emission = Color(0.16, 0.24, 0.32)
	return _ice_mat


## 红叶枫：糖枫模型换一套红橙叶色（树皮不动）
static func maple_mesh() -> ArrayMesh:
	if _maple_cache != null:
		return _maple_cache
	var src := Flora.tree_mesh(Flora.GREEN, 2)
	var m := src.duplicate() as ArrayMesh
	for s in m.get_surface_count():
		var mat := m.surface_get_material(s)
		if mat is ShaderMaterial and (mat as ShaderMaterial).get_shader_parameter("tint") != null:
			var red := (mat as ShaderMaterial).duplicate() as ShaderMaterial
			red.set_shader_parameter("autumn", 1.0)
			red.set_shader_parameter("back", Color(0.95, 0.45, 0.2))
			red.set_shader_parameter("lift", 0.12)
			m.surface_set_material(s, red)
	_maple_cache = m
	return m
