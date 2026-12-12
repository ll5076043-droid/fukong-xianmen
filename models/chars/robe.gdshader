shader_type spatial;
// R3 道袍：顶点色 R 袍身、G 滚边，A 为前片程度；UV2 = (静止姿态 x, 腰到领口归一化高度)。
// 交领（左前片压右前片，斜线从领口斜到腰）、领口、腰带在像素里算，边缘干净。
// 颜色是实例参数，外门 / 内门 / 真传各一组。布纹：ambientCG Fabric062（CC0）。
render_mode cull_disabled;
instance uniform vec3 robe_col : source_color = vec3(0.48, 0.62, 0.72);
instance uniform vec3 trim_col : source_color = vec3(0.30, 0.45, 0.60);
instance uniform vec3 sash_col : source_color = vec3(0.35, 0.52, 0.40);
uniform sampler2D cloth_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloth_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 4.0;

void fragment() {
	float x = UV2.x;
	float h = UV2.y;
	float fr = COLOR.a;
	float aa = 0.006;
	// 交领斜线
	float line_x = mix(0.11, -0.05, clamp(h, 0.0, 1.0));
	float collar = (1.0 - smoothstep(0.022, 0.022 + aa, abs(x - line_x))) * smoothstep(0.55, 0.8, fr) * step(0.12, h);
	// 领口一圈
	float neck = smoothstep(0.955, 0.965, h) * step(h, 1.5);
	// 腰带
	float sash = (1.0 - smoothstep(0.075, 0.085, abs(h - 0.02))) * step(-1.0, h);
	float trim = max(max(collar, neck), COLOR.g);
	vec3 c = mix(robe_col, trim_col, trim);
	c = mix(c, sash_col, sash);
	vec2 uv = UV * tile;
	float d = dot(texture(cloth_a, uv).rgb, vec3(0.333));
	ALBEDO = c * mix(1.0, d / 0.72, 0.35);
	NORMAL_MAP = texture(cloth_n, uv).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = mix(0.85, 0.55, max(trim, sash));
	SPECULAR = 0.3;
	BACKLIGHT = c * 0.2;
}
