class_name SectScenery
extends Node3D
## v26 宗门远景：漂浮小岛、绕飞仙鹤、低空云团，各一个 MultiMesh（各 1 次绘制），每帧只更新几十个变换。
## 位置用坐标哈希生成，不消耗随机数；画质「流畅」时数量减半。

var isles: MultiMeshInstance3D
var cranes: MultiMeshInstance3D
var clouds: MultiMeshInstance3D
var _isle_data: Array = []
var _crane_data: Array = []
var _cloud_data: Array = []
var _t := 0.0
var _crane_fit: Transform3D
var _cloud_fit: Transform3D
var _q := ""


func _ready() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	IslandGen.build_into(st, IslandGen.blob(2), 7.0, 1.4)
	var im := st.commit()
	im.surface_set_material(0, IslandGen.material())
	isles = _mm(im, 10)
	for i in 10:
		var a := float(i) / 10.0 * TAU + IslandGen.h2(i, 1, 3) * 0.5
		var r := 95.0 + IslandGen.h2(i, 2, 3) * 70.0
		_isle_data.append({"p": Vector3(cos(a) * r, -16.0 + IslandGen.h2(i, 3, 3) * 30.0, sin(a) * r), "s": 0.7 + IslandGen.h2(i, 4, 3) * 0.9,
			"rot": IslandGen.h2(i, 5, 3) * TAU, "ph": IslandGen.h2(i, 6, 3) * TAU})
	_crane_fit = Prefab.fit("crane", 2.4)
	cranes = _mm(Prefab.get_mesh("crane"), 5)
	for i in 5:
		_crane_data.append({"r": 48.0 + IslandGen.h2(i, 7, 3) * 40.0, "h": 24.0 + IslandGen.h2(i, 8, 3) * 16.0,
			"s": (0.06 + IslandGen.h2(i, 9, 3) * 0.05) * (1.0 if i % 2 else -1.0), "a": IslandGen.h2(i, 10, 3) * TAU,
			"c": Vector3((IslandGen.h2(i, 11, 3) - 0.5) * 30.0, 0, (IslandGen.h2(i, 12, 3) - 0.5) * 30.0), "ph": IslandGen.h2(i, 13, 3) * 6.0})
	# v37：低多边形方块云换成柔边云团（一张面片朝向镜头，几团叠在一起；仍是一个 MultiMesh）
	_cloud_fit = Transform3D.IDENTITY
	clouds = _mm(cloud_mesh(), 14)
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clouds.name = "SoftClouds"
	for i in 14:
		_cloud_data.append({"a": float(i) / 14.0 * TAU, "r": 60.0 + IslandGen.h2(i, 14, 3) * 90.0, "y": -20.0 - IslandGen.h2(i, 15, 3) * 10.0,
			"s": 0.8 + IslandGen.h2(i, 16, 3) * 1.2, "v": 0.006 + IslandGen.h2(i, 17, 3) * 0.008})
	_update(0.0)


