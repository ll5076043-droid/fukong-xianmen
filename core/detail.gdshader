shader_type spatial;
// v35 细节材质：顶点色仍是底色（保持原配色），再按表面类别叠一层 CC0 灰度细节（Poly Haven 贴图，见 textures/CC0.md）。
// mode 0 = 建筑（模型局部坐标三向投影；按颜色和坡度分瓦、木、石、粉墙）
// mode 1 = 浮岛（世界坐标；朝上为草，侧面为岩）
// detail_on = 0 时完全不采样（低画质）。
uniform int mode = 0;
uniform float detail_on = 1.0;
uniform float strength = 0.45;
uniform bool srgb_in = false;
uniform float bump = 0.6;
uniform float base_rough = 0.85;
// v37 天气：snow 积雪（朝上面变白），wet 雨湿（朝上面变暗、更光滑）
uniform float snow = 0.0;
uniform float wet = 0.0;
uniform sampler2D det_a : hint_default_white, filter_linear_mipmap, repeat_enable; // r 瓦 g 木 b 石
uniform sampler2D det_b : hint_default_white, filter_linear_mipmap, repeat_enable; // r 粉墙 g 岩 b 草

varying vec3 v_p;
varying vec3 v_n;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 tri(sampler2D t, vec3 p, vec3 n, float s) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z + 1e-5);
	return texture(t, p.zy * s).rgb * w.x + texture(t, p.xz * s).rgb * w.y + texture(t, p.xy * s).rgb * w.z;
}

void vertex() {
	if (mode == 1) {
		v_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		v_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	} else {
		v_p = VERTEX;
		v_n = NORMAL;
	}
}

void fragment() {
	vec3 cs = COLOR.rgb;
	vec3 c = srgb_in ? to_linear(cs) : cs;
	float h = 0.5;
	float rough = base_rough;
	if (detail_on > 0.5) {
		vec3 n = normalize(v_n);
		if (mode == 1) {
			vec3 b = tri(det_b, v_p, n, 0.11);
			float top = smoothstep(0.45, 0.75, n.y);
			h = mix(b.g, b.b, top);
		} else {
			float mx = max(cs.r, max(cs.g, cs.b));
			float mn = min(cs.r, min(cs.g, cs.b));
			float sat = mx - mn;
			float lum = dot(cs, vec3(0.3, 0.59, 0.11));
			float ny = abs(n.y);
			float w_roof = smoothstep(0.18, 0.32, ny) * (1.0 - smoothstep(0.9, 0.97, ny));
			float warm = step(cs.b + 0.04, cs.r) * smoothstep(0.12, 0.22, sat) * (1.0 - smoothstep(0.55, 0.7, lum));
			float w_wood = warm * (1.0 - w_roof);
			float grey = 1.0 - smoothstep(0.1, 0.2, sat);
			float w_plaster = grey * smoothstep(0.74, 0.82, lum) * (1.0 - w_roof);
			float w_stone = grey * smoothstep(0.3, 0.4, lum) * (1.0 - smoothstep(0.74, 0.82, lum)) * (1.0 - w_roof);
			vec3 a = tri(det_a, v_p, n, 0.6);
			a.b = 0.5 + (a.b - 0.5) * 0.6;
			float pl = tri(det_b, v_p, n, 0.9).r;
			float wsum = w_roof + w_wood + w_plaster + w_stone;
			float rest = max(0.0, 1.0 - wsum);
			h = (a.r * w_roof + a.g * w_wood + a.b * w_stone + pl * w_plaster + 0.5 * rest) / max(1.0, wsum + rest);
			rough = mix(base_rough, 0.62, w_roof);
		}
		c *= 1.0 + (h - 0.5) * 2.0 * strength;
		// 凹凸：用细节的屏幕导数扰动法线
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhx = dFdx(h);
		float dhy = dFdy(h);
		vec3 r1 = cross(dpdy, NORMAL);
		vec3 r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad * bump);
	}
	vec3 nn = normalize(v_n);
	float up = smoothstep(0.35, 0.8, nn.y);
	if (snow > 0.001) {
		float big = texture(det_b, v_p.xz * 0.013 + vec2(0.37, 0.11)).g;
		float cover = clamp(snow * 0.9 - 0.12 + (big - 0.5) * 2.4 + (h - 0.5) * 0.7, 0.0, 1.0) * up;
		c = mix(c, vec3(0.60, 0.63, 0.69), cover);
		rough = mix(rough, 0.9, cover);
	}
	if (wet > 0.001) {
		float wk = wet * up * (1.0 - snow);
		c *= 1.0 - 0.28 * wk;
		rough = mix(rough, 0.22, wk);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
}
