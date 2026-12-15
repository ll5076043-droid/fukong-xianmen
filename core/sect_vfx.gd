class_name SectVfx
extends Node3D
## v33 宗门事件特效 + 天气氛围。
## 事件特效：每次 refresh_state 时对比上一次的存档（建筑 id/等级、弟子境界、突破失败次数、宗门等级），
## 只在变化时放一次性特效：建成（阵纹圈 + 金光粒子 + 建筑弹出）、升级（光柱 + 圈 + 闪光粒子）、拆除（尘土）、
## 弟子突破（光柱 + 螺旋灵光；突破到第 3 境及以上先引天劫：乌云 + 三道落雷）、突破失败（暗红气团）、宗门升阶（大阵圈 + 四道光柱 + 花瓣）。
## 氛围：常驻一组灵气微光（白天青色、夜里萤火），雷雨天远处随机落雷闪电，起雾天岛边低雾。
## 只读存档，不改数值、不消耗游戏随机数（落雷位置用引擎自带 randf，与游戏随机数无关）。
## 特效节点短命：放完自动释放；同时最多 MAX_ACTIVE 个，超出的直接跳过，避免一次升很多级时掉帧。

const MAX_ACTIVE := 14
const C_GOLD := Color(1.0, 0.72, 0.18)
const C_QI := Color(0.25, 0.85, 0.85)
const C_RED := Color(1.0, 0.35, 0.25)
const C_DUST := Color(0.72, 0.66, 0.56)
const C_BOLT := Color(0.85, 0.9, 1.0)

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float p = 0.0;
uniform vec4 col : source_color = vec4(1.0);
void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float a = atan(c.y, c.x);
	float grow = 0.35 + 0.65 * smoothstep(0.0, 0.35, p);
	float outer = smoothstep(0.045, 0.0, abs(r - 0.92 * grow));
	float inner = smoothstep(0.03, 0.0, abs(r - 0.62 * grow));
	float core = smoothstep(0.025, 0.0, abs(r - 0.3 * grow));
	float ticks = step(0.82, fract(a / 6.2831853 * 8.0 + p * 0.5)) * step(abs(r - 0.77 * grow), 0.1);
	float runes = step(0.6, fract(a / 6.2831853 * 24.0 - p)) * step(abs(r - 0.45 * grow), 0.035);
	float fade = smoothstep(0.0, 0.12, p) * (1.0 - smoothstep(0.65, 1.0, p));
	ALBEDO = mix(col.rgb, vec3(1.0), outer * 0.35);
	ALPHA = clamp((outer + inner * 0.8 + core * 0.6 + ticks * 0.7 + runes * 0.6) * fade * col.a, 0.0, 1.0);
}
"""

const PILLAR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float p = 0.0;
uniform vec4 col : source_color = vec4(1.0);
void fragment() {
	float h = 1.0 - UV.y;
	float streak = 0.65 + 0.35 * sin(UV.x * 6.2831853 * 5.0 + TIME * 7.0 + h * 9.0);
	float fade = smoothstep(0.0, 0.1, p) * (1.0 - smoothstep(0.55, 1.0, p));
	float body = (1.0 - h * 0.75) * (1.0 - smoothstep(0.85, 1.0, h));
	float edge = 1.0 - abs(dot(NORMAL, VIEW));
	ALBEDO = mix(col.rgb, vec3(1.0), 0.45 * (1.0 - edge));
	ALPHA = clamp(body * (0.55 + 0.45 * streak) * (0.55 + 0.45 * (1.0 - edge)) * fade * col.a, 0.0, 1.0);
}
"""

const MIST_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	// 还没发射的粒子槽在 GL 兼容渲染下会以黑色画在发射点：跳过
	if (COLOR.r + COLOR.g + COLOR.b < 0.05) { discard; }
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(COLOR.a * (1.0 - smoothstep(0.2, 1.0, r)), 0.0, 1.0);
}
"""
const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform float p = 0.0;
uniform vec4 col : source_color = vec4(0.18, 0.18, 0.24, 0.85);
float h(vec2 q) { return fract(sin(dot(q, vec2(12.9898, 78.233))) * 43758.5453); }
float n(vec2 q) { vec2 i = floor(q); vec2 f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float a = atan(c.y, c.x);
	vec2 sw = vec2(cos(a + TIME * 0.6 + r * 3.0), sin(a + TIME * 0.6 + r * 3.0)) * r;
	float cl = n(sw * 4.0 + 3.0) * 0.6 + n(sw * 9.0) * 0.4;
	float fade = smoothstep(0.0, 0.15, p) * (1.0 - smoothstep(0.75, 1.0, p));
	ALBEDO = mix(col.rgb, col.rgb * 2.5, smoothstep(0.65, 0.9, cl));
	ALPHA = clamp((1.0 - smoothstep(0.55, 1.0, r)) * (0.45 + cl * 0.7) * fade * col.a, 0.0, 1.0);
}
"""

