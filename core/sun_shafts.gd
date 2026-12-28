class_name SunShafts
extends Node3D
## v115：晨昏的假体积光柱。几片沿光线方向的加法半透明面片，绕光轴转向镜头；只在太阳低（golden>0）且晴天时出现。

const N := 7
const SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.8, 0.55, 1.0);
uniform float amt = 0.0;
uniform float seed = 0.0;
uniform float t = 0.0;
void fragment() {
	float along = pow(sin(3.14159 * UV.y), 1.6);
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	across = across * across * (3.0 - 2.0 * across);
	float flick = 0.75 + 0.25 * sin(t * 0.35 + seed * 6.0 + UV.y * 3.0);
	ALBEDO = col.rgb;
	ALPHA = clamp(amt * along * across * flick, 0.0, 1.0);
}
"""
var cards: Array = []
var mats: Array = []
var amt := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7151
	var sh := Shader.new()
	sh.code = SHADER
	for i in N:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(_rng.randf_range(3.5, 8.0), _rng.randf_range(55.0, 80.0))
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("seed", float(i) / float(N))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("off", Vector3(lerpf(-30.0, 30.0, float(i) / float(N - 1)) + _rng.randf_range(-3.0, 3.0), _rng.randf_range(2.0, 12.0), _rng.randf_range(-10.0, 10.0)))
		mi.set_meta("w", _rng.randf_range(0.6, 1.0))
		mi.visible = false
		add_child(mi)
		cards.append(mi)
		mats.append(m)


## d：指向太阳的方向；c：阳光颜色；g：晨昏程度 0..1
func update(d: Vector3, c: Color, g: float) -> void:
	amt = g
	var on := g > 0.01 and visible
	for mi in cards:
		(mi as MeshInstance3D).visible = on
	if not on:
		return
	_t += get_process_delta_time()
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var axis := d.normalized()
	var hz := Vector3(axis.x, 0.0, axis.z)
	if hz.length() < 0.01:
		hz = Vector3.FORWARD
	hz = hz.normalized()
	var perp := Vector3.UP.cross(hz).normalized()
	for i in cards.size():
		var mi: MeshInstance3D = cards[i]
		var o: Vector3 = mi.get_meta("off")
		var pos := perp * o.x + Vector3.UP * o.y + hz * o.z
		# 面片长边沿光轴；绕光轴转向镜头，侧面看时淡出不露边
		var to_cam := (cam.global_position - (global_position + pos)) if cam != null else Vector3.BACK
		var n := (to_cam - axis * to_cam.dot(axis))
		if n.length() < 0.01:
			n = perp
		n = n.normalized()
		var xb := axis.cross(n).normalized()
		mi.transform = Transform3D(Basis(xb, axis, n), pos)
		var face := absf(n.dot(to_cam.normalized())) if cam != null else 1.0
		var m: ShaderMaterial = mats[i]
		m.set_shader_parameter("col", c.lerp(Color(1.0, 0.82, 0.6), 0.3))
		m.set_shader_parameter("amt", g * 0.22 * float(mi.get_meta("w")) * face)
		m.set_shader_parameter("t", _t)
