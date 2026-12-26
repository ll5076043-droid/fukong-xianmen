shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;
// v102：大陆远景人物 / 马匹（MultiMesh）。顶点色 alpha=1 为道袍，用实例自定义色（INSTANCE_CUSTOM）换成势力袍色；
// alpha=0.5 为腰带滚边，用实例色（COLOR 里的实例色）。其他部位用烘焙时写下的顶点色。
uniform float rim = 0.25;
varying vec3 base_col;

void vertex() {
	vec3 c = COLOR.rgb;
	if (COLOR.a > 0.75) {
		c = INSTANCE_CUSTOM.rgb;
	} else if (COLOR.a > 0.25) {
		c = INSTANCE_CUSTOM.rgb * 0.55 + vec3(0.25, 0.2, 0.1);
	}
	base_col = c;
}

void fragment() {
	ALBEDO = base_col;
	ROUGHNESS = 0.85;
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	EMISSION = base_col * pow(f, 3.0) * rim;
}
