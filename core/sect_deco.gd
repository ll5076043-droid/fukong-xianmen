class_name SectDeco
extends RefCounted
## v26 依附浮岛的景物：外沿花草（MultiMesh）、木质灵桥（所有桥合成一个网格）、主峰瀑布（着色器条带）。

const FALL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float t = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 uv = UV;
	float s = n(vec2(uv.x * 9.0, uv.y * 3.0 - t * 2.2)) * 0.6 + n(vec2(uv.x * 23.0, uv.y * 7.0 - t * 3.1)) * 0.4;
	float edge = smoothstep(0.0, 0.18, uv.x) * smoothstep(1.0, 0.82, uv.x);
	float fade = smoothstep(1.0, 0.55, uv.y) * smoothstep(0.0, 0.04, uv.y);
	ALBEDO = mix(vec3(0.50, 0.72, 0.90), vec3(0.96, 0.99, 1.0), s);
	ALPHA = clamp((0.55 + s * 0.45) * edge * fade, 0.0, 1.0);
}
"""


static func _box(st: SurfaceTool, c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, he: Vector3, col: Color) -> void:
	var X := ax * he.x
	var Y := ay * he.y
	var Z := az * he.z
	var p := func(sx: float, sy: float, sz: float) -> Vector3: return c + X * sx + Y * sy + Z * sz
	IslandGen.quad(st, p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), ay, col)
	IslandGen.quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), -ay, col.darkened(0.25))
	IslandGen.quad(st, p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(1, -1, 1), ax, col.darkened(0.08))
	IslandGen.quad(st, p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(-1, -1, 1), -ax, col.darkened(0.08))
	IslandGen.quad(st, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), az, col.darkened(0.04))
	IslandGen.quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), -az, col.darkened(0.04))


## 从 a 到 b 的一座灵桥：木板 + 两侧立柱 + 扶绳，中间略下垂
static func bridge(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var L := a.distance_to(b)
	var n := maxi(2, int(ceil(L / 0.9)))
	var sag := L * 0.045
	var pt := func(t: float) -> Vector3: return a.lerp(b, t) + Vector3.DOWN * sag * sin(PI * t)
	var flat := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var side := flat.cross(Vector3.UP).normalized()
	var posts: Array = []
	for i in n + 1:
		var t := float(i) / float(n)
		var p: Vector3 = pt.call(t)
		var p2: Vector3 = pt.call(minf(1.0, t + 0.02))
		var p1: Vector3 = pt.call(maxf(0.0, t - 0.02))
		var fwd := (p2 - p1).normalized()
		var up := side.cross(fwd).normalized()
		if up.y < 0.0:
			up = -up
		var col := Color(0.55, 0.38, 0.22) if i % 2 == 0 else Color(0.49, 0.33, 0.19)
		_box(st, p, side, up, fwd, Vector3(1.25, 0.09, 0.3), col)
		if i % 4 == 0 or i == n:
			for s in [-1.0, 1.0]:
				var base: Vector3 = p + side * s * 1.2
				_box(st, base + Vector3.UP * 0.5, side, Vector3.UP, fwd, Vector3(0.07, 0.55, 0.07), Color(0.36, 0.24, 0.14))
				posts.append([s, base + Vector3.UP * 1.0])
	var rope := Color(0.80, 0.70, 0.50)
	for s in [-1.0, 1.0]:
		var prev: Variant = null
		for e in posts:
			if e[0] != s:
				continue
			var q: Vector3 = e[1]
			if prev != null:
				var pv: Vector3 = prev
				var m := (pv + q) * 0.5 + Vector3.DOWN * 0.12
				var f := (q - pv)
				var len := f.length()
				f = f.normalized()
				var u := side.cross(f).normalized()
				if u.y < 0.0:
					u = -u
				_box(st, m, side, u, f, Vector3(0.035, 0.035, len * 0.5), rope)
			prev = q


static func bridge_ends(rim_a: PackedVector3Array, rim_b: PackedVector3Array, cen_a: Vector3, cen_b: Vector3) -> Array:
	var best := INF
	var pa := Vector3.ZERO
	var pb := Vector3.ZERO
	for x in rim_a:
		for y in rim_b:
			var d := x.distance_squared_to(y)
			if d < best:
				best = d
				pa = x
				pb = y
	pa = pa.lerp(Vector3(cen_a.x, pa.y, cen_a.z), 0.06)
	pb = pb.lerp(Vector3(cen_b.x, pb.y, cen_b.z), 0.06)
	return [pa + Vector3.UP * 0.05, pb + Vector3.UP * 0.05]


static func tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := float(i) / 3.0 * PI
		var d := Vector3(cos(a), 0, sin(a)) * 0.35
		var n := d.cross(Vector3.UP).normalized()
		IslandGen.tri(st, -d, d, Vector3(0, 0.7, 0), n, Color.WHITE)
		IslandGen.tri(st, -d, d, Vector3(0, 0.7, 0), -n, Color.WHITE)
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	m.surface_set_material(0, mat)
	return m


static func tufts(rims: Array, cens: Array) -> MultiMeshInstance3D:
	var pts: Array = []
	for i in rims.size():
		var rim: PackedVector3Array = rims[i]
		var c: Vector3 = cens[i]
		for j in rim.size():
			if j % 2:
				continue
			var p: Vector3 = rim[j].lerp(Vector3(c.x, rim[j].y, c.z), 0.04 + IslandGen.h2(j, i, 2) * 0.05)
			pts.append(p)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Flora.scan_bundle("grass_medium_01", ["mid_b", "small_a", "mid_c"], 3.2, 0.3, 11)
	mm.instance_count = pts.size()
	var cols := [Color(0.40, 0.62, 0.28), Color(0.52, 0.70, 0.33), Color(0.93, 0.62, 0.72), Color(0.98, 0.88, 0.48), Color(0.36, 0.56, 0.25)]
	for i in pts.size():
		var p: Vector3 = pts[i]
		var hsh := IslandGen.h2(p.x, p.z, 4)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, hsh * TAU).scaled(Vector3.ONE * (0.8 + hsh * 0.9)), p + Vector3.UP * 0.05))
		mm.set_instance_color(i, cols[int(hsh * 997.0) % cols.size()])
	var mi := MultiMeshInstance3D.new()
	mi.name = "RimFlora"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 瀑布：从外沿点 p 沿外法向挂到云海，一条着色器条带
static func waterfall(p: Vector3, out: Vector3, sea_y: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := out.cross(Vector3.UP).normalized() * 1.4
	var segs := 10
	var H := p.y - sea_y
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var y0 := p.y - H * t0
		var y1 := p.y - H * t1
		var o0 := out * (0.4 + 2.2 * sqrt(t0))
		var o1 := out * (0.4 + 2.2 * sqrt(t1))
		var a := Vector3(p.x, y0, p.z) + o0 - side
		var b := Vector3(p.x, y0, p.z) + o0 + side * (1.0 + t0 * 0.6)
		var c := Vector3(p.x, y1, p.z) + o1 + side * (1.0 + t1 * 0.6)
		var d := Vector3(p.x, y1, p.z) + o1 - side * (1.0 + t1 * 0.6)
		for v in [[a, Vector2(0, t0)], [b, Vector2(1, t0)], [c, Vector2(1, t1)], [a, Vector2(0, t0)], [c, Vector2(1, t1)], [d, Vector2(0, t1)]]:
			st.set_uv(v[1])
			st.set_normal(out)
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "Waterfall"
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FALL_SHADER
	m.shader = sh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