var runtime: GameRuntime
var sect: Node   # scenes/sect.gd：用它的 ground()、建筑节点、弟子位置
var sky: SkyLook
var active := 0
var fired: Dictionary = {}   # 测试用：各类特效触发次数
var _prev: Dictionary = {}
var _ring_shader: Shader
var _pillar_shader: Shader
var _cloud_shader: Shader
var motes: CPUParticles3D
var mist: CPUParticles3D
var _bolt_t := 3.0
var _t := 0.0
var _q := ""
## R5：灵潮极光 + 法阵
var tide_k := 0.0
var _aur_last := 0.0
var _tide_was := -1
var _rune_tex: Texture2D
var post: PostFx                 # R5b：冲击波 / 画风（sect 建好后挂进来）
var lanterns: CPUParticles3D     # R5b：夜里 / 灵潮时升起的天灯
var fireflies: CPUParticles3D    # R5b：夜里贴地的萤火
var warmed := false              # v56：进场后第一帧把各类特效材料各画一次，避免第一次放特效时现编着色器卡一下


func _ready() -> void:
	_ring_shader = Shader.new()
	_ring_shader.code = RING_SHADER
	_pillar_shader = Shader.new()
	_pillar_shader.code = PILLAR_SHADER
	_cloud_shader = Shader.new()
	_cloud_shader.code = CLOUD_SHADER
	motes = _particles("Motes", 0.25, C_QI, 6.0, true)
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(17, 1.5, 17)
	motes.position = Vector3(2, 1.5, 0)
	motes.direction = Vector3.UP
	motes.spread = 30.0
	motes.gravity = Vector3(0, 0.15, 0)
	motes.initial_velocity_min = 0.15
	motes.initial_velocity_max = 0.5
	motes.emitting = true
	mist = _particles("Mist", 5.0, Color(0.9, 0.92, 0.95, 0.10), 9.0, true)
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	mist.emission_ring_axis = Vector3.UP
	mist.emission_ring_radius = 20.0
	mist.emission_ring_inner_radius = 12.0
	mist.emission_ring_height = 2.0
	mist.position = Vector3(2, -1.0, 0)
	mist.gravity = Vector3.ZERO
	mist.initial_velocity_min = 0.2
	mist.initial_velocity_max = 0.6
	mist.emitting = false
	_make_night_fx()
	_apply_quality()
	_rune_tex = UiTheme.tex("res://art/fx/rune_circle.png")
	_tide_was = 1 if tide_on() else 0


static func amount_for(q: String, base: int) -> int:
	return base / 2 if q == "low" else (base * 3 / 2 if q == "high" else base)


func _apply_quality() -> void:
	var q := AppSettings.get_s("quality")
	if q == _q:
		return
	_q = q
	motes.amount = amount_for(q, 60)
	mist.amount = amount_for(q, 24)
	fireflies.amount = amount_for(q, 40)
	lanterns.amount = amount_for(q, 16)


# ------------------------------------------------------------ 状态对比 ----
func snapshot() -> Dictionary:
	var s := {"b": {}, "d": {}, "fail": 0, "lvl": 0}
	if runtime == null or runtime.state == null:
		return s
	for b in runtime.state["buildings"]:
		s["b"][int(b["id"])] = [int(b["lvl"]), String(b["type"]), building_pos(b)]
	for d in runtime.state["disciples"]:
		s["d"][d["seed"]] = int(d["realm"])
	s["fail"] = int(runtime.state.get("stats", {}).get("fail", 0))
	s["lvl"] = int(runtime.state.get("level", 0))
	return s


