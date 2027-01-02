class_name Flora
extends RefCounted
## R2 植被：
## · 树：本项目自建模型——弯曲渐细的枝干（树皮 PBR 贴图）+ 叶簇卡片（真实叶片贴图拼合 / 手绘樱花簇），
##   叶片法线按树冠球面朝外，阴影柔和；叶片着色器带风摆与逆光透光。
## · 草丛、羊齿、灌木、苔石：Poly Haven CC0 实拍扫描模型（models/flora）。

const BLOSSOM := 0
const GREEN := 1
const PINE := 2         # v93：松（tevy Scots Pine / Pruned Garden Pine，CC0）

static var _trees: Dictionary = {}
static var _leaf_mats: Dictionary = {}
static var _bark_mat: StandardMaterial3D
static var _scan: Dictionary = {}


# ------------------------------------------------------------------ 材质 ----
static func bark_material() -> StandardMaterial3D:
	if _bark_mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://art/flora/bark_diff.jpg")
		m.normal_enabled = true
		m.normal_texture = load("res://art/flora/bark_nor.jpg")
		m.normal_scale = 0.8
		m.albedo_color = Color(0.82, 0.74, 0.7)
		m.roughness = 0.92
		m.uv1_scale = Vector3(1.0, 1.0, 1.0)
		_bark_mat = m
	return _bark_mat


static func leaf_material(kind: int) -> ShaderMaterial:
	if _leaf_mats.has(kind):
		return _leaf_mats[kind]
	var sh := Shader.new()
	sh.code = LEAF_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tex", load("res://art/flora/leaf_cluster_blossom.png" if kind == BLOSSOM else "res://art/flora/leaf_cluster_green.png"))
	m.set_shader_parameter("tint", Color(1.0, 1.0, 1.0) if kind == BLOSSOM else Color(0.92, 1.02, 0.86))
	m.set_shader_parameter("back", Color(1.0, 0.75, 0.82) if kind == BLOSSOM else Color(0.75, 0.95, 0.4))
	_leaf_mats[kind] = m
	return m


