shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
// v102：围城烟柱（广告牌面片，噪声上卷）。fire 为底部火光强度。
uniform vec4 tint : source_color = vec4(0.16, 0.15, 0.15, 0.9);
uniform float fire = 1.0;
uniform float speed = 0.12;
uniform vec4 fire_col : source_color = vec4(1.0, 0.45, 0.12, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	// 正对镜头的广告牌（从高处俯看时也是一团烟，不会变成一条线）
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * speed;
	float wob = (noise(vec2(uv.y * 3.0 - t * 2.0, 1.7)) - 0.5) * 0.35 * uv.y;
	float x = (uv.x - 0.5 + wob) / mix(0.28, 0.75, 1.0 - uv.y);
	float n = noise(vec2(uv.x * 4.0, uv.y * 5.0 + t * 6.0)) * 0.6 + noise(vec2(uv.x * 9.0, uv.y * 11.0 + t * 9.0)) * 0.4;
	float body = (1.0 - smoothstep(0.2, 1.0, abs(x))) * smoothstep(0.0, 0.08, 1.0 - uv.y) * smoothstep(0.0, 0.25, uv.y);
	float a = body * (0.6 + 0.4 * n) * tint.a;
	vec3 c = tint.rgb;
	float glow = fire * smoothstep(0.75, 1.0, uv.y) * (1.0 - smoothstep(0.0, 0.6, abs(x)));
	c = mix(c, fire_col.rgb * 2.2, glow * (0.6 + 0.4 * n));
	ALBEDO = c;
	ALPHA = clamp(a + glow * 0.6, 0.0, 1.0);
}