func building_pos(b: Dictionary) -> Vector3:
	var def: Dictionary = runtime.sim.B[b["type"]]
	var x: float = (float(b["x"]) + (float(def["s"]) - 1.0) * 0.5) * 2.0
	var z: float = (float(b["z"]) + (float(def["s"]) - 1.0) * 0.5) * 2.0
	return Vector3(x, sect.ground(x, z) if sect != null else 0.0, z)


## sect.refresh_state() 之后调用。第一次只记录，不放特效（进场景 / 读档不会满屏特效）。
func observe() -> void:
	var now := snapshot()
	if _prev.is_empty():
		_prev = now
		return
	var pb: Dictionary = _prev["b"]
	var nb: Dictionary = now["b"]
	for id in nb:
		var pos: Vector3 = nb[id][2]
		var s: float = float(runtime.sim.B[nb[id][1]]["s"])
		if not pb.has(id):
			fx_build(pos, s, id)
		elif int(nb[id][0]) > int(pb[id][0]):
			fx_upgrade(pos, s, id)
	for id in pb:
		if not nb.has(id):
			fx_dust(pb[id][2], float(runtime.sim.B[pb[id][1]]["s"]))
	var pd: Dictionary = _prev["d"]
	for d in runtime.state["disciples"]:
		var seed = d["seed"]
		if pd.has(seed) and int(d["realm"]) > int(pd[seed]) and not d.get("away", false):
			var p: Vector3 = sect.disciple_pos(d) if sect != null and sect.has_method("disciple_pos") else Vector3.ZERO
			# v61：最近的长老施法护法
			var el: Object = sect.get("elders") if sect != null else null
			if el != null:
				(el as SectElders).on_break(p, int(d["realm"]))
			if int(d["realm"]) >= 3:
				fx_tribulation(p)
			else:
				fx_breakthrough(p)
	if int(now["fail"]) > int(_prev["fail"]):
		fx_fail(Vector3(0, sect.ground(0, 0) if sect != null else 0.0, 0))
	if int(now["lvl"]) > int(_prev["lvl"]) and int(_prev["lvl"]) > 0:
		fx_sect_level()
	_prev = now


# ------------------------------------------------------------ 特效原件 ----
func _count(kind: String) -> void:
	fired[kind] = int(fired.get(kind, 0)) + 1


func _room(k := 1) -> bool:
	return active + k <= MAX_ACTIVE


func _life(node: Node, secs: float) -> void:
	active += 1
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_callback(func():
		active -= 1
		if is_instance_valid(node):
			node.queue_free())


