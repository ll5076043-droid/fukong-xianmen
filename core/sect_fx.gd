class_name SectFx
extends Node3D
## v29 宗门天气与秘境画面：灵雨/雷暴雨丝、飞雪（各一个 CPUParticles3D = 1 次绘制）、秘境入口光环。
## v74：雨改成跟随镜头的近景雨丝（细长柔边、沿速度拉伸、风吹斜落）+ 远处整岛雨幕；雪改成柔边雪片带飘摆；
##      雷暴加闪电（远处折线电光 + 全场冷白闪光，两段闪）。
## 只读 S.wx、待办事件和 S.exp，不改数值、不碰游戏随机数（粒子用引擎自带随机，与游戏随机数无关）。

const PORTAL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform float t = 0.0;
void fragment() {
	vec2 c = UV - vec2(0.5);
	float a = atan(c.y, c.x);
	float s = 0.5 + 0.5 * sin(a * 6.0 + t * 3.0 + UV.x * 10.0);
	ALBEDO = mix(vec3(0.42, 0.26, 0.86), vec3(0.70, 0.86, 1.0), s);
	ALPHA = 0.8 + 0.15 * s;
}
"""

var runtime: GameRuntime
var rain: CPUParticles3D        # 近景雨丝，跟镜头
var rain_far: CPUParticles3D    # 远景雨幕，覆盖全岛
var snow: CPUParticles3D        # 近景雪
var snow_far: CPUParticles3D
var flash: DirectionalLight3D
var bolt: MeshInstance3D
var _bolt_t := 0.0
var _next_bolt := 3.0
var _flash_t := -1.0
var _wx := "clear"
var portal: MeshInstance3D
var _pmat: ShaderMaterial
var _t := 0.0
var _q := ""


func _ready() -> void:
	rain = _rain_emitter("Rain", 22.0, 0.8, Vector2(0.04, 1.2), 0.6)
	rain_far = _rain_emitter("RainFar", 70.0, 1.1, Vector2(0.09, 2.6), 0.32)
	rain_far.position = Vector3(0, 45, 0)
	snow = _snow_emitter("Snow", 22.0, 5.0, 0.11)
	snow_far = _snow_emitter("SnowFar", 70.0, 7.0, 0.26)
	snow_far.position = Vector3(0, 40, 0)
	flash = DirectionalLight3D.new()
	flash.name = "LightningFlash"
	flash.light_color = Color(0.78, 0.84, 1.0)
	flash.light_energy = 0.0
	flash.shadow_enabled = false
	flash.visible = false
	flash.rotation = Vector3(-1.2, 0.4, 0.0)
	add_child(flash)
	bolt = MeshInstance3D.new()
	bolt.name = "Bolt"
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.vertex_color_use_as_albedo = true
	bm.albedo_color = Color(0.85, 0.9, 1.0, 1.0)
	bolt.material_override = bm
	bolt.visible = false
	add_child(bolt)
	var tm := TorusMesh.new()
	tm.inner_radius = 3.0
	tm.outer_radius = 4.2
	tm.rings = 32
	tm.ring_segments = 12
	portal = MeshInstance3D.new()
	portal.name = "Portal"
	portal.mesh = tm
	_pmat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = PORTAL_SHADER
	_pmat.shader = sh
	portal.material_override = _pmat
	portal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	portal.position = Vector3(6, 13, -20)
	portal.rotation = Vector3(PI * 0.5, 0, 0.0)
	portal.visible = false
	add_child(portal)
	update_state()


const RAIN_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.78, 0.84, 0.92, 1.0);
uniform float opacity = 0.4;
void vertex() {
	// 雨丝沿粒子速度方向（粒子 Y 轴），绕该轴转向镜头
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 y = MODEL_MATRIX[1].xyz;
	float len = length(y);
	y = y / max(len, 0.0001);
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - c);
	vec3 x = normalize(cross(y, to_cam));
	vec3 wp = c + x * VERTEX.x + y * VERTEX.y * len;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	float along = UV.y;
	float a = smoothstep(0.0, 0.35, along) * smoothstep(1.0, 0.75, along);
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	a *= edge * edge * opacity * COLOR.a;
	ALBEDO = tint.rgb * (0.9 + 0.25 * along);
	ALPHA = a;
}
"""

const SNOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.96, 0.97, 1.0, 1.0);
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	float ph = fract(sin(dot(c.xz, vec2(12.9898, 78.233))) * 43758.5);
	// 雪片左右飘摆
	c.x += sin(TIME * 1.3 + ph * 6.283) * 0.35;
	c.z += cos(TIME * 1.1 + ph * 6.283) * 0.3;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = smoothstep(1.0, 0.25, length(p)) * COLOR.a;
	ALBEDO = tint.rgb;
	ALPHA = a * 0.9;
}
"""


func _mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _base(nm: String, half: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = nm
	p.emitting = false
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(half, 1.0, half)
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-half - 10, -80, -half - 10), Vector3(half * 2 + 20, 100, half * 2 + 20))
	add_child(p)
	return p


func _rain_emitter(nm: String, half: float, life: float, size: Vector2, opacity: float) -> CPUParticles3D:
	var p := _base(nm, half, life)
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(0, -size.y * 0.5, 0)
	var m := _mat(RAIN_SHADER)
	m.set_shader_parameter("opacity", opacity)
	q.material = m
	p.mesh = q
	p.particle_flag_align_y = true
	p.direction = Vector3(0, -1, 0)
	p.spread = 2.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 24.0
	p.initial_velocity_max = 30.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.12, Color(1, 1, 1, 1.0))
	g.add_point(0.85, Color(1, 1, 1, 1.0))
	p.color_ramp = g
	return p


func _snow_emitter(nm: String, half: float, life: float, size: float) -> CPUParticles3D:
	var p := _base(nm, half, life)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _mat(SNOW_SHADER)
	p.mesh = q
	p.direction = Vector3(0, -1, 0)
	p.spread = 20.0
	p.gravity = Vector3(0, -0.5, 0)
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 2.6
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.1, Color(1, 1, 1, 1.0))
	g.add_point(0.85, Color(1, 1, 1, 1.0))
	p.color_ramp = g
	return p


## 风：雷暴斜得最厉害
static func wind_of(wx: String) -> Vector3:
	return Vector3(6.0, 0.0, 2.0) if wx == "storm" else (Vector3(2.0, 0.0, 0.8) if wx == "rain" else Vector3(0.6, 0.0, 0.3))


static func amount_for(q: String, base: int) -> int:
	return base / 2 if q == "low" else (base * 3 / 2 if q == "high" else base)


func portal_wanted() -> bool:
	if runtime == null:
		return false
	if runtime.state.get("exp") != null:
		return true
	for e in runtime.sim.event_payloads:
		if e.get("id") == "realm":
			return true
	return false


func update_state() -> void:
	var q := AppSettings.get_s("quality")
	if q != _q:
		_q = q
		rain.amount = amount_for(q, 500)
		rain_far.amount = amount_for(q, 500)
		snow.amount = amount_for(q, 450)
		snow_far.amount = amount_for(q, 400)
		_wx = ""
	var wx: String = str(runtime.state.get("wx", "clear")) if runtime != null else "clear"
	var wet := wx == "rain" or wx == "storm"
	if wx != _wx:
		_wx = wx
		var w := wind_of(wx)
		for p in [rain, rain_far]:
			(p as CPUParticles3D).gravity = Vector3(w.x, -9.8, w.z)
			(p as CPUParticles3D).direction = Vector3(w.x * 0.06, -1.0, w.z * 0.06).normalized()
		for p in [snow, snow_far]:
			(p as CPUParticles3D).gravity = Vector3(w.x * 0.15, -0.5, w.z * 0.15)
		rain.amount = amount_for(q, 1100 if wx == "storm" else 700)
	rain.emitting = wet
	rain_far.emitting = wet
	snow.emitting = wx == "snow"
	snow_far.emitting = wx == "snow"
	portal.visible = portal_wanted()


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("旧特效", _p0)


func _process_body(delta: float) -> void:
	_t += delta
	_follow_camera()
	_lightning(delta)
	if portal.visible:
		_pmat.set_shader_parameter("t", _t)
		portal.rotate_object_local(Vector3.UP, delta * 0.6)
	if fmod(_t, 0.5) < delta:
		update_state()


## 近景雨雪跟着镜头走（镜头前方一点、上方），远景留在岛上空
func _follow_camera() -> void:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	var base := cam.global_position + fwd.normalized() * 16.0 if fwd.length() > 0.01 else cam.global_position
	var w := wind_of(_wx)
	rain.global_position = base + Vector3(-w.x * 0.35, 14.0, -w.z * 0.35)
	snow.global_position = base + Vector3(-w.x * 1.5, 9.0, -w.z * 1.5)


## 雷暴闪电：每 4–11 秒一次，两段闪光 + 远处折线电光
func _lightning(delta: float) -> void:
	if _wx != "storm":
		flash.visible = false
		bolt.visible = false
		_flash_t = -1.0
		return
	_next_bolt -= delta
	if _next_bolt <= 0.0:
		_next_bolt = randf_range(4.0, 11.0)
		_flash_t = 0.0
		_make_bolt()
	if _flash_t < 0.0:
		return
	_flash_t += delta
	var e := flash_curve(_flash_t)
	flash.visible = e > 0.01
	flash.light_energy = e * 2.6
	bolt.visible = _flash_t < 0.32 and e > 0.05
	if bolt.visible:
		(bolt.material_override as StandardMaterial3D).albedo_color.a = clampf(e, 0.0, 1.0)
	if _flash_t > 0.7:
		_flash_t = -1.0
		flash.visible = false
		bolt.visible = false


## 闪光曲线：0.06 秒亮起，0.12 秒暗，0.18 秒再闪一下，随后衰减
static func flash_curve(t: float) -> float:
	if t < 0.0:
		return 0.0
	if t < 0.06:
		return t / 0.06
	if t < 0.14:
		return lerpf(1.0, 0.2, (t - 0.06) / 0.08)
	if t < 0.2:
		return lerpf(0.2, 0.85, (t - 0.14) / 0.06)
	return maxf(0.0, 0.85 * (1.0 - (t - 0.2) / 0.5))


func _make_bolt() -> void:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	var c := Vector3.ZERO
	if cam != null:
		var f := -cam.global_basis.z
		f.y = 0.0
		f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
		var side := f.cross(Vector3.UP)
		c = cam.global_position + f * randf_range(90.0, 150.0) + side * randf_range(-60.0, 60.0)
	var top := c + Vector3(0, 90, 0)
	var pts: Array = [top]
	var p := top
	var steps := 14
	for i in steps:
		p += Vector3(randf_range(-5.0, 5.0), -110.0 / steps, randf_range(-5.0, 5.0))
		pts.append(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var to_cam := (cam.global_position - c).normalized() if cam != null else Vector3.BACK
	_ribbon(st, pts, to_cam, 0.9)
	# 一条分叉
	var k := randi_range(4, 8)
	var br: Array = [pts[k]]
	var q: Vector3 = pts[k]
	var dx := randf_range(-1.0, 1.0)
	for i in 5:
		q += Vector3(dx * 4.0 + randf_range(-2, 2), -6.0, randf_range(-2, 2))
		br.append(q)
	_ribbon(st, br, to_cam, 0.5)
	bolt.mesh = st.commit()


static func _ribbon(st: SurfaceTool, pts: Array, to_cam: Vector3, w: float) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var side := (b - a).cross(to_cam).normalized() * w
		var ca := Color(0.92, 0.95, 1.0, 1.0)
		for v in [[a - side, ca], [a + side, ca], [b + side, ca], [a - side, ca], [b + side, ca], [b - side, ca]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