const LEAF_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 back : source_color = vec4(1.0, 0.8, 0.8, 1.0);
uniform float sway = 1.0;
varying float v_w;
void vertex() {
	// COLOR.a = 离树干的远近（越远摆得越多），COLOR.r = 随机相位
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.3 + COLOR.r * 6.283 + wp.x * 0.07 + wp.z * 0.05;
	float w = COLOR.a * sway;
	VERTEX.x += sin(t) * 0.09 * w;
	VERTEX.z += cos(t * 0.8) * 0.07 * w;
	VERTEX.y += sin(t * 1.7) * 0.04 * w;
	v_w = COLOR.g;
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.45) { discard; }
	ALBEDO = c.rgb * tint.rgb * mix(0.86, 1.06, v_w);
	ROUGHNESS = 0.78;
	SPECULAR = 0.25;
	BACKLIGHT = back.rgb * 0.45;
}
"""


# ------------------------------------------------------------------- 树 ----
## kind: BLOSSOM / GREEN；variant 换种子。缓存。
## v74：真实树模型（tevy.dev CC0：樱花、欧洲水青冈、悬铃木、糖枫），合并成一个 ArrayMesh 以便 MultiMesh 摆放。
## lod 0 = 近景高模（建筑树），1 = 中模（成片摆放）。高度归一到 TREE_H，树干基部在原点。
const TREE_FILES := {BLOSSOM: ["cherry-blossom-tree"], GREEN: ["european-beech", "plane-tree", "sugar-maple"], PINE: ["scots-pine", "pruned-garden-pine"]}
const TREE_H := {BLOSSOM: 4.4, GREEN: 6.0, PINE: 8.7}
const TREE_SKIP := ["leaves_autumn", "leaves_autumn_lod1", "tree_grate", "bamboo_prop", "bamboo_prop_lod1", "bamboo_prop_lod2"]
## 个别树种按文件另定高度（园林松矮而横展）
const FILE_H := {"pruned-garden-pine": 5.2}
static var _real: Dictionary = {}
static var _real_leaf: Dictionary = {}


static func real_tree(kind: int, variant := 0, lod := 0) -> ArrayMesh:
	var files: Array = TREE_FILES[kind]
	var name: String = files[variant % files.size()]
	var key := "%s_%d" % [name, lod]
	if _real.has(key):
		return _real[key]
	var path := "res://models/trees/%s_lod%d.glb" % [name, lod]
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path)
	var root := ps.instantiate()
	var parts: Array = []   # [mesh, xform, node_name]
	_collect(root, Transform3D.IDENTITY, parts, true)
	root.free()
	# 包围盒
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for pt in parts:
		var a: AABB = (pt[1] as Transform3D) * (pt[0] as Mesh).get_aabb()
		lo = lo.min(a.position)
		hi = hi.max(a.end)
	var th: float = float(FILE_H.get(name, TREE_H[kind]))
	var k: float = th / maxf(0.01, hi.y - lo.y)
	var base := Vector3(0.0, lo.y, 0.0)
	# 树干中心：取名字含 trunk 的部件底部中心，没有就用包围盒中心
	var cx := (lo.x + hi.x) * 0.5
	var cz := (lo.z + hi.z) * 0.5
	for pt in parts:
		if str(pt[2]).to_lower().contains("trunk"):
			var ta: AABB = (pt[1] as Transform3D) * (pt[0] as Mesh).get_aabb()
			cx = ta.get_center().x
			cz = ta.get_center().z
	base.x = cx
	base.z = cz
	var crown_r := maxf(0.5, maxf(hi.x - lo.x, hi.z - lo.z) * 0.5 * k)
	var fix := Transform3D(Basis().scaled(Vector3.ONE * k), -base * k)
	var out := ArrayMesh.new()
	for pt in parts:
		var mesh: Mesh = pt[0]
		var xf: Transform3D = fix * (pt[1] as Transform3D)
		for si in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(si)
			var mat: Material = mesh.surface_get_material(si)
			var leafy := mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var nb := xf.basis.inverse().transposed()
			var cols := PackedColorArray()
			cols.resize(vs.size())
			for i in vs.size():
				var v := xf * vs[i]
				vs[i] = v
				if i < ns.size():
					ns[i] = (nb * ns[i]).normalized()
				# COLOR：r 相位，g 明暗（树冠外侧亮），a 风摆权重（离树干越远越大）
				var rad := Vector2(v.x, v.z).length() / crown_r
				var hy := clampf(v.y / th, 0.0, 1.0)
				var ph := fposmod(v.x * 0.37 + v.z * 0.53 + v.y * 0.21, 1.0)
				var w := clampf(rad * 0.8 + hy * 0.35, 0.0, 1.0) if leafy else clampf(rad * 0.5, 0.0, 0.35) * hy
				cols[i] = Color(ph, clampf(0.45 + 0.6 * rad * hy, 0.0, 1.0), 0.0, w)
			arr[Mesh.ARRAY_VERTEX] = vs
			arr[Mesh.ARRAY_NORMAL] = ns
			arr[Mesh.ARRAY_COLOR] = cols
			var tg = arr[Mesh.ARRAY_TANGENT]
			if tg is PackedFloat32Array and (tg as PackedFloat32Array).size() == vs.size() * 4:
				var t4: PackedFloat32Array = tg
				for i in vs.size():
					var t := (xf.basis * Vector3(t4[i * 4], t4[i * 4 + 1], t4[i * 4 + 2])).normalized()
					t4[i * 4] = t.x
					t4[i * 4 + 1] = t.y
					t4[i * 4 + 2] = t.z
				arr[Mesh.ARRAY_TANGENT] = t4
			for extra in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
				arr[extra] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, real_leaf_material(kind, mat) if leafy else _bark_from(mat))
	_real[key] = out
	return out


static func _collect(n: Node, xf: Transform3D, out: Array, is_root: bool) -> void:
	var t := xf
	if n is Node3D and not is_root:
		t = xf * (n as Node3D).transform
	if str(n.name) in TREE_SKIP:
		return
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([(n as MeshInstance3D).mesh, t, str(n.name)])
	for c in n.get_children():
		_collect(c, t, out, false)


static func _bark_from(mat: Material) -> Material:
	if mat is StandardMaterial3D:
		var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.vertex_color_use_as_albedo = false
		m.roughness = maxf(m.roughness, 0.85)
		m.albedo_color = m.albedo_color * Color(0.78, 0.76, 0.74)
		return m
	return bark_material()


## 叶片：保留真实叶片贴图与法线，加风摆与逆光透光
static func real_leaf_material(kind: int, src: Material) -> ShaderMaterial:
	var tex: Texture2D = null
	var nor: Texture2D = null
	if src is BaseMaterial3D:
		tex = (src as BaseMaterial3D).albedo_texture
		nor = (src as BaseMaterial3D).normal_texture
	var key := "%d_%s" % [kind, str(tex.get_rid().get_id()) if tex != null else "x"]
	if _real_leaf.has(key):
		return _real_leaf[key]
	var sh := Shader.new()
	sh.code = REAL_LEAF_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("nor", nor)
	m.set_shader_parameter("use_nor", nor != null)
	m.set_shader_parameter("tint", Color(1.0, 0.97, 0.98) if kind == BLOSSOM else Color(0.95, 1.0, 0.92))
	m.set_shader_parameter("back", Color(1.0, 0.72, 0.8) if kind == BLOSSOM else (Color(0.42, 0.58, 0.3) if kind == PINE else Color(0.7, 0.92, 0.35)))
	m.set_shader_parameter("lift", 0.16 if kind == BLOSSOM else (0.1 if kind == PINE else 0.08))
	_real_leaf[key] = m
	return m


const REAL_LEAF_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nor : hint_normal, filter_linear_mipmap;
uniform bool use_nor = true;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 back : source_color = vec4(0.7, 0.9, 0.4, 1.0);
uniform float sway = 1.0;
uniform float lift = 0.1;
uniform float autumn = 0.0;
uniform vec4 autumn_col : source_color = vec4(0.9, 0.32, 0.12, 1.0);
varying float v_g;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.1 + COLOR.r * 6.283 + wp.x * 0.05 + wp.z * 0.04;
	float w = COLOR.a * sway;
	float gust = 0.6 + 0.4 * sin(TIME * 0.31 + wp.x * 0.02);
	VERTEX.x += (sin(t) * 0.06 + sin(t * 2.7) * 0.02) * w * gust;
	VERTEX.z += cos(t * 0.83) * 0.05 * w * gust;
	VERTEX.y += sin(t * 1.9) * 0.025 * w;
	v_g = COLOR.g;
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) { discard; }
	ALBEDO = c.rgb * tint.rgb * mix(0.86, 1.1, v_g);
	// 重制 M3：秋叶（丹霞枫林）按亮度换成红橙，保留叶片明暗
	float lum = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	ALBEDO = mix(ALBEDO, autumn_col.rgb * (0.45 + lum * 1.6) * mix(0.8, 1.15, v_g), autumn);
	if (use_nor) { NORMAL_MAP = texture(nor, UV).rgb; NORMAL_MAP_DEPTH = 0.7; }
	ROUGHNESS = 0.72;
	SPECULAR = 0.3;
	AO = mix(0.78, 1.0, v_g);
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = back.rgb * 0.5;
	// 叶冠阴面补一点透光，免得樱花下沿发灰发紫
	EMISSION = ALBEDO * lift * (1.0 - v_g * 0.5);
}
"""