func ring(pos: Vector3, radius: float, col: Color, secs := 1.6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = _ring_shader
	m.set_shader_parameter("col", col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3.UP * 0.12
	add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("p", v), 0.0, 1.0, secs)
	tw.parallel().tween_property(mi, "rotation:y", 1.2, secs)
	_life(mi, secs)
	return mi


func pillar(pos: Vector3, radius: float, height: float, col: Color, secs := 1.8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.7
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	var m := ShaderMaterial.new()
	m.shader = _pillar_shader
	m.set_shader_parameter("col", col)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3.UP * height * 0.5
	add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("p", v), 0.0, 1.0, secs)
	_life(mi, secs)
	return mi


func _particles(nm: String, size: float, col: Color, life: float, keep := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = nm
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX   # 亮底（白天云海）上叠加混合看不见，统一用普通透明
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _dot_tex()
	m.no_depth_test = false
	qm.material = m
	if keep:
		# v37：常驻粒子（灵气光点、贴地雾）用自带的柔边着色器，避开空粒子槽画成黑斑
		qm.material = _keep_mat()
	p.mesh = qm
	p.lifetime = life
	p.color = col
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.15, Color(1, 1, 1, 1))
	g.add_point(0.7, Color(1, 1, 1, 0.6))
	p.color_ramp = g
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


static var _dot: Texture2D
static var _keep_m: ShaderMaterial


static func _keep_mat() -> ShaderMaterial:
	if _keep_m == null:
		_keep_m = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = MIST_SHADER
		_keep_m.shader = sh
	return _keep_m


static func _dot_tex() -> Texture2D:
	if _dot == null:
		var gt := GradientTexture2D.new()
		gt.width = 32
		gt.height = 32
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		gt.gradient = g
		_dot = gt
	return _dot


func burst(pos: Vector3, col: Color, n: int, speed: float, size := 0.25, life := 1.2, up := 4.0, spread := 60.0, grav := -2.0) -> CPUParticles3D:
	var p := _particles("Burst", size, col, life)
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = maxi(4, amount_for(_q, n))
	p.position = pos
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, grav, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.emitting = true
	_life(p, life + 0.3)
	return p


func pop(id: int) -> void:
	if sect == null or not sect.get("_bld_nodes") is Dictionary or not sect._bld_nodes.has(id):
		return
	var n: Node3D = sect._bld_nodes[id][0]
	if not is_instance_valid(n):
		return
	var full := n.scale
	n.scale = full * Vector3(0.6, 0.2, 0.6)
	var tw := create_tween()
	tw.tween_property(n, "scale", full * Vector3(1.08, 1.12, 1.08), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", full, 0.18)


func bolt(from: Vector3, to: Vector3, col := C_BOLT, secs := 0.35, width := 0.35) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 9
	var pts: Array = [from]
	for i in range(1, segs):
		var t := float(i) / segs
		var j := (1.0 - absf(t - 0.5) * 2.0) * from.distance_to(to) * 0.08
		pts.append(from.lerp(to, t) + Vector3(randf_range(-j, j), 0, randf_range(-j, j)))
	pts.append(to)
	for i in segs:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var w := width * (1.0 - float(i) / segs * 0.6)
		for side in [Vector3(w, 0, 0), Vector3(0, 0, w)]:
			st.set_color(col)
			st.add_vertex(a - side)
			st.add_vertex(a + side)
			st.add_vertex(b + side)
			st.add_vertex(a - side)
			st.add_vertex(b + side)
			st.add_vertex(b - side)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(2.2, 2.2, 2.6)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var tw := create_tween()
	tw.tween_property(mi, "visible", false, secs * 0.3)
	tw.tween_property(mi, "visible", true, secs * 0.2)
	_life(mi, secs)
	return mi


func flash(pos: Vector3, col: Color, energy := 6.0, rng := 30.0, secs := 0.5) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	l.position = pos
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, secs)
	_life(l, secs)


# ------------------------------------------------------------ 组合特效 ----
func fx_build(pos: Vector3, s: float, id := -1) -> void:
	_count("build")
	if not _room(2):
		return
	ring(pos, 1.6 * s + 0.6, C_GOLD, 1.5)
	burst(pos + Vector3.UP * 0.5, C_GOLD, 26, 3.5, 0.5, 1.2, 4.0, 70.0, -3.0)
	pop(id)


func fx_upgrade(pos: Vector3, s: float, id := -1) -> void:
	_count("upgrade")
	if not _room(3):
		return
	ring(pos, 1.5 * s + 0.6, C_QI, 1.6)
	pillar(pos, 0.9 * s, 9.0, C_GOLD, 1.6)
	burst(pos + Vector3.UP * 1.0, Color(0.6, 1.0, 0.95), 30, 4.5, 0.45, 1.4, 6.0, 40.0, -1.0)
	pop(id)


func fx_dust(pos: Vector3, s: float) -> void:
	_count("dust")
	if not _room():
		return
	var p := burst(pos + Vector3.UP * 0.3, C_DUST, 22, 2.0, 0.9 * s, 1.4, 1.0, 85.0, 0.3)
	(p.mesh.material as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	p.color = Color(C_DUST.r, C_DUST.g, C_DUST.b, 0.55)


func fx_breakthrough(pos: Vector3, force := false) -> void:
	_count("breakthrough")
	if not force and not _room(3):
		return
	pillar(pos, 0.9, 14.0, C_QI, 2.0)
	ring(pos, 2.2, C_QI, 1.8)
	var p := burst(pos + Vector3.UP * 0.4, Color(0.5, 1.0, 0.95), 40, 2.0, 0.4, 2.0, 6.0, 15.0, 2.5)
	p.orbit_velocity_min = 0.6
	p.orbit_velocity_max = 0.9
	shock(pos, 0.7, 0.8)


func fx_fail(pos: Vector3) -> void:
	_count("fail")
	if not _room():
		return
	var p := burst(pos + Vector3.UP * 1.0, Color(0.55, 0.12, 0.12, 0.6), 18, 1.2, 1.2, 1.6, 0.5, 90.0, 0.4)
	(p.mesh.material as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX


## 天劫：头顶乌云旋涡 → 三道落雷（每道一闪 + 白光） → 突破光柱
func fx_tribulation(pos: Vector3) -> void:
	_count("tribulation")   # 天劫和宗门升阶是里程碑，不受数量上限限制
	var cloud := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(16, 16)
	cloud.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = _cloud_shader
	cloud.material_override = m
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.position = pos + Vector3.UP * 16.0
	add_child(cloud)
	var secs := 3.6
	var tw := create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("p", v), 0.0, 1.0, secs)
	_life(cloud, secs)
	var top := pos + Vector3.UP * 15.5
	for k in 3:
		var t2 := create_tween()
		t2.tween_interval(0.8 + k * 0.6)
		t2.tween_callback(func():
			bolt(top + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), pos + Vector3.UP * 0.3, C_BOLT, 0.35, 0.3 + k * 0.08)
			flash(pos + Vector3.UP * 3.0, Color(0.75, 0.82, 1.0), 5.0 + k * 2.0, 26.0, 0.4)
			shake(0.35 + k * 0.15, 0.4)
			shock(pos, 0.6 + k * 0.2, 0.7)
			burst(pos + Vector3.UP * 0.3, Color(0.8, 0.9, 1.0), 14, 4.0, 0.15, 0.5, 2.0, 80.0, -6.0))
	var t3 := create_tween()
	t3.tween_interval(2.6)
	t3.tween_callback(func(): fx_breakthrough(pos, true))


func fx_sect_level() -> void:
	_count("sect_level")
	var c := Vector3(0, sect.ground(0, 0) if sect != null else 0.0, 0)
	ring(c, 9.0, C_GOLD, 2.4)
	rune(c, 7.0, Color(1.0, 0.82, 0.4), 3.0)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		pillar(c + Vector3(cos(a) * 6.0, 0, sin(a) * 6.0), 0.6, 16.0, C_GOLD, 2.2)
	var p := burst(c + Vector3.UP * 12.0, Color(1.0, 0.6, 0.75), 60, 1.5, 0.55, 4.0, 1.0, 180.0, -1.2)
	p.emission_sphere_radius = 9.0
	shake(0.6, 0.6)
	shock(c, 1.4, 1.2)


# ------------------------------------------------------------ v56 着色器预热 ----
## 在镜头焦点放一组极小、极短的特效（环、柱、粒子、法阵、雷光、飘字、闪光），让手机在进场时就把管线编好。
## 不计入 fired（测试看的是“进场不放特效”）。
func warmup() -> void:
	var c := cam()
	if c == null:
		return
	warmed = true
	var f0 := fired.duplicate()
	var p: Vector3 = c.target
	ring(p, 0.05, C_QI, 0.12)
	pillar(p, 0.02, 0.05, C_QI, 0.12)
	burst(p, C_QI, 1, 0.05, 0.02, 0.12, 0.1)
	var d := burst(p, C_DUST, 1, 0.05, 0.02, 0.12, 0.1)
	if d != null:
		(d.mesh.material as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	rune(p, 0.05, C_QI, 0.12)
	bolt(p, p + Vector3.UP * 0.05, C_BOLT, 0.1, 0.01)
	var l := float_text(p, "灵", Color(1, 1, 1, 0.01))
	if l != null:
		l.scale = Vector3.ONE * 0.01
	flash(p, C_QI, 0.01, 0.5, 0.1)
	if post != null:
		post.warm()
	fired = f0


# ------------------------------------------------------------ R5b 夜景 / 震屏 / 冲击波 ----
func _make_night_fx() -> void:
	fireflies = _particles("Fireflies", 0.16, Color(0.85, 1.0, 0.45), 5.0)
	fireflies.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fireflies.emission_box_extents = Vector3(18, 0.8, 18)
	fireflies.position = Vector3(2, 1.0, 0)
	fireflies.direction = Vector3(1, 0.3, 0)
	fireflies.spread = 180.0
	fireflies.gravity = Vector3(0, 0.05, 0)
	fireflies.initial_velocity_min = 0.1
	fireflies.initial_velocity_max = 0.45
	fireflies.angular_velocity_min = 0.0
	var g := Gradient.new()   # 一明一暗地闪
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	for i in 4:
		g.add_point(0.1 + i * 0.22, Color(1, 1, 1, 1.0))
		g.add_point(0.2 + i * 0.22, Color(1, 1, 1, 0.15))
	fireflies.color_ramp = g
	(fireflies.mesh.material as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fireflies.emitting = false
	lanterns = CPUParticles3D.new()
	lanterns.name = "Lanterns"
	var qm := QuadMesh.new()
	qm.size = Vector2(0.9, 1.35)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = UiTheme.tex("res://art/fx/sky_lantern.png")
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.2)
	m.emission_energy_multiplier = 1.6
	m.disable_fog = true
	qm.material = m
	lanterns.mesh = qm
	lanterns.lifetime = 22.0
	lanterns.preprocess = 12.0
	lanterns.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	lanterns.emission_box_extents = Vector3(16, 1.0, 16)
	lanterns.position = Vector3(2, 2.0, 0)
	lanterns.direction = Vector3.UP
	lanterns.spread = 12.0
	lanterns.gravity = Vector3(0.12, 0.0, 0.05)
	lanterns.initial_velocity_min = 0.8
	lanterns.initial_velocity_max = 1.3
	lanterns.scale_amount_min = 0.8
	lanterns.scale_amount_max = 1.3
	var lg := Gradient.new()
	lg.set_color(0, Color(1, 1, 1, 0.0))
	lg.set_color(1, Color(1, 1, 1, 0.0))
	lg.add_point(0.06, Color(1, 1, 1, 1))
	lg.add_point(0.8, Color(1, 0.9, 0.8, 0.85))
	lanterns.color_ramp = lg
	lanterns.local_coords = false
	lanterns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lanterns.emitting = false
	add_child(lanterns)


## 夜景粒子开关：萤火 = 夜里且不下雨；天灯 = 夜里晴/多云，或灵潮期间
static func night_fx_state(night: bool, wx: String, tide: bool) -> Dictionary:
	var wet := wx == "rain" or wx == "storm" or wx == "snow"
	return {"fireflies": night and not wet, "lanterns": (night and not wet) or (tide and not wet)}


func cam() -> Orbit:
	var vp := get_viewport()
	return vp.get_camera_3d() as Orbit if vp != null else null


func shake(amp: float, secs := 0.45) -> void:
	_count("shake")
	var c := cam()
	if c != null:
		c.shake(amp, secs)


func shock(p: Vector3, k := 1.0, dur := 0.9) -> void:
	_count("shock")
	if post != null and AppSettings.get_b("shake"):
		post.shock_world(get_viewport().get_camera_3d(), p, k, dur)


# ------------------------------------------------------------ R5 新特效 ----
## 法阵：地面上旋转展开、再淡去的阵盘（自绘贴图 art/fx/rune_circle.png）
func rune(pos: Vector3, radius: float, col: Color, secs := 2.4, spin := 1.4) -> MeshInstance3D:
	_count("rune")
	if _rune_tex == null or not _room(1):
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Rune"
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _rune_tex
	m.albedo_color = Color(col.r, col.g, col.b, 0.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.disable_fog = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3.UP * 0.18
	mi.scale = Vector3(0.3, 1.0, 0.3)
	add_child(mi)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE, secs * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 1.0, secs * 0.2)
	tw.tween_property(mi, "rotation:y", spin * secs, secs)
	tw.tween_property(m, "albedo_color:a", 0.0, secs * 0.35).set_delay(secs * 0.65)
	_life(mi, secs)
	return mi


## 飘字（灵光、聚气等）
func float_text(p: Vector3, t: String, col: Color, big := false) -> Label3D:
	_count("text")
	var l := Label3D.new()
	l.text = t
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.8)
	l.outline_size = 10
	l.font_size = 72 if big else 48
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	add_child(l)
	l.position = p
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", p.y + 1.6, 1.1).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)
	return l


## 拾取灵光：连击越高越亮
func fx_orb(p: Vector3, gain: int, combo: int) -> void:
	_count("orb")
	var c := Color(1.0, 0.91, 0.63)
	burst(p, c, 24 + 4 * mini(combo, 8), 3.2, 0.35, 0.9, 3.0, 80.0, -2.0)
	ring(p + Vector3.DOWN * 0.45, 1.6 + 0.2 * mini(combo, 8), Color(1.0, 0.84, 0.42), 0.8)
	var t := ("连击×%d  " % combo if combo > 1 else "") + "灵气 +%d" % gain
	float_text(p + Vector3.UP * 0.4, t, c, combo >= 4)


## 晶簇聚气
func fx_crystal(p: Vector3, gain: int) -> void:
	_count("crystal")
	burst(p + Vector3.UP * 0.8, Color(0.62, 0.95, 1.0), 40, 3.0, 0.4, 1.1, 3.0, 70.0, -1.0)
	ring(p, 2.6, Color(0.56, 0.94, 1.0), 0.9)
	pillar(p, 0.5, 5.0, Color(0.56, 0.94, 1.0), 1.2)
	rune(p, 2.4, Color(0.56, 0.94, 1.0), 1.6, 2.5)
	float_text(p + Vector3.UP * 2.2, "聚气 +%d" % gain, Color(0.68, 0.96, 1.0), true)
	shock(p, 0.6, 0.7)


## 灵潮涌起：大殿前法阵 + 光柱 + 上升灵光
func fx_tide() -> void:
	_count("tide")
	var c := Vector3(0, sect.ground(0, 0) if sect != null else 0.0, 0)
	if runtime != null:
		for b in runtime.state["buildings"]:
			if str(b["type"]) == "hall":
				c = building_pos(b)
				break
	rune(c, 8.0, Color(0.56, 0.94, 1.0), 4.0, 0.8)
	ring(c, 13.0, Color(0.56, 0.94, 1.0), 2.6)
	pillar(c, 1.2, 18.0, Color(0.62, 0.97, 1.0), 2.4)
	var p := burst(c + Vector3.UP * 1.0, Color(0.62, 0.97, 1.0), 70, 2.0, 0.35, 3.0, 5.0, 25.0, 0.6)
	if p != null:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 6.0
	shake(0.3, 0.8)
	shock(c, 1.2, 1.4)


func tide_on() -> bool:
	return runtime != null and runtime.state != null and int(runtime.state.get("_tide", {}).get("on", 0)) == 1


## 每帧：极光淡入淡出、跟着镜头走；灵潮开始的那一刻放一次特效
func _tide_update(delta: float) -> void:
	var on := tide_on()
	if _tide_was == 0 and on:
		fx_tide()
	_tide_was = 1 if on else 0
	tide_k = move_toward(tide_k, 1.0 if on else 0.0, delta * 0.5)
	if sky != null and (tide_k > 0.0 or _aur_last > 0.0):
		var night := 1.0 if SkyLook.sample(sky.day_frac())["is_night"] else 0.0
		sky.set_aurora(tide_k * (0.55 + night * 0.6), _t)
	_aur_last = tide_k


## 雷雨天远处的落雷（不打在岛上）
func ambient_bolt() -> void:
	var a := randf() * TAU
	var r := randf_range(45.0, 80.0)
	var base := Vector3(cos(a) * r, -18.0, sin(a) * r)
	bolt(base + Vector3(randf_range(-6, 6), 55.0, randf_range(-6, 6)), base, C_BOLT, 0.3, 0.6)
	flash(base + Vector3.UP * 30.0, Color(0.7, 0.78, 1.0), 4.0, 120.0, 0.35)
	_count("ambient_bolt")


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("特效", _p0)


func _process_body(delta: float) -> void:
	if not warmed and _t > 0.2:
		warmup()
	_t += delta
	_tide_update(delta)
	if fmod(_t, 1.0) < delta:
		_apply_quality()
		var f := sky.day_frac() if sky != null else 0.45
		var night: bool = SkyLook.sample(f)["is_night"]
		var col := Color(1.0, 0.85, 0.4) if night else C_QI
		motes.color = col
		var wx: String = sky.weather() if sky != null else "clear"
		motes.emitting = wx != "storm" and wx != "rain"
		var nf := night_fx_state(night, wx, tide_on())
		fireflies.emitting = bool(nf["fireflies"])
		lanterns.emitting = bool(nf["lanterns"])
		mist.emitting = wx == "mist" or wx == "rain" or wx == "storm"
	if sky != null and sky.weather() == "storm":
		_bolt_t -= delta
		if _bolt_t <= 0.0:
			_bolt_t = randf_range(3.0, 8.0)
			if _room(2):
				ambient_bolt()
