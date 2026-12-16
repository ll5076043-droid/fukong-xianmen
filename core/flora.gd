class_name Flora
extends RefCounted
## R2 植被：
## · 树：本项目自建模型——弯曲渐细的枝干（树皮 PBR 贴图）+ 叶簇卡片（真实叶片贴图拼合 / 手绘樱花簇），
##   叶片法线按树冠球面朝外，阴影柔和；叶片着色器带风摆与逆光透光。
## · 草丛、羊齿、灌木、苔石：Poly Haven CC0 实拍扫描模型（models/flora）。

const BLOSSOM := 0
const GREEN := 1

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
static func tree_mesh(kind: int, variant := 0) -> ArrayMesh:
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