static func tree_mesh(kind: int, variant := 0, lod := 0) -> ArrayMesh:
	var real := real_tree(kind, variant, lod)
	if real != null:
		return real
	return proc_tree_mesh(kind, variant)


## 旧版程序化枝叶树（素材缺失时兜底）
static func proc_tree_mesh(kind: int, variant := 0) -> ArrayMesh:
	var key := "%d_%d" % [kind, variant]
	if _trees.has(key):
		return _trees[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9137 + kind * 101 + variant * 7
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tips: Array = []
	var h := rng.randf_range(3.4, 4.2) if kind == BLOSSOM else rng.randf_range(3.8, 4.8)
	var lean := Vector3(rng.randf_range(-0.25, 0.25), 1.0, rng.randf_range(-0.25, 0.25)).normalized()
	_branch(bark, rng, Vector3.ZERO, lean, h * 0.55, 0.26, 0, tips)
	# 树冠中心
	var crown := Vector3.ZERO
	for t in tips:
		crown += t[0]
	crown /= maxf(1.0, tips.size())
	var crown_r := 0.0
	for t in tips:
		crown_r = maxf(crown_r, (t[0] as Vector3).distance_to(crown))
	# 叶簇：每个枝梢一圈卡片
	for t in tips:
		var p: Vector3 = t[0]
		var n_cards := 5 if kind == BLOSSOM else 4
		for k in n_cards:
			var off := Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(-0.35, 0.45), rng.randf_range(-0.55, 0.55))
			var c := p + off
			var size := rng.randf_range(1.2, 1.75)
			_card(leaves, rng, c, size, crown, crown_r)
	# 再往树冠里补几片，填满空洞
	for k in (14 if kind == BLOSSOM else 12):
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.8), rng.randf_range(-1, 1)).normalized()
		_card(leaves, rng, crown + d * crown_r * rng.randf_range(0.35, 0.85), rng.randf_range(1.3, 1.9), crown, crown_r)
	bark.generate_tangents()
	var m := bark.commit()
	m.surface_set_material(0, bark_material())
	leaves.commit(m)
	m.surface_set_material(1, leaf_material(kind))
	_trees[key] = m
	return m


