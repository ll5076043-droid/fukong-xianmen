shader_type spatial;
// v101 九州大地材质：大图（models/geo/albedo + normal，整片九州一张）决定颜色走向，
// 近处叠 ambientCG CC0 实拍草地 / 杂草地 / 岩石平铺贴图（世界坐标，两种尺度去重复），
// 陡坡与高山用岩石（三向投影），平地用草、杂草地按噪声成片；离镜头越远细节越淡，远看仍是原来的大图。
// 顶点色（城池周围田畴条纹）乘在最后。
uniform sampler2D macro_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D macro_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float macro_n_strength = 1.0;
uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_scale = 0.12;
uniform float rock_scale = 0.045;
uniform float near_d = 120.0;     // 这个距离内细节全开
uniform float far_d = 520.0;      // 超过这个距离只剩大图
uniform float detail_on = 1.0;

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
float lum(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }

void vertex() {
	v_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 macro = texture(macro_a, UV).rgb;
	vec3 mn = texture(macro_n, UV).rgb;
	NORMAL_MAP = mn;
	NORMAL_MAP_DEPTH = macro_n_strength;
	vec3 albedo = macro;
	float dist = length(v_p - CAMERA_POSITION_WORLD);
	float k = (1.0 - smoothstep(near_d, far_d, dist)) * detail_on;
	if (k > 0.001) {
		vec3 n = normalize(v_n);
		float flat_ = smoothstep(0.72, 0.9, n.y);
		vec3 dx = dFdx(v_p);
		vec3 dy = dFdy(v_p);
		vec2 gp = v_p.xz;
		vec3 det = vec3(0.5);
		if (flat_ > 0.001) {
			vec2 guv = gp * grass_scale;
			vec3 g1 = textureGrad(grass_a, guv, dx.xz * grass_scale, dy.xz * grass_scale).rgb;
			vec3 g2 = textureGrad(grass_a, guv * 0.27 + vec2(0.31, 0.77), dx.xz * grass_scale * 0.27, dy.xz * grass_scale * 0.27).rgb;
			vec3 g3 = textureGrad(ground_a, guv * 0.45, dx.xz * grass_scale * 0.45, dy.xz * grass_scale * 0.45).rgb;
			float patchy = smoothstep(0.5, 0.8, vnoise(gp * 0.03 + 7.0) * 0.7 + vnoise(gp * 0.17) * 0.3);
			det = mix(mix(g1, g2, 0.4), g3, patchy * 0.75);
		}
		vec3 rk = vec3(0.5);
		if (flat_ < 0.999) {
			vec3 w = pow(abs(n), vec3(4.0));
			w /= (w.x + w.y + w.z + 1e-5);
			vec3 rx = dx * rock_scale;
			vec3 ry = dy * rock_scale;
			rk = textureGrad(rock_a, v_p.zy * rock_scale, rx.zy, ry.zy).rgb * w.x
				+ textureGrad(rock_a, v_p.xz * rock_scale, rx.xz, ry.xz).rgb * w.y
				+ textureGrad(rock_a, v_p.xy * rock_scale, rx.xy, ry.xy).rgb * w.z;
		}
		vec3 d = mix(rk, det, flat_);
		// 细节只带来明暗与纹理，色相仍随大图（草原绿、黄土、雪线）；平地再向实拍草色靠一点
		vec3 shaded = macro * clamp(d / max(lum(d), 0.05), vec3(0.4), vec3(2.2)) * clamp(lum(d) / 0.38, 0.55, 1.45);
		shaded = mix(shaded, d * (lum(macro) / max(lum(d), 0.05)), 0.35 * flat_);
		albedo = mix(macro, shaded, k);
		if (flat_ > 0.001) {
			vec3 gn = unpack_n(textureGrad(grass_n, gp * grass_scale, dx.xz * grass_scale, dy.xz * grass_scale).rgb);
			NORMAL_MAP = mix(mn, gn * 0.5 + 0.5, k * flat_ * 0.6);
		}
	}
	ALBEDO = albedo * COLOR.rgb;
	ROUGHNESS = 0.93;
}
