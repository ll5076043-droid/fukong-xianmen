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
		// 依表面方向跳过不可能出现的材质。原来每个片元都做草、岩、土路的全套采样；
		// 岩壁不再读取草/道路贴图，平坦草面也不再做三向岩石投影。
		// 分支前取世界坐标导数，避免材质边界两侧走不同分支时 mip 层级跳变。
		vec3 dx = dFdx(v_p);
		vec3 dy = dFdy(v_p);
		float tb = top;
		if (top > 0.001 && top < 0.999) {
			float edge = vnoise(v_p.xz * 0.5 + v_p.y);
			tb = clamp(top + (edge - 0.5) * 0.35 * (1.0 - abs(top * 2.0 - 1.0)), 0.0, 1.0);
		}
		vec3 ground_col = vc;
		vec3 ground_wn = n;
		float path = 0.0;
		if (tb > 0.001) {
			vec2 gp = v_p.xz;
			vec2 muv = (gp - path_rect.xy) / path_rect.zw;
			float pm = textureLod(path_mask, muv, 0.0).r;
			// 路缘噪声偏移范围 ±0.25，只有遮罩在 0.10~0.90 内才影响结果。
			if (pm >= 0.90) {
				path = top;
			} else if (pm > 0.10) {
				float edge_noise = vnoise(gp * 0.9) * 0.35 + vnoise(gp * 3.1) * 0.15;
				path = smoothstep(0.35, 0.65, pm + edge_noise - 0.25) * top;
			}
			if (path < 1.0) {
				vec2 guv = gp * grass_scale;
				vec2 gx = dx.xz * grass_scale;
				vec2 gy = dy.xz * grass_scale;
				vec3 g1 = textureGrad(grass_a, guv, gx, gy).rgb;
				vec3 g2 = textureGrad(grass_a, guv * 0.31 + vec2(0.37, 0.71), gx * 0.31, gy * 0.31).rgb;
				vec3 g3 = textureGrad(ground_a, guv * 0.5, gx * 0.5, gy * 0.5).rgb;
				float mac = vnoise(gp * 0.045) * 0.6 + vnoise(gp * 0.13) * 0.4;
				float patchy = smoothstep(0.55, 0.85, vnoise(gp * 0.07 + 13.0) * 0.7 + vnoise(gp * 0.31) * 0.3);
				ground_col = mix(mix(g1, g2, 0.35), g3, patchy * 0.7) * grass_tint;
				// 重制 M1：压低草面黄绿噪点——大块明暗起伏收窄、整体略降饱和，让屋瓦与木柱成为焦点
				ground_col *= mix(vec3(0.90, 0.96, 0.86), vec3(1.06, 1.04, 0.92), mac);
				ground_col = mix(vec3(dot(ground_col, vec3(0.3, 0.59, 0.11))), ground_col, 0.84);
				// v101：岛面地貌（丹霞、霜雪、花海……）按顶点色相对默认草色的偏移染色；默认青草岛 tint≈1 不变
				vec3 vt = clamp(vc / vec3(0.36, 0.54, 0.25), vec3(0.35), vec3(2.6));
				ground_col *= mix(vec3(1.0), vt, 0.8);
				vec3 gn = unpack_n(textureGrad(grass_n, guv, gx, gy).rgb);
				ground_wn = normalize(gn.xzy + vec3(0.0, 0.6, 0.0));
			}
			if (path > 0.0) {
				vec2 duv = gp * dirt_scale;
				vec3 da = textureGrad(dirt_a, duv, dx.xz * dirt_scale, dy.xz * dirt_scale).rgb;
				vec3 dn = unpack_n(textureGrad(dirt_n, duv, dx.xz * dirt_scale, dy.xz * dirt_scale).rgb);
				ground_col = mix(ground_col, da, path);
				ground_wn = normalize(mix(ground_wn, normalize(dn.xzy + vec3(0.0, 0.6, 0.0)), path));
			}
		}
		vec3 rock_col = vc;
		vec3 rock_wn = n;
		if (tb < 0.999) {
			vec3 w = pow(abs(n), vec3(5.0));
			w /= (w.x + w.y + w.z + 1e-5);
			vec2 ux = v_p.zy * rock_scale;
			vec2 uy = v_p.xz * rock_scale;
			vec2 uz = v_p.xy * rock_scale;
			// 颜色和法线共享三向权重，斜面不在两套投影之间硬切。
			vec3 rx = dx * rock_scale;
			vec3 ry = dy * rock_scale;
			rock_col = textureGrad(rock_a, ux, rx.zy, ry.zy).rgb * w.x
				+ textureGrad(rock_a, uy, rx.xz, ry.xz).rgb * w.y
				+ textureGrad(rock_a, uz, rx.xy, ry.xy).rgb * w.z;
			vec3 nx = unpack_n(textureGrad(rock_n, ux, rx.zy, ry.zy).rgb);
			vec3 ny = unpack_n(textureGrad(rock_n, uy, rx.xz, ry.xz).rgb);
			vec3 nz = unpack_n(textureGrad(rock_n, uz, rx.xy, ry.xy).rgb);
			rock_wn = normalize(vec3(nx.z * sign(n.x), nx.y, nx.x) * w.x
				+ vec3(ny.x, ny.z * sign(n.y), ny.y) * w.y
				+ vec3(nz.x, nz.y, nz.z * sign(n.z)) * w.z + n * 0.4);
			float depth = clamp(-v_p.y / 30.0, 0.0, 1.0);
			rock_col *= mix(vec3(1.0), vec3(0.55, 0.57, 0.65), depth);
			// 重制 M1：崖壁分层的顶点色（顶缘苔土、岩缝暗、底岩冷）也作用到岩石贴图上
			rock_col *= mix(vec3(1.0), clamp(vc / max(dot(vc, vec3(0.3333)), 0.05), vec3(0.6), vec3(1.5)), 0.5);
		}
		albedo = mix(rock_col, ground_col, tb);
		vec3 wn = normalize(mix(rock_wn, ground_wn, tb));
		float vl = dot(vc, vec3(0.3, 0.59, 0.11));
		albedo *= mix(1.0, clamp(vl / 0.42, 0.55, 1.3), mix(0.75, 0.45, tb));
		rough = mix(0.9, mix(0.86, 0.95, path), tb);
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
