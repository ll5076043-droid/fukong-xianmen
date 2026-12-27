shader_type spatial;
render_mode cull_back, diffuse_burley, specular_disabled;
// v109：域外魔物（MultiMesh 魔兵、魔狼，及盘旋的魔蛟）。烘焙色压成灰紫，袍处用实例色；边缘透紫光，身上暗火一明一灭。
uniform vec4 glow : source_color = vec4(0.72, 0.18, 1.0, 1.0);
uniform float rim = 1.6;
uniform float use_custom = 1.0;
varying vec3 base_col;
varying float ph;

void vertex() {
	vec3 c = COLOR.rgb;
	if (use_custom > 0.5 && COLOR.a > 0.75) {
		c = INSTANCE_CUSTOM.rgb;
	} else {
		c = mix(c, vec3(0.13, 0.09, 0.16), 0.78);
	}
	base_col = c;
	ph = float(INSTANCE_ID) * 1.37;
}

void fragment() {
	ALBEDO = base_col;
	ROUGHNESS = 0.9;
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float pulse = 0.65 + 0.35 * sin(TIME * 3.1 + ph);
	EMISSION = glow.rgb * (pow(f, 2.5) * rim * pulse + 0.08 * pulse);
}