static func _branch(st: SurfaceTool, rng: RandomNumberGenerator, p0: Vector3, dir: Vector3, length: float, r0: float, depth: int, tips: Array) -> void:
	var segs := 4
	var p := p0
	var d := dir
	var r := r0
	var bend := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.3), rng.randf_range(-1, 1)) * 0.18
	var ring_prev := _ring(p, d, r, 7)
	var v_acc := 0.0
	for i in segs:
		var step := length / segs
		d = (d + bend * (1.0 + depth * 0.5)).normalized()
		d = (d + Vector3.UP * 0.05).normalized()
		var p2 := p + d * step
		var r2 := r * 0.82
		var ring2 := _ring(p2, d, r2, 7)
		_tube(st, ring_prev, ring2, v_acc, v_acc + step / (TAU * maxf(r, 0.04)) * 0.6)
		v_acc += step / (TAU * maxf(r, 0.04)) * 0.6
		ring_prev = ring2
		p = p2
		r = r2
		# 主干中段长出侧枝
		if depth == 0 and i >= 2 and rng.randf() < 0.55:
			var sd := (Vector3(rng.randf_range(-1, 1), rng.randf_range(0.3, 0.8), rng.randf_range(-1, 1))).normalized()
			_branch(st, rng, p, sd, length * 0.55, r * 0.6, depth + 1, tips)
	if depth >= 3:
		tips.append([p, d])
		return
	var kids := 3 if depth == 0 else 2
	for k in kids:
		var a := TAU * (float(k) / kids) + rng.randf_range(-0.6, 0.6)
		var spread := 0.55 + 0.15 * depth
		var nd := (d * (1.0 - spread) + Vector3(cos(a), 0.35, sin(a)) * spread).normalized()
		_branch(st, rng, p, nd, length * rng.randf_range(0.58, 0.72), r * 0.72, depth + 1, tips)
	if depth >= 1:
		tips.append([p, d])


static func _ring(c: Vector3, d: Vector3, r: float, n: int) -> Array:
	var side := d.cross(Vector3.FORWARD if absf(d.y) > 0.9 else Vector3.UP).normalized()
	var up := side.cross(d).normalized()
	var out: Array = []
	for i in n + 1:
		var a := TAU * float(i) / n
		var nn := (side * cos(a) + up * sin(a))
		out.append([c + nn * r, nn, float(i) / n])
	return out


static func _tube(st: SurfaceTool, a: Array, b: Array, v0: float, v1: float) -> void:
	for i in a.size() - 1:
		var q := [[a[i], v0], [b[i], v1], [b[i + 1], v1], [a[i + 1], v0]]
		for idx in [0, 2, 1, 0, 3, 2]:
			var e: Array = q[idx][0]
			st.set_normal(e[1])
			st.set_uv(Vector2(e[2] * 2.0, q[idx][1]))
			st.add_vertex(e[0])


static func _card(st: SurfaceTool, rng: RandomNumberGenerator, c: Vector3, size: float, crown: Vector3, crown_r: float) -> void:
	var out := (c - crown)
	var radial := out.normalized() if out.length() > 0.01 else Vector3.UP
	var fwd := (radial + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.3, 0.6), rng.randf_range(-0.6, 0.6))).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	if right.length() < 0.1:
		right = Vector3.RIGHT
	var up := right.cross(fwd).normalized()
	var rot := rng.randf_range(0, TAU)
	var r2 := right * cos(rot) + up * sin(rot)
	var u2 := -right * sin(rot) + up * cos(rot)
	var hs := size * 0.5
	var corners := [c - r2 * hs - u2 * hs, c + r2 * hs - u2 * hs, c + r2 * hs + u2 * hs, c - r2 * hs + u2 * hs]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var depth := clampf(out.length() / maxf(crown_r, 0.1), 0.0, 1.0)
	var phase := rng.randf()
	for idx in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = corners[idx]
		# 球面法线：外侧亮、内侧暗
		var nrm := ((p - crown).normalized() * 0.8 + Vector3.UP * 0.35).normalized()
		st.set_normal(nrm)
		st.set_uv(uvs[idx])
		st.set_color(Color(phase, 0.55 + 0.45 * depth, 0.0, 0.25 + 0.75 * depth))
		st.add_vertex(p)


