shader_type spatial;
// v101：势力建筑染色。屋顶 / 墙 / 柱的原贴图先去色，再按势力底色上色（保留贴图明暗与纹理），
// 这样青瓦能染成黑瓦、琉璃黄、粉瓦，而不只是变暗。
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = true;
uniform vec4 base_col : source_color = vec4(1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float amount = 0.85;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal = false;
uniform float rough = 0.8;
uniform vec3 uv_scale = vec3(1.0);

void fragment() {
	vec2 uv = UV * uv_scale.xy;
	vec3 c = base_col.rgb;
	if (has_tex) { c *= texture(albedo_tex, uv).rgb; }
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 dyed = tint.rgb * clamp(l * 2.2, 0.0, 1.6);
	ALBEDO = mix(c, dyed, amount);
	if (has_normal) { NORMAL_MAP = texture(normal_tex, uv).rgb; }
	ROUGHNESS = rough;
}
