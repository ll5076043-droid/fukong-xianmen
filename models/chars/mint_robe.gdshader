shader_type spatial;
// v94 新弟子模型（mint.gg CC0 古装人物，自绑骨架）：整身一张贴图。
// 道袍配色照用旧的实例参数：贴图里的彩色滚边 / 系带换成 trim_col，浅色衣料按 robe_col 轻染，
// 皮肤、头发、深色靴子保持原色。sway 给袍摆加惯性摆动（模型空间，腰以下渐强）。
render_mode cull_disabled;
instance uniform vec3 robe_col : source_color = vec3(0.92, 0.94, 0.96);
instance uniform vec3 trim_col : source_color = vec3(0.30, 0.45, 0.60);
instance uniform vec3 sash_col : source_color = vec3(0.35, 0.52, 0.40);
instance uniform vec3 sway = vec3(0.0);
instance uniform float pattern = 0.0;
instance uniform float silver = 0.0;
instance uniform float plain = 0.0;   // 重制 M4：外门素衣，衣料染得更深更足，远看和内门白袍分开   // 长老银发：头部深色发丝变银白
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool use_normal = false;
uniform float accent_hue = 0.57;   // 原贴图滚边的色相（男蓝 0.57，女绿 0.36）
uniform float tint_amt = 0.55;

varying float skirt;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

void vertex() {
	skirt = smoothstep(0.85, 0.2, VERTEX.y);
	float k = skirt * skirt;
	VERTEX.xz += sway.xz * k;
	VERTEX.y += length(sway.xz) * k * 0.2;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 hsv = rgb2hsv(c);
	float dh = abs(fract(hsv.x - accent_hue + 0.5) - 0.5);
	// 彩色滚边：色相接近原滚边、饱和度够
	float head = smoothstep(0.35, 0.75, COLOR.r);   // 头发、发带不换色
	float accent = smoothstep(0.10, 0.04, dh) * smoothstep(0.12, 0.25, hsv.y) * smoothstep(0.15, 0.3, hsv.z) * (1.0 - head);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float tl = max(0.05, dot(trim_col, vec3(0.299, 0.587, 0.114)));
	vec3 acc_c = clamp(trim_col * (lum / tl) * 0.85, 0.0, 1.0);
	// 浅色衣料：低饱和、明亮
	float cloth = smoothstep(0.55, 0.75, hsv.z) * (1.0 - smoothstep(0.18, 0.3, hsv.y)) * (1.0 - accent) * (1.0 - head);
	vec3 rc = robe_col / max(0.05, max(robe_col.r, max(robe_col.g, robe_col.b)));
	vec3 col = mix(c, acc_c, accent);
	col = mix(col, c * mix(vec3(1.0), rc, mix(tint_amt, 0.78, plain)) * mix(0.9, 0.76, plain), cloth);
	float hair = max(head, COLOR.g) * (1.0 - smoothstep(0.22, 0.36, hsv.z)) * (1.0 - smoothstep(0.3, 0.55, hsv.y));
	col = mix(col, vec3(0.78, 0.79, 0.80) * (0.55 + 1.6 * lum), hair * silver);
	// 重制 M4：黑发在天光下泛灰像头盔，压暗一点、少反光
	col = mix(col, col * 0.72, hair * (1.0 - silver));
	// 重制 M4：默认镜距（远）时人物轮廓提亮一圈、衣色略提，草地上认得出人；近看不变
	float far = smoothstep(14.0, 38.0, length(VERTEX));
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	EMISSION = (col * 0.6 + vec3(0.22, 0.21, 0.18)) * rim * far * 0.9;
	col *= 1.0 + 0.22 * far;
	ALBEDO = col;
	if (use_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = 0.78;
	SPECULAR = mix(0.35, 0.12, hair);
}
