class_name OrbLook
extends RefCounted
## v74 灵气团：不再是实心小球。
## · 灵核：小而亮的内核，菲涅尔边缘发光，内部流动噪纹；
## · 气晕：朝向镜头的柔光晕，缓慢旋转的漩涡纹，呼吸明暗；
## · 灵丝：绕核盘旋、向内收拢的光点（近景才有）。
## 全部不投影、不受光，叠加混合。

static var _core_mesh: SphereMesh
static var _halo_mesh: QuadMesh
static var _mote_mesh: QuadMesh


const CORE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec4 col : source_color = vec4(0.55, 0.95, 0.9, 1.0);
uniform vec4 hot : source_color = vec4(0.95, 1.0, 0.98, 1.0);
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	float fr = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 q = UV * vec2(6.0, 3.0) + vec2(TIME * 0.35, -TIME * 0.22);
	float flow = n2(q) * 0.6 + n2(q * 2.3 + 4.0) * 0.4;
	float centre = pow(1.0 - fr, 3.0);
	// 内部是流动的气，不是实心球：中心淡、边缘亮，噪纹决定明暗
	vec3 c = mix(col.rgb, hot.rgb, centre * 0.6) * (0.18 + 0.55 * flow * flow);
	c += col.rgb * pow(fr, 2.0) * 0.9;
	ALBEDO = c * (0.85 + 0.15 * sin(TIME * 2.1));
}
"""

const HALO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color = vec4(0.45, 0.9, 0.86, 1.0);
instance uniform float seed = 0.0;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p){ vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void vertex() {
	// 朝向镜头（保留缩放）
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz),0,0,0), vec4(0,length(MODEL_MATRIX[1].xyz),0,0), vec4(0,0,length(MODEL_MATRIX[2].xyz),0), vec4(0,0,0,1));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME + seed * 7.0;
	// 旋涡：角度随半径扭转
	float sw = a + r * 3.2 - t * 0.6;
	float arms = n2(vec2(sw * 1.6, r * 3.0 - t * 0.3)) * 0.7 + n2(vec2(sw * 3.1 + 2.0, r * 6.0)) * 0.3;
	float glow = exp(-r * r * 14.0) * 0.55 + exp(-r * 3.6) * 0.22;
	float ring = smoothstep(1.0, 0.0, abs(r - 0.38) * 4.0) * smoothstep(0.35, 0.8, arms);
	float breathe = 0.82 + 0.18 * sin(t * 1.7);
	float v = (glow + ring * 0.9) * breathe * smoothstep(1.0, 0.6, r);
	ALBEDO = col.rgb * v;
}
"""

const MOTE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color = vec4(0.7, 1.0, 0.95, 1.0);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float v = exp(-dot(p, p) * 5.0);
	ALBEDO = col.rgb * COLOR.rgb * v * COLOR.a;
}
"""


static func _mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


static func meshes() -> void:
	if _core_mesh != null:
		return
	_core_mesh = SphereMesh.new()
	_core_mesh.radius = 0.2
	_core_mesh.height = 0.4
	_core_mesh.radial_segments = 24
	_core_mesh.rings = 12
	_core_mesh.material = _mat(CORE_SHADER)
	_halo_mesh = QuadMesh.new()
	_halo_mesh.size = Vector2(1.9, 1.9)
	_halo_mesh.material = _mat(HALO_SHADER)
	_mote_mesh = QuadMesh.new()
	_mote_mesh.size = Vector2(0.15, 0.15)
	_mote_mesh.material = _mat(MOTE_SHADER)


## 造一团灵气（根节点名由调用方设）。motes=false 时省掉灵丝（低画质）。
static func make(seed: int, motes: bool) -> Node3D:
	meshes()
	var root := Node3D.new()
	var core := MeshInstance3D.new()
	core.name = "Core"
	core.mesh = _core_mesh
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	halo.mesh = _halo_mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	halo.set_instance_shader_parameter("seed", float(seed % 97) * 0.13)
	if motes:
		var p := CPUParticles3D.new()
		p.name = "Motes"
		p.mesh = _mote_mesh
		p.amount = 22
		p.lifetime = 2.4
		p.preprocess = 2.4
		p.local_coords = true
		p.randomness = 0.5
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		p.emission_sphere_radius = 0.95
		p.direction = Vector3.ZERO
		p.spread = 180.0
		p.gravity = Vector3.ZERO
		p.initial_velocity_min = 0.0
		p.initial_velocity_max = 0.05
		p.orbit_velocity_min = 0.25
		p.orbit_velocity_max = 0.45
		p.radial_accel_min = -0.75
		p.radial_accel_max = -0.45
		p.tangential_accel_min = 0.4
		p.tangential_accel_max = 0.9
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.4
		var g := Gradient.new()
		g.set_color(0, Color(0.7, 1.0, 0.95, 0.0))
		g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
		g.add_point(0.25, Color(0.75, 1.0, 0.96, 1.0))
		g.add_point(0.8, Color(1.0, 1.0, 0.92, 0.7))
		p.color_ramp = g
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.seed = seed
		root.add_child(p)
	return root
