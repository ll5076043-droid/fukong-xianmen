shader_type spatial;
// v60 灵兽园瑞兽（Quaternius 鹿 Stag，CC0，自改材质）：
// 身上青玉鳞片（物体空间六边形鳞，每片边缘描金、中心微亮）、腹部金白渐变、
// 金角自发光、眼睛发光、蹄子暗金、边缘光；鳞片上有缓慢流过的灵光。
uniform int part = 0; // 0 主体 1 腹部 2 角与蹄 3 鼻 4 眼
uniform vec3 body_col : source_color = vec3(0.10, 0.34, 0.31);
uniform vec3 belly_col : source_color = vec3(0.86, 0.76, 0.56);
uniform vec3 gold_col : source_color = vec3(0.95, 0.70, 0.28);
uniform vec3 qi_col : source_color = vec3(0.55, 1.0, 0.92);
uniform float scale_k = 900.0;
instance uniform float glow = 1.0;
varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

// 六边形网格：返回到最近中心的距离（0 中心 到 0.5 边）
vec2 hexd(vec2 p) {
	vec2 r = vec2(1.0, 1.732);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = p - g;
	return vec2(length(g), fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.55));
}

void fragment() {
	vec3 an = abs(onrm);
	// 侧面用 yz，背面用 xy，按法线混合
	// 绑定空间：z 向上，y 为身长（头在 -y）
	vec2 p1 = vec2(opos.y, opos.z) * scale_k;
	vec2 p2 = vec2(opos.x, opos.y) * scale_k;
	vec2 h1 = hexd(p1);
	vec2 h2 = hexd(p2);
	float wy = an.z / (an.x + an.z + 0.001);
	float d = mix(h1.x, h2.x, wy);
	float rnd = mix(h1.y, h2.y, wy);
	float edge = smoothstep(0.42, 0.5, d);
	float up = clamp(onrm.z * 0.5 + 0.5, 0.0, 1.0);
	float t = TIME;
	float flow = smoothstep(0.88, 1.0, sin(opos.y * 160.0 + t * 1.6 + rnd * 0.8));
	vec3 c;
	vec3 em = vec3(0.0);
	float rough = 0.55;
	float metal = 0.0;
	if (part == 0) {
		vec3 dark = body_col * 0.55;
		c = mix(body_col * (0.9 + 0.2 * rnd), dark, smoothstep(0.05, 0.47, d) * 0.6);
		c = mix(c, gold_col * 0.7, edge * 0.35);
		c = mix(belly_col * 0.9, c, smoothstep(0.25, 0.55, up));
		em = qi_col * flow * (1.0 - edge) * 0.6 * glow + gold_col * edge * 0.08 * glow;
		rough = mix(0.38, 0.6, edge);
		metal = edge * 0.6;
	} else if (part == 1) {
		c = belly_col * (0.9 + 0.15 * rnd);
		c = mix(c, gold_col, edge * 0.4);
		rough = 0.6;
	} else if (part == 2) {
		c = gold_col;
		float tip = smoothstep(0.006, 0.02, length(opos));
		em = gold_col * (0.35 + 0.9 * tip) * glow + qi_col * tip * 0.4 * glow;
		rough = 0.3;
		metal = 0.8;
	} else if (part == 3) {
		c = vec3(0.12, 0.08, 0.06);
		rough = 0.4;
	} else {
		c = vec3(0.05);
		em = qi_col * 2.5 * glow;
		rough = 0.2;
	}
	ALBEDO = c;
	EMISSION = em;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.45;
	RIM = 0.45;
	RIM_TINT = 0.5;
}
