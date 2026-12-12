shader_type spatial;
// R4 灵兽（Quaternius 狼，CC0）：底色 + 毛发明暗（噪声沿身体拉长）+ 背上发光灵纹 + 眼睛发光 + 边缘光；
// 受击时整体泛白（实例参数 hit）。妖王用另一套底色与橙色灵纹。
uniform vec3 base_col : source_color = vec3(0.24, 0.27, 0.34);
uniform vec3 rune_col : source_color = vec3(0.35, 0.9, 1.0);
uniform float rune_on = 1.0;
uniform float eye_glow = 0.0;
uniform sampler2D fur_noise : filter_linear_mipmap, repeat_enable;
instance uniform float hit = 0.0;
varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	// 毛发：物体空间沿身长方向拉长的噪声，侧面投影
	vec2 uv1 = vec2(opos.z * 1.2, opos.y * 6.0);
	vec2 uv2 = vec2(opos.x * 6.0, opos.z * 1.2);
	vec3 an = abs(onrm);
	float n = mix(texture(fur_noise, uv1).r, texture(fur_noise, uv2).r, an.y / (an.x + an.y + 0.001));
	float n2 = texture(fur_noise, uv1 * 3.7).r;
	vec3 c = base_col * (0.72 + 0.5 * n) * (0.85 + 0.3 * n2);
	// 背部更深、腹部更浅
	float up = clamp(onrm.y, -1.0, 1.0);
	c *= mix(1.12, 0.82, up * 0.5 + 0.5);
	// 灵纹：背上与体侧的几道弯纹
	float band = sin(opos.z * 9.0 + sin(opos.y * 5.0) * 1.5);
	float rune = smoothstep(0.82, 0.95, band) * smoothstep(0.1, 0.6, up + 0.3) * rune_on;
	vec3 em = rune_col * rune * 3.0 + rune_col * eye_glow * 3.0;
	ALBEDO = mix(c, vec3(1.0), hit * 0.85);
	EMISSION = em + vec3(1.0) * hit * 0.6;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	RIM = 0.35;
	RIM_TINT = 0.6;
}
