class_name SectFx
extends Node3D
## v29 宗门天气与秘境画面：灵雨/雷暴雨丝、飞雪（各一个 CPUParticles3D = 1 次绘制）、秘境入口光环。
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
var rain: CPUParticles3D
var snow: CPUParticles3D
var portal: MeshInstance3D
var _pmat: ShaderMaterial
var _t := 0.0
var _q := ""


func _ready() -> void:
	rain = _emitter("Rain", Vector3(0.05, 1.6, 0.05), Color(0.80, 0.88, 1.0, 0.55), 1.1, 55.0)
	snow = _emitter("Snow", Vector3(0.22, 0.22, 0.22), Color(1, 1, 1, 0.9), 6.0, 5.0)
	snow.spread = 25.0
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


func _emitter(nm: String, size: Vector3, col: Color, life: float, speed: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = nm
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	bm.material = m
	p.mesh = bm
	p.emitting = false
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(70, 1, 70)
	p.position = Vector3(0, 45, 0)
	p.direction = Vector3(0, -1, 0)
	p.spread = 3.0
	p.gravity = Vector3(0, -9.8 if speed > 20.0 else -0.6, 0)
	p.initial_velocity_min = speed * 0.85
	p.initial_velocity_max = speed
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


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
		snow.amount = amount_for(q, 300)
	var wx: String = str(runtime.state.get("wx", "clear")) if runtime != null else "clear"
	rain.emitting = wx == "rain" or wx == "storm"
	snow.emitting = wx == "snow"
	portal.visible = portal_wanted()


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("旧特效", _p0)


func _process_body(delta: float) -> void:
	_t += delta
	if portal.visible:
		_pmat.set_shader_parameter("t", _t)
		portal.rotate_object_local(Vector3.UP, delta * 0.6)
	if fmod(_t, 0.5) < delta:
		update_state()