# --------------------------------------------------------------- 实拍模型 ----
## v95 实拍山石（Poly Haven CC0，2k 贴图）：每块石头底面中心归到原点、最大水平宽度归一为 1 米，
## 摆放时按需要的尺寸缩放。返回 Array[Mesh]，缓存。
const ROCK_SRC := [["rock_moss_set_02", ["rock10", "rock08", "rock12"]], ["rock_moss_set_01", []], ["rock_07", []], ["rock_09", []]]
static var _rocks: Array = []


## M4 压测：运行时给没有 LOD 的网格生成细节层级（meshoptimizer）。
## 近处仍用原网格；生成失败（平台不带简化器）就原样返回。结果按网格缓存。
static var _lod_cache: Dictionary = {}
static var lod_made := 0


static func lod_mesh(m: Mesh) -> Mesh:
	if m == null:
		return m
	var key := m.get_instance_id()
	if _lod_cache.has(key):
		return _lod_cache[key]
	var im := ImporterMesh.new()
	for s in m.get_surface_count():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(s), [], {}, m.surface_get_material(s))
	im.generate_lods(25.0, 60.0, [])
	var am := im.get_mesh()
	var out: Mesh = m
	if am != null and am.get_surface_count() == m.get_surface_count():
		var d := RenderingServer.mesh_get_surface(am.get_rid(), 0)
		if not (d.get("lods", []) as Array).is_empty():
			out = am
			lod_made += 1
	_lod_cache[key] = out
	return out


static func rock_variants() -> Array:
	if not _rocks.is_empty():
		return _rocks
	for src in ROCK_SRC:
		var asset: String = src[0]
		var want: Array = src[1]
		var ps: PackedScene = load("res://models/flora/%s/%s.gltf" % [asset, asset])
		if ps == null:
			continue
		var root := ps.instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not want.is_empty():
				var hit := false
				for w in want:
					if str(w) in str(mi.name):
						hit = true
				if not hit:
					continue
			var m := _unit_rock(mi.mesh)
			if m != null:
				_rocks.append(m)
		root.free()
	return _rocks


static func _unit_rock(src: Mesh) -> ArrayMesh:
	if src == null or src.get_surface_count() == 0:
		return null
	var ab := src.get_aabb()
	var w := maxf(ab.size.x, ab.size.z)
	if w <= 0.0:
		return null
	var k := 1.0 / w
	var off := Vector3(ab.position.x + ab.size.x * 0.5, ab.position.y + ab.size.y * 0.08, ab.position.z + ab.size.z * 0.5)
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a: Array = src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for i in v.size():
			v[i] = (v[i] - off) * k
		a[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, src.surface_get_material(s))
	return out


## 取 glTF 里名字含 part 的网格（缓存）
static func scan_mesh(asset: String, part: String) -> Mesh:
	var key := asset + "/" + part
	if _scan.has(key):
		return _scan[key]
	var ps: PackedScene = load("res://models/flora/%s/%s.gltf" % [asset, asset])
	var m: Mesh = null
	if ps != null:
		var root := ps.instantiate()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			if part in str(n.name):
				m = (n as MeshInstance3D).mesh
				break
		root.free()
	_scan[key] = m
	return m


const GRASS_PARTS := ["mid_b", "mid_c", "small_a", "small_b", "tall_a"]
const FERN_PARTS := ["fern_02_a", "fern_02_d"]
const SHRUB_PARTS := ["shrub_02_b", "shrub_02_d"]
const ROCK_PARTS := ["rock08", "rock09", "rock10", "rock12"]


