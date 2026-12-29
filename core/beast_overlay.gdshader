shader_type spatial;
// v119 妖兽叠加层：边缘妖气 + 受击泛白（实例参数 hit）
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

instance uniform float hit = 0.0;
uniform vec4 rim_col : source_color = vec4(0.6, 0.45, 1.0, 1.0);
uniform float rim_amt = 0.55;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = rim_col.rgb * f * rim_amt + vec3(1.0, 0.95, 0.85) * hit * 0.75;
}
