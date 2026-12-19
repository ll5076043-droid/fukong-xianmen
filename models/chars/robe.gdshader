shader_type spatial;
// R3 道袍：顶点色 R 袍身、G 滚边，A 为前片程度；UV2 = (静止姿态 x, 腰到领口归一化高度)。
// 交领（左前片压右前片，斜线从领口斜到腰）、领口、腰带在像素里算，边缘干净。
// 颜色是实例参数，外门 / 内门 / 真传各一组。布纹：ambientCG Fabric062（CC0）。
render_mode cull_disabled;
instance uniform vec3 robe_col : source_color = vec3(0.48, 0.62, 0.72);
instance uniform vec3 trim_col : source_color = vec3(0.30, 0.45, 0.60);
instance uniform vec3 sash_col : source_color = vec3(0.35, 0.52, 0.40);
instance uniform vec3 sway = vec3(0.0);
instance uniform float pattern = 0.0;   // v80 CharDress：0 素面 1 下摆云纹带 2 袍身暗条纹 3 袖口宽边点纹   // R14 ClothSway：袍摆惯性位移（模型米）
uniform sampler2D cloth_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloth_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 4.0;

// UV2.y = -5 是袖子；只给腰以下的袍摆加微风，腰、手臂和骨骼不动。
varying float skirt;
void vertex() {
	float h = UV2.y;
	skirt = smoothstep(0.12, 1.85, -h) * step(-3.5, h);
	if (skirt > 0.0) {
		float phase = TIME * 2.2 + dot(MODEL_MATRIX[3].xz, vec2(0.37, 0.21)) + h * 1.6;
		float wave = sin(phase + UV2.x * 5.0);
		VERTEX.xz += vec2(0.029, 0.016) * wave * skirt;
		// 越往下摆越滞后；离地近的下摆略抬，免得拖地穿进地面
		float k = skirt * skirt;
		VERTEX.xz += sway.xz * k;
		VERTEX.y += length(sway.xz) * k * 0.2;
	}
}

void fragment() {
	float x = UV2.x;
	float h = UV2.y;
	float fr = COLOR.a;
	// 两片交领在胸前相接；镜头拉远后用像素宽度淡出细金线。
	float aa = max(0.002, fwidth(x));
	float front = smoothstep(0.55, 0.80, fr);
	float lapel = abs(x - mix(0.123, -0.067, h));
	float under = abs(x - mix(-0.128, 0.068, h));
	float seam = min(lapel, under + max(0.65 - h, 0.0));
	float collar = (1.0 - smoothstep(0.022, 0.022 + aa, seam)) * front * step(0.02, h);
	float neck = smoothstep(0.905, 0.96, h) * (1.0 - 0.66 * front);
	// 腰带
	float sash = (1.0 - smoothstep(0.075, 0.085, abs(h - 0.02))) * step(-1.0, h);
	float trim = max(max(collar, neck), COLOR.g);
	// 下摆晕染与腰带双线，沿静止姿态的 UV 着色，不随骨骼滑动。
	vec3 cloth = mix(robe_col, trim_col * vec3(0.65, 0.95, 0.94), skirt * 0.76);
	vec3 c = mix(cloth, trim_col, trim);
	float border = smoothstep(0.042, 0.064, abs(h - 0.02));
	c = mix(c, mix(sash_col, vec3(0.92, 0.72, 0.37), border * 0.72), sash);
	// 袍摆与袖口使用各自的静止纹理坐标，避免刺绣随动作滑动。
	float cuff = h < -3.5 ? abs(UV.y - 1.855) : abs(UV.y - 4.40);
	float thread = 1.0 - smoothstep(0.012, 0.032, cuff);
	float piping = collar * (1.0 - smoothstep(0.002, 0.004, abs(seam - 0.015)));
	float fade = 1.0 - smoothstep(0.004, 0.015, aa);
	c = mix(c, vec3(0.97, 0.75, 0.40), 0.82 * max(thread, piping) * fade);
	// 前片暗襟与腰封上的菱形玉扣。
	float center = min(UV.x, 3.0 - UV.x);
	float panel = (1.0 - smoothstep(0.105,0.125,center)) * step(-2.2,h) * step(h,-0.04);
	c = mix(c, trim_col, panel * 0.46);
	float gem = abs(x) * 28.0 + abs(h - 0.02) * 13.0;
	float clasp = front * (1.0 - smoothstep(0.93, 1.05, gem));
	c = mix(c, mix(vec3(0.12,0.59,0.52),vec3(0.96,0.74,0.34),smoothstep(0.56,0.72,gem)),clasp);
	// v80：每人不同的衣纹（静止姿态坐标，不随动作滑动），镜头远了随 fade 淡出细节
	if (pattern > 0.5 && pattern < 1.5) {
		// 下摆一圈如意云纹：滚边色的圆弧串
		float hb = (h + 1.80) * 5.5;
		vec2 q = vec2(fract(UV.x * 5.0) - 0.5, hb);
		float ring = abs(length(q - vec2(0.0, 0.15)) - 0.30);
		float cloud = (1.0 - smoothstep(0.035, 0.07, ring)) * step(abs(hb), 0.55) * step(-3.5, h);
		float line = (1.0 - smoothstep(0.012, 0.03, abs(hb + 0.55))) * step(-3.5, h);
		c = mix(c, trim_col, max(cloud, line) * 0.85 * skirt);
	} else if (pattern > 1.5 && pattern < 2.5) {
		// 袍身暗条纹（同色深浅），腰以下更明显
		float st = 0.5 + 0.5 * sin(UV.x * 44.0);
		c *= mix(1.0, 0.90 + 0.10 * st, step(h, 0.9) * (0.4 + 0.6 * skirt));
	} else if (pattern > 2.5) {
		// 袖口宽边 + 下摆宽边，边上一排小点
		float cuffw = h < -3.5 ? (1.0 - smoothstep(0.10, 0.12, abs(UV.y - 1.80))) : 0.0;
		float hem = (1.0 - smoothstep(0.10, 0.12, h + 1.72)) * step(-3.5, h);
		float edge = max(cuffw, hem);
		vec2 dq = vec2(fract(UV.x * 18.0) - 0.5, 0.0);
		float dots = (1.0 - smoothstep(0.18, 0.26, length(dq))) * edge * fade;
		c = mix(c, trim_col, edge * 0.8);
		c = mix(c, vec3(0.95, 0.80, 0.45), dots * 0.7);
	}
	vec2 uv = UV * tile;
	float d = dot(texture(cloth_a, uv).rgb, vec3(0.333));
	// 近景布料避免纹理亮度与背光叠加到纯白，同时保留布纹层次。
	ALBEDO = c * clamp(d / 0.72, 0.90, 1.02);
	NORMAL_MAP = texture(cloth_n, uv).rgb;
	NORMAL_MAP_DEPTH = 0.58;
	ROUGHNESS = mix(0.88, 0.62, max(trim, sash));
	SPECULAR = 0.22;
	BACKLIGHT = c * 0.08;
}