## 均衡、流畅：每片草叶用 5 个顶点拼出弯曲的窄叶，不采样透明贴图。
## 两种草丛各缓存一个网格，精致档才加载扫描草模型。
const BLADE_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform vec3 root_tint : source_color = vec3(0.21, 0.32, 0.13);
uniform vec3 tip_tint : source_color = vec3(0.62, 0.74, 0.33);
void vertex() {
	float phase = dot(MODEL_MATRIX[3].xz, vec2(0.42, 0.27)) + TIME * 1.7;
	VERTEX.xz += vec2(0.032, 0.014) * sin(phase) * UV.y * UV.y;
}
void fragment() {
	vec3 leaf = mix(root_tint, tip_tint, UV.y) * UV.x;
	ALBEDO = leaf;
	BACKLIGHT = leaf * 0.56;
	ROUGHNESS = 0.95;
}
"""


static func grass_mesh(quality: String, rim := false) -> ArrayMesh:
	if quality == "high":
		if rim:
			return scan_bundle("grass_medium_01", ["mid_b", "small_a", "mid_c"], 3.2, 0.3, 11)
		return scan_bundle("grass_medium_01", GRASS_PARTS, 3.0, 0.4, 3)
	var key := "blades_rim" if rim else "blades"
	if _scan.has(key):
		return _scan[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 if rim else 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clumps := 3 if rim else 5
	for i in clumps:
		var a := TAU * i / clumps
		var center := Vector3(cos(a), 0, sin(a)) * (0.18 if rim else 0.31)
		var h := 0.34 if rim else (0.46 if i == 0 else 0.30)
		for j in 16:
			var angle := TAU * (j + rng.randf()) / 16.0
			var dir := Vector3(cos(angle), 0.0, sin(angle))
			var base := center + dir * rng.randf_range(0.01, 0.10) - Vector3.UP * 0.065
			var side := dir.cross(Vector3.UP) * rng.randf_range(0.005, 0.012)
			var bend := dir * rng.randf_range(0.09, 0.32)
			var rise := Vector3.UP * h * rng.randf_range(0.50, 1.14)
			var mid := base + rise * 0.63 + bend * 0.27
			var light := rng.randf_range(0.72, 1.12)
			var start := (i * 16 + j) * 5
			st.set_normal((Vector3.UP + dir * 0.35).normalized())
			st.set_uv(Vector2(light, 0.0))
			st.add_vertex(base - side)
			st.add_vertex(base + side)
			st.set_uv(Vector2(light, 0.63))
			st.add_vertex(mid - side * 0.68)
			st.add_vertex(mid + side * 0.68)
			st.set_uv(Vector2(light, 1.0))
			st.add_vertex(base + rise + bend)
			for idx in [0, 1, 2, 2, 1, 3, 2, 3, 4]:
				st.add_index(start + idx)
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BLADE_SHADER
	mesh.surface_set_material(0, mat)
	_scan[key] = mesh
	return mesh


## 草丛原图为黑底 JPEG，没有 alpha；用绿色通道去底，避免整张面片参与透明混合。
## 只读取一次颜色，根部略暗，背光面保留草色。
const GRASS_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D blade_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 root_tint : source_color = vec3(0.27, 0.39, 0.18);
uniform vec3 tip_tint : source_color = vec3(0.60, 0.72, 0.32);
varying float height_tint;
void vertex() {
	height_tint = smoothstep(0.0, 0.85, VERTEX.y);
}
void fragment() {
	// 不做 sRGB 解码，保证两种渲染器按同一 JPEG 亮度裁切。
	float blade = texture(blade_tex, UV).g;
	if (blade < 0.085) { discard; }
	vec3 leaf = mix(root_tint, tip_tint, height_tint) * (0.76 + 0.7 * blade);
	ALBEDO = leaf;
	BACKLIGHT = leaf * 0.36;
	ROUGHNESS = 0.95;
}
"""


## 把多个实拍网格合成一个（每种物件一个 MultiMesh 一次绘制）
static func scan_bundle(asset: String, parts: Array, scale: float, spread: float, seed: int) -> ArrayMesh:
	var key := "bundle_%s_%d" % [asset, seed]
	if _scan.has(key):
		return _scan[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var out := ArrayMesh.new()
	var mat: Material = null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for p in parts:
		var m := scan_mesh(asset, p)
		if m == null:
			continue
		if mat == null:
			mat = m.surface_get_material(0)
		var a := rng.randf_range(0, TAU)
		var off := Vector3(rng.randf_range(-spread, spread), 0, rng.randf_range(-spread, spread))
		var xf := Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * scale * rng.randf_range(0.85, 1.2)), off)
		st.append_from(m, 0, xf)
		any = true
	if any:
		st.commit(out)
		if asset == "grass_medium_01" and mat is BaseMaterial3D and mat.albedo_texture != null:
			var grass := ShaderMaterial.new()
			grass.shader = Shader.new()
			grass.shader.code = GRASS_SHADER
			grass.set_shader_parameter("blade_tex", mat.albedo_texture)
			mat = grass
		if mat != null:
			out.surface_set_material(0, mat)
	_scan[key] = out
	return out
