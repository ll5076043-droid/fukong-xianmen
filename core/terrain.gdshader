shader_type spatial;
// R2 浮岛材质：ambientCG CC0 PBR 贴图（草 / 杂草地 / 崖壁岩 / 石板路，见 art/terrain/CC0.md）。
// 朝上为草（两种尺度混合去重复 + 大尺度色斑），侧面与岛底为岩（三向投影），
// path_mask（世界坐标 XZ 的灰度图）标出建筑周围与通往大殿的土路。
// 顶点色只作轻微染色（保留原来岛心亮、外沿暗的层次）。detail_on = 0 时退回纯顶点色（低画质）。
uniform float detail_on = 1.0;
uniform float bump = 0.6;
uniform float base_rough = 0.95;
uniform float snow = 0.0;
uniform float wet = 0.0;
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_mask : hint_default_black, filter_linear;
uniform vec4 path_rect = vec4(-160.0, -160.0, 320.0, 320.0); // x0, z0, 宽, 高
uniform float grass_scale = 0.16;
uniform float rock_scale = 0.05;
uniform float dirt_scale = 0.3;
uniform vec3 grass_tint = vec3(1.0, 1.0, 1.0);

varying vec3 v_p;
varying vec3 v_n;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec3 unpack_n(vec3 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

void vertex() {
	v_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 vc = COLOR.rgb;
	vec3 albedo = vc;
	float rough = base_rough;
	vec3 n = normalize(v_n);
	float top = smoothstep(0.5, 0.78, n.y);
	if (detail_on > 0.5) {
		// ---- 岩：三向投影 ----
		vec3 w = pow(abs(n), vec3(5.0));
		w /= (w.x + w.y + w.z + 1e-5);
		vec2 ux = v_p.zy * rock_scale;
		vec2 uy = v_p.xz * rock_scale;
		vec2 uz = v_p.xy * rock_scale;
		vec3 ra = texture(rock_a, ux).rgb * w.x + texture(rock_a, uy).rgb * w.y + texture(rock_a, uz).rgb * w.z;
		vec3 rnx = unpack_n(texture(rock_n, ux).rgb);
		vec3 rny = unpack_n(texture(rock_n, uy).rgb);
		vec3 rnz = unpack_n(texture(rock_n, uz).rgb);
		// 白化法线混合（世界空间）
		vec3 wn_x = vec3(rnx.z * sign(n.x), rnx.y, rnx.x) ;
		vec3 wn_y = vec3(rny.x, rny.z * sign(n.y), rny.y);
		vec3 wn_z = vec3(rnz.x, rnz.y, rnz.z * sign(n.z));
		vec3 rock_wn = normalize(wn_x * w.x + wn_y * w.y + wn_z * w.z + n * 0.4);
		// 岩色：偏冷灰，越往下越暗
		float depth = clamp(-v_p.y / 30.0, 0.0, 1.0);
		vec3 rock_col = ra * mix(vec3(1.0, 1.0, 1.0), vec3(0.55, 0.57, 0.65), depth);

		// ---- 草：两个尺度混合 + 色斑 ----
		vec2 gp = v_p.xz;
		vec3 g1 = texture(grass_a, gp * grass_scale).rgb;
		vec3 g2 = texture(grass_a, gp * grass_scale * 0.31 + vec2(0.37, 0.71)).rgb;
		vec3 g3 = texture(ground_a, gp * grass_scale * 0.5).rgb;
		float mac = vnoise(gp * 0.045) * 0.6 + vnoise(gp * 0.13) * 0.4;
		float patchy = smoothstep(0.55, 0.85, vnoise(gp * 0.07 + 13.0) * 0.7 + vnoise(gp * 0.31) * 0.3);
		vec3 grass_col = mix(mix(g1, g2, 0.35), g3, patchy * 0.7) * grass_tint;
		grass_col *= mix(vec3(0.86, 0.95, 0.78), vec3(1.12, 1.06, 0.86), mac);
		vec3 gn = unpack_n(texture(grass_n, gp * grass_scale).rgb);
		vec3 grass_wn = normalize(vec3(gn.x, gn.z, gn.y) * vec3(1.0, 1.0, 1.0) + vec3(0.0, 0.6, 0.0));

		// ---- 土路 ----
		vec2 muv = (gp - path_rect.xy) / path_rect.zw;
		float pm = texture(path_mask, muv).r;
		float edge_noise = vnoise(gp * 0.9) * 0.35 + vnoise(gp * 3.1) * 0.15;
		float path = smoothstep(0.35, 0.65, pm + edge_noise - 0.25) * top;
		vec3 da = texture(dirt_a, gp * dirt_scale).rgb;
		vec3 dn = unpack_n(texture(dirt_n, gp * dirt_scale).rgb);
		vec3 dirt_wn = normalize(vec3(dn.x, dn.z, dn.y) + vec3(0.0, 0.6, 0.0));

		vec3 ground_col = mix(grass_col, da, path);
		vec3 ground_wn = normalize(mix(grass_wn, dirt_wn, path));
		// 草与岩的过渡带：噪声抖动，避免一条直线
		float tb = clamp(top + (vnoise(v_p.xz * 0.5 + v_p.y) - 0.5) * 0.35 * (1.0 - abs(top * 2.0 - 1.0)), 0.0, 1.0);
		albedo = mix(rock_col, ground_col, tb);
		vec3 wn = normalize(mix(rock_wn, ground_wn, tb));
		// 顶点色轻染（岛心亮、外沿暗）
		float vl = dot(vc, vec3(0.3, 0.59, 0.11));
		albedo *= mix(1.0, clamp(vl / 0.42, 0.7, 1.25), 0.45);
		rough = mix(0.9, mix(0.86, 0.95, path), tb);
		// 世界法线 → 视图法线，按 bump 强度混合
		vec3 vn = normalize((VIEW_MATRIX * vec4(mix(n, wn, clamp(bump * 3.5, 0.0, 1.0)), 0.0)).xyz);
		NORMAL = vn;
	}
	float up = smoothstep(0.35, 0.8, n.y);
	if (snow > 0.001) {
		float big = vnoise(v_p.xz * 0.05);
		float cover = clamp(snow * 0.9 - 0.12 + (big - 0.5) * 2.0, 0.0, 1.0) * up;
		albedo = mix(albedo, vec3(0.60, 0.63, 0.69), cover);
		rough = mix(rough, 0.9, cover);
	}
	if (wet > 0.001) {
		float wk = wet * up * (1.0 - snow);
		albedo *= 1.0 - 0.28 * wk;
		rough = mix(rough, 0.22, wk);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
}