const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.72, 0.77, 0.86);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float t = 0.0;
varying float v_seed;
void vertex() {
	v_seed = MODEL_MATRIX[3].x * 0.013 + MODEL_MATRIX[3].z * 0.007;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float n = texture(noise_tex, UV * 0.55 + vec2(v_seed + t * 0.004, v_seed * 1.7)).r;
	float a = smoothstep(1.0, 0.35, r + (n - 0.5) * 0.7);
	float lift = clamp(0.5 - q.y * 0.6 + (n - 0.5) * 0.4, 0.0, 1.0);
	ALBEDO = mix(shade, lit, lift);
	ALPHA = a * COLOR.a * 0.92;
}
"""
static var _cloud_mesh: ArrayMesh
static var _cloud_mat: ShaderMaterial


## 一团云：5 张叠在一起的方片（中间大、两边小），局部 XY 平面，整体朝向镜头
static func cloud_mesh() -> ArrayMesh:
	if _cloud_mesh != null:
		return _cloud_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var puffs := [[0.0, 0.0, 9.0], [-6.5, -1.2, 6.5], [6.0, -1.0, 7.0], [-2.8, 2.2, 6.0], [3.2, 2.0, 5.5]]
	var zi := 0
	for pf in puffs:
		var cx: float = pf[0]
		var cy: float = pf[1]
		var h: float = pf[2]
		var z := 0.02 * zi
		zi += 1
		var v := [Vector3(cx - h, cy - h * 0.6, z), Vector3(cx + h, cy - h * 0.6, z), Vector3(cx + h, cy + h * 0.6, z), Vector3(cx - h, cy + h * 0.6, z)]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(1, 1, 1, 1))
			st.set_uv(uv[k])
			st.set_normal(Vector3.BACK)
			st.add_vertex(v[k])
	_cloud_mesh = st.commit()
	_cloud_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = CLOUD_SHADER
	_cloud_mat.shader = sh
	_cloud_mat.set_shader_parameter("noise_tex", SkyLook.sea_noise())
	_cloud_mesh.surface_set_material(0, _cloud_mat)
	return _cloud_mesh


## 云色跟着昼夜和天气：亮面接近云海亮色，暗面接近地平线色
static func tint_clouds(s: Dictionary) -> void:
	if _cloud_mat == null:
		return
	var a: Color = s["sea_a"]
	var h: Color = s["hor"]
	_cloud_mat.set_shader_parameter("lit", a.lerp(Color.WHITE, 0.25))
	_cloud_mat.set_shader_parameter("shade", h.lerp(a, 0.3).darkened(0.12))


func _mm(mesh: Mesh, n: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	add_child(mi)
	return mi


func apply_quality(q: String) -> void:
	_q = q
	var low := q == "low"
	isles.multimesh.visible_instance_count = 5 if low else -1
	clouds.multimesh.visible_instance_count = 7 if low else -1
	cranes.multimesh.visible_instance_count = 3 if low else -1


var _tint_acc := 99.0
var _last_tint_day := -1.0


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("景物", _p0)


func _process_body(delta: float) -> void:
	_t += delta
	_tint_acc += delta
	# 常态每秒染色一次，跨时辰跳转时当帧同步，避免夜空里残留日间白云。
	var sky := get_parent().get("sky_look") as SkyLook if get_parent() != null else null
	var day := sky.day_frac() if sky != null else 0.0
	if _tint_acc >= 1.0 or absf(day - _last_tint_day) > 0.01:
		_tint_acc = 0.0
		_last_tint_day = day
		if sky != null:
			tint_clouds(SkyLook.sample(day, sky.weather()))
		if _cloud_mat != null:
			_cloud_mat.set_shader_parameter("t", _t)
	var q := AppSettings.get_s("quality")
	if q != _q:
		apply_quality(q)
	_update(delta)


func _update(_delta: float) -> void:
	for i in _isle_data.size():
		var d: Dictionary = _isle_data[i]
		var p: Vector3 = d["p"] + Vector3(0, sin(_t * 0.4 + d["ph"]) * 1.2, 0)
		isles.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, d["rot"] + _t * 0.01).scaled(Vector3.ONE * d["s"]), p))
	for i in _crane_data.size():
		var d: Dictionary = _crane_data[i]
		var a: float = d["a"] + d["s"] * _t
		var c: Vector3 = d["c"]
		var p := Vector3(c.x + cos(a) * d["r"], d["h"] + sin(_t * 0.5 + d["ph"]) * 2.0, c.z + sin(a) * d["r"])
		var fwd := Vector3(-sin(a), 0, cos(a)) * signf(d["s"])
		var basis := Basis.looking_at(fwd, Vector3.UP).rotated(fwd.normalized(), sin(_t * 4.0 + d["ph"]) * 0.12)
		cranes.multimesh.set_instance_transform(i, Transform3D(basis, p) * _crane_fit)
	for i in _cloud_data.size():
		var d: Dictionary = _cloud_data[i]
		var a: float = d["a"] + _t * d["v"]
		var p := Vector3(cos(a) * d["r"], d["y"], sin(a) * d["r"])
		clouds.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * d["s"]), p) * _cloud_fit)
