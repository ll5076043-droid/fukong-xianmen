shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
// v109：天裂。绕竖轴转向镜头的面片：中间一道曲折亮缝，外圈紫焰与黑晕翻涌。
uniform float open = 1.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1) * 0.3 + noise(p * 4.3) * 0.15; }

void vertex() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 fw = normalize(vec3(cam.x - o.x, 0.0, cam.z - o.z));
	vec3 rt = normalize(cross(vec3(0.0, 1.0, 0.0), fw));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 wp = o + rt * VERTEX.x * sx + vec3(0.0, 1.0, 0.0) * VERTEX.y * sy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

void fragment() {
	float t = TIME;
	vec2 uv = UV;
	float x = uv.x;
	// 裂口走向：斜着的折线（锯齿）+ 噪声抖动
	float zig = (abs(fract(x * 2.3 + seed * 0.1) - 0.5) * 2.0 - 0.5) * 0.22;
	float line = 0.5 + (x - 0.5) * 0.55 + zig + (fbm(vec2(x * 5.0 + seed, 0.0)) - 0.5) * 0.12 + (noise(vec2(x * 18.0 + seed, t * 0.8)) - 0.5) * 0.025;
	float d = abs(uv.y - line);
	float taper = smoothstep(0.0, 0.22, x) * smoothstep(0.0, 0.22, 1.0 - x);
	float w = (0.006 + 0.07 * pow(taper, 1.3)) * open;
	float flame = fbm(vec2(x * 7.0, uv.y * 5.0 - t * 0.6) + seed);
	// 裂口里：深紫黑的虚空，有暗涡与星点
	float inside = 1.0 - smoothstep(w * 0.75, w, d);
	float swirl = fbm(vec2(x * 12.0 + t * 0.3, uv.y * 12.0 - t * 0.2) + seed);
	vec3 voidc = mix(vec3(0.02, 0.0, 0.04), vec3(0.35, 0.03, 0.45), swirl * swirl);
	voidc += vec3(1.0, 0.7, 1.0) * step(0.985, hash(floor(uv * 160.0))) * 0.8;
	// 裂口边缘：白紫亮边
	float edge = (1.0 - smoothstep(0.0, 0.012 + 0.01 * taper, abs(d - w))) * step(0.001, open);
	// 外圈：紫焰翻涌，再外一圈黑晕
	float halo = (1.0 - smoothstep(w, w + 0.22 * taper * open + 0.001, d)) * (0.5 + 0.5 * flame);
	float dark = (1.0 - smoothstep(w, w + 0.42 * taper * open + 0.001, d)) * taper;
	vec3 c = mix(vec3(0.03, 0.0, 0.05), vec3(0.62, 0.12, 0.95) * 1.5, halo);
	c = mix(c, voidc, inside);
	c = mix(c, vec3(1.0, 0.85, 1.0) * 2.4, edge);
	float flick = 0.88 + 0.12 * sin(t * 6.0 + x * 11.0);
	ALBEDO = c * flick;
	ALPHA = clamp(max(max(inside, edge), max(halo * 0.85, dark * 0.5)), 0.0, 1.0) * taper;
}
