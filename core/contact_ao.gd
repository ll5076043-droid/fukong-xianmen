class_name ContactAO
## v115：建筑、树脚下的接触阴影（贴地柔和压暗的方片，半透明黑，透明混合）。
## 移动渲染器没有屏幕空间 AO，阴影贴图又有偏移，房屋与地面交界处显得「浮」；这片压暗把它们按在地上。

const SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float strength = 0.45;
uniform float round_k = 0.35;
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	// 圆角方形距离：中间实、四周 35% 渐隐到全透明
	vec2 q = max(p - vec2(1.0 - round_k), 0.0);
	float r = max(max(p.x, p.y) - (1.0 - round_k), 0.0) * 0.4 + length(q) * 0.6;
	float a = 1.0 - smoothstep(0.0, round_k, r);
	ALBEDO = vec3(0.02, 0.03, 0.04);
	ALPHA = strength * a;
}
"""
static var _mat: ShaderMaterial
static var _mesh: QuadMesh


static func make(size: float, strength := 0.45) -> MeshInstance3D:
	if _mat == null:
		var sh := Shader.new()
		sh.code = SHADER
		_mat = ShaderMaterial.new()
		_mat.shader = sh
		_mesh = QuadMesh.new()
		_mesh.size = Vector2.ONE
		_mesh.orientation = PlaneMesh.FACE_Y
	var mi := MeshInstance3D.new()
	mi.name = "ContactAO"
	mi.mesh = _mesh
	if is_equal_approx(strength, 0.45):
		mi.material_override = _mat
	else:
		var m := _mat.duplicate() as ShaderMaterial
		m.set_shader_parameter("strength", strength)
		mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(size, 1.0, size)
	mi.position = Vector3(0.0, 0.035, 0.0)
	return mi
