shader_type spatial;
// R2 建筑 PBR 材质。顶点色仍是底色（琉璃瓦的黄、绿、黛，朱红柱子，白墙，灰石台都保留），
// 按表面类别叠真实贴图的明暗与法线：
//   瓦 = ambientCG RoofingTiles006（筒瓦，取 AO 作明暗），木 = japanese_cedar_planks，
//   石 = japanese_stone_wall，粉墙 = white_plaster_02（Poly Haven），全部 CC0，见 art/archtex/CC0.md。
// 投影：按面法线建切线框，瓦垄顺着坡往下走，墙面木纹竖直，平台面水平铺。
// detail_on = 0 时退回纯顶点色（低画质）。
uniform int mode = 0;
uniform float detail_on = 1.0;
uniform float strength = 0.55;
uniform float bump = 0.6;
uniform float base_rough = 0.85;
uniform float snow = 0.0;
uniform float wet = 0.0;
// 重制 M3：窗光（顶点色 alpha 为 0 的面），夜里由 ArchGen.set_night 推
uniform float win_glow = 0.0;
uniform vec3 win_col = vec3(1.0, 0.64, 0.3);
uniform sampler2D roof_ao : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roof_scale = 0.55;
uniform float wood_scale = 0.45;
uniform float stone_scale = 0.38;
uniform float plaster_scale = 0.3;
// v83：每座建筑各自的瓦色、墙色、木色倍数（BuildTint.apply 设置，默认不变色）
instance uniform vec3 roof_tint = vec3(1.0);
instance uniform vec3 wall_tint = vec3(1.0);
instance uniform vec3 wood_tint = vec3(1.0);

varying vec3 v_p;
varying vec3 v_n;

vec3 unpack_n(vec4 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

float lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void vertex() {
	v_p = VERTEX;
	v_n = NORMAL;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rough = base_rough;
	vec3 n = normalize(v_n);
	if (detail_on > 0.5) {
		vec3 cs = c;
		float mx = max(cs.r, max(cs.g, cs.b));
		float mn = min(cs.r, min(cs.g, cs.b));
		float sat = mx - mn;
		float l = lum(cs);
		float ny = abs(n.y);
		float w_roof = smoothstep(0.18, 0.32, ny) * (1.0 - smoothstep(0.9, 0.97, ny));
		float warm = step(cs.b + 0.03, cs.r) * smoothstep(0.06, 0.16, sat) * (1.0 - smoothstep(0.5, 0.65, l));
		float w_wood = warm * (1.0 - w_roof);
		float grey = 1.0 - smoothstep(0.08, 0.18, sat);
		// 台基（模型下部 1.6 以内的浅灰白面）按石材处理，上部浅色才是粉墙
		float low = 1.0 - smoothstep(1.3, 1.7, v_p.y);
		float light = smoothstep(0.45, 0.6, l);
		float w_plaster = grey * light * (1.0 - low) * (1.0 - w_roof);
		float w_stone = grey * smoothstep(0.08, 0.16, l) * max(1.0 - light, low) * (1.0 - w_roof);
		// 切线框：水平切线 t，b 顺坡向下（墙面上 b 朝上），平顶面用 x / z
		vec3 t = vec3(-n.z, 0.0, n.x);
		float tl = length(t);
		t = tl > 0.15 ? t / tl : vec3(1.0, 0.0, 0.0);
		vec3 b = normalize(cross(n, t));
		vec2 uv = vec2(dot(v_p, t), dot(v_p, b));
		float detail = 1.0;
		vec3 tn = vec3(0.0, 0.0, 1.0);
		float wsum = 0.0;
		if (w_roof > 0.01) {
			vec2 u = uv * roof_scale;
			float ao = texture(roof_ao, u).r;
			detail = mix(detail, 0.3 + ao * 0.85, w_roof);
			tn += (unpack_n(texture(roof_n, u)) - vec3(0, 0, 1)) * w_roof * 2.0;
			wsum += w_roof;
		}
		if (w_wood > 0.01) {
			vec2 u = uv.yx * wood_scale;
			float d = lum(texture(wood_a, u).rgb) / 0.16;
			detail = mix(detail, 0.5 + 0.5 * d, w_wood);
			tn += (unpack_n(texture(wood_n, u)) - vec3(0, 0, 1)) * w_wood * 1.2;
			wsum += w_wood;
		}
		if (w_stone > 0.01) {
			vec2 u = uv * stone_scale;
			float d = lum(texture(stone_a, u).rgb) / 0.19;
			detail = mix(detail, (0.38 + 0.52 * d) * mix(1.0, 0.82, light), w_stone);
			tn += (unpack_n(texture(stone_n, u)) - vec3(0, 0, 1)) * w_stone * 1.8;
			wsum += w_stone;
		}
		if (w_plaster > 0.01) {
			vec2 u = uv * plaster_scale;
			float d = lum(texture(plaster_a, u).rgb) / 0.25;
			detail = mix(detail, 0.65 + 0.35 * d, w_plaster);
			tn += (unpack_n(texture(plaster_n, u)) - vec3(0, 0, 1)) * w_plaster * 0.9;
			wsum += w_plaster;
		}
		c *= mix(1.0, detail, strength / 0.55);
		c *= mix(vec3(1.0), roof_tint, w_roof) * mix(vec3(1.0), wall_tint, w_plaster) * mix(vec3(1.0), wood_tint, w_wood);
		tn = normalize(tn);
		vec3 wn = normalize(t * tn.x + b * tn.y * -1.0 + n * tn.z);
		vec3 mixed = normalize(mix(n, wn, clamp(bump * 4.0, 0.0, 1.0)));
		NORMAL = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(mixed, 0.0))).xyz);
		// 琉璃瓦更亮滑，木漆半光，石与粉墙粗糙
		rough = base_rough;
		rough = mix(rough, 0.38, w_roof);
		rough = mix(rough, 0.55, w_wood);
		rough = mix(rough, 0.9, w_stone + w_plaster);
	}
	float up = smoothstep(0.35, 0.8, n.y);
	if (snow > 0.001) {
		float cover = clamp(snow * 1.1 - 0.1, 0.0, 1.0) * up;
		c = mix(c, vec3(0.62, 0.65, 0.71), cover);
		rough = mix(rough, 0.9, cover);
	}
	if (wet > 0.001) {
		float wk = wet * up * (1.0 - snow);
		c *= 1.0 - 0.22 * wk;
		rough = mix(rough, 0.2, wk);
	}
	ALBEDO = c;
	EMISSION = win_col * win_glow * (1.0 - step(0.5, COLOR.a));
	ROUGHNESS = rough;
}
