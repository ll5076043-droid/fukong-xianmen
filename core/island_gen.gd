class_name IslandGen
extends RefCounted
## v26 程序生成浮岛：按 sect_data 的地块拼出岛面（与建造格子完全对齐），外沿平滑并抖动成不规则轮廓，
## 草顶 + 岩石崖壁 + 倒锥岛底，全部顶点色、单一材质（一座岛一次绘制，所有岛合成一个网格）。
## 只用坐标哈希做噪声，不消耗任何随机数。

const TILE := 2.0


static func h2(x: float, z: float, s: float) -> float:
	var v := sin(x * 12.9898 + z * 78.233 + s * 37.719) * 43758.5453
	return v - floor(v)


static func vnoise(x: float, z: float, s: float) -> float:
	var ix: float = floor(x)
	var iz: float = floor(z)
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := lerpf(h2(ix, iz, s), h2(ix + 1.0, iz, s), fx)
	var b := lerpf(h2(ix, iz + 1.0, s), h2(ix + 1.0, iz + 1.0, s), fx)
	return lerpf(a, b, fz)


## 按 Godot 的正面约定写三角形：法线 = (c-a)×(b-a)；与期望方向相反就交换 b、c
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, want: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(want) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(c)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, col: Color) -> void:
	tri(st, a, b, c, want, col)
	tri(st, a, c, d, want, col)


## 四个顶点各自着色的四边形（岛面用，颜色在顶点间平滑过渡，不再一格一色）
static func quad4(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	for t in [[a, b, c, ca, cb, cc], [a, c, d, ca, cc, cd]]:
		var p0: Vector3 = t[0]
		var p1: Vector3 = t[1]
		var p2: Vector3 = t[2]
		var c0: Color = t[3]
		var c1: Color = t[4]
		var c2: Color = t[5]
		var n := (p2 - p0).cross(p1 - p0)
		if n.dot(want) < 0.0:
			var tp := p1
			p1 = p2
			p2 = tp
			var tc := c1
			c1 = c2
			c2 = tc
			n = -n
		if n.length_squared() < 1e-12:
			continue
		n = n.normalized()
		for v in [[p0, c0], [p1, c1], [p2, c2]]:
			st.set_color(v[1])
			st.set_normal(n)
			st.add_vertex(v[0])


## v35：浮岛共享细节材质（朝上草地、侧面岩石，CC0），见 DetailMat
static func material() -> Material:
	return DetailMat.island()


## 一座岛：tiles 是地块坐标列表。返回 top_tris（岛面三角形，用于求地面高度）、rim（外沿点）、centroid
## v101：岛面地貌（顶点色主题）。0 青草 1 山岩 2 丹霞 3 霜雪 4 竹翠 5 花海 6 湖泽 7 金秋
const THEMES := [
	{"a": Color(0.30, 0.48, 0.22), "b": Color(0.42, 0.59, 0.27), "earth": Color(0.55, 0.47, 0.32), "acc": Color(0.62, 0.66, 0.36), "rock": Color(0.52, 0.45, 0.38)},
	{"a": Color(0.36, 0.42, 0.30), "b": Color(0.48, 0.50, 0.40), "earth": Color(0.50, 0.48, 0.44), "acc": Color(0.58, 0.57, 0.54), "rock": Color(0.56, 0.55, 0.53)},
	{"a": Color(0.52, 0.40, 0.20), "b": Color(0.62, 0.46, 0.22), "earth": Color(0.66, 0.34, 0.22), "acc": Color(0.74, 0.30, 0.18), "rock": Color(0.62, 0.38, 0.28)},
	{"a": Color(0.40, 0.56, 0.62), "b": Color(0.58, 0.70, 0.76), "earth": Color(0.56, 0.60, 0.64), "acc": Color(0.86, 0.92, 0.98), "rock": Color(0.60, 0.64, 0.70)},
	{"a": Color(0.20, 0.42, 0.18), "b": Color(0.30, 0.54, 0.22), "earth": Color(0.42, 0.40, 0.26), "acc": Color(0.46, 0.62, 0.24), "rock": Color(0.40, 0.42, 0.34)},
	{"a": Color(0.32, 0.52, 0.26), "b": Color(0.44, 0.62, 0.30), "earth": Color(0.56, 0.48, 0.34), "acc": Color(0.90, 0.58, 0.70), "rock": Color(0.54, 0.48, 0.42)},
	{"a": Color(0.24, 0.46, 0.30), "b": Color(0.34, 0.56, 0.40), "earth": Color(0.44, 0.46, 0.36), "acc": Color(0.36, 0.60, 0.58), "rock": Color(0.44, 0.48, 0.46)},
	{"a": Color(0.56, 0.52, 0.24), "b": Color(0.70, 0.62, 0.28), "earth": Color(0.60, 0.48, 0.30), "acc": Color(0.82, 0.66, 0.26), "rock": Color(0.58, 0.50, 0.40)},
]
const THEME_NAMES := ["青草", "山岩", "丹霞", "霜雪", "竹翠", "花海", "湖泽", "金秋"]


static func build_into(st: SurfaceTool, tiles: Array, seed: float, depth_scale := 1.0, theme := 0) -> Dictionary:
	var tset := {}
	for t in tiles:
		tset[t] = true
	var verts := {}
	for t in tiles:
		for k in [Vector2i(t.x, t.y), Vector2i(t.x + 1, t.y), Vector2i(t.x, t.y + 1), Vector2i(t.x + 1, t.y + 1)]:
			verts[k] = true
	var boundary := {}
	for k in verts:
		var full := true
		for o in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
			if not tset.has(k + o):
				full = false
		if not full:
			boundary[k] = true
	# 外沿边与相邻关系
	var nb := {}
	var edir := {}   # 重制 M1：每条外沿边的朝外方向（取相邻空格方向，不再用整岛中心，凹岸/内孔/分岛不翻面）
	var vout := {}
	for t in tiles:
		var edges := [[Vector2i(0, -1), Vector2i(t.x, t.y), Vector2i(t.x + 1, t.y)], [Vector2i(0, 1), Vector2i(t.x, t.y + 1), Vector2i(t.x + 1, t.y + 1)],
			[Vector2i(-1, 0), Vector2i(t.x, t.y), Vector2i(t.x, t.y + 1)], [Vector2i(1, 0), Vector2i(t.x + 1, t.y), Vector2i(t.x + 1, t.y + 1)]]
		for e in edges:
			if not tset.has(Vector2i(t.x, t.y) + e[0]):
				if not nb.has(e[1]):
					nb[e[1]] = []
				if not nb.has(e[2]):
					nb[e[2]] = []
				nb[e[1]].append(e[2])
				nb[e[2]].append(e[1])
				var ek: Vector2i = e[1]
				var em: Vector2i = e[2]
				var key := [ek, em] if (ek.x < em.x or (ek.x == em.x and ek.y < em.y)) else [em, ek]
				var dv := Vector2(e[0])
				edir[key] = dv
				vout[ek] = (vout.get(ek, Vector2.ZERO) as Vector2) + dv
				vout[em] = (vout.get(em, Vector2.ZERO) as Vector2) + dv
	# 到外沿的距离（顶点网格 BFS）
	var dist := {}
	var q: Array = []
	for k in boundary:
		dist[k] = 0
		q.append(k)
	var qi := 0
	while qi < q.size():
		var k: Vector2i = q[qi]
		qi += 1
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m: Vector2i = k + o
			if verts.has(m) and not dist.has(m):
				dist[m] = int(dist[k]) + 1
				q.append(m)
	var maxd := 1
	for k in dist:
		maxd = maxi(maxd, int(dist[k]))
	# 顶点平面位置：外沿两轮平滑 + 抖动
	var pos := {}
	var cen := Vector2.ZERO
	for k in verts:
		var p := Vector2(k.x * TILE - TILE * 0.5, k.y * TILE - TILE * 0.5)
		pos[k] = p
		cen += p
	cen /= float(verts.size())
	for it in 2:
		var np := {}
		for k in boundary:
			var a: Array = nb.get(k, [])
			if a.is_empty():
				continue
			var s := Vector2.ZERO
			for m in a:
				s += pos[m]
			np[k] = (pos[k] as Vector2) * 0.5 + s / float(a.size()) * 0.5
		for k in np:
			pos[k] = np[k]
	for k in boundary:
		var p: Vector2 = pos[k]
		var out := (p - cen).normalized()
		pos[k] = p + out * (vnoise(p.x * 0.35, p.y * 0.35, seed) - 0.45) * 1.1
	# 保持岛面和建造格不变，仅用已有的两段崖壁和底面顶点塑形。
	var top := {}
	var bot := {}
	var ledge := {}
	var layers := {}
	for k in verts:
		var p: Vector2 = pos[k]
		var d := float(dist.get(k, 0))
		var n1 := vnoise(p.x * 0.18, p.y * 0.18, seed + 3.0)
		if boundary.has(k):
			top[k] = -0.22 - n1 * 0.25
			# 同一顶点只算一次崖肩；交错的长短岩柱不改变上沿或岛底的接缝。
			var strata := vnoise(p.x * 0.32, p.y * 0.32, seed + 17.0)
			bot[k] = -(1.45 + n1 * 1.45 + strata * strata * 2.8) * depth_scale
			var vo: Vector2 = vout.get(k, p - cen)
			if vo.length_squared() < 1e-6:
				vo = p - cen
			var lip := p + vo.normalized() * (0.16 + 0.38 * strata)
			ledge[k] = Vector3(lip.x, lerpf(top[k], bot[k], 0.24 + n1 * 0.25), lip.y)
			# 重制 M1：崖壁分层（土沿→岩肩→岩缝内收→底岩内收），每层按顶点算，相邻边共享，不开缝
			var vn := vo.normalized()
			var t0: float = top[k]
			var b0: float = bot[k]
			var n3 := vnoise(p.x * 0.7, p.y * 0.7, seed + 23.0)
			var lay: Array = []
			lay.append(Vector3(p.x, t0, p.y))
			var q1 := p + vn * (0.10 + 0.10 * n3)
			lay.append(Vector3(q1.x, t0 - 0.28 - 0.12 * n1, q1.y))
			var q2 := p + vn * (0.35 + 0.75 * strata)
			lay.append(Vector3(q2.x, lerpf(t0, b0, 0.26 + 0.08 * n3), q2.y))
			var q3 := p + vn * (0.0 + 0.2 * n3)
			lay.append(Vector3(q3.x, lerpf(t0, b0, 0.50 + 0.06 * n1), q3.y))
			var q4 := p + vn * (0.25 + 0.45 * strata * n3)
			lay.append(Vector3(q4.x, lerpf(t0, b0, 0.66), q4.y))
			var q5 := p - vn * (0.3 + 0.3 * n1)
			lay.append(Vector3(q5.x, lerpf(t0, b0, 0.84), q5.y))
			lay.append(Vector3(p.x, b0, p.y))
			layers[k] = lay
		else:
			top[k] = (n1 - 0.5) * 0.18 * minf(1.0, d / 2.0)
			# v101：岛底改成浅的圆透镜（不再是倒挂的长锥），最深处约为岛宽的三分之一以内
			var r := d / float(maxd)
			var bowl := 1.0 - (1.0 - r) * (1.0 - r)
			var deep := clampf(float(maxd) * 0.9, 4.0, 12.0)
			bot[k] = -(1.3 + deep * bowl + vnoise(p.x * 0.4, p.y * 0.4, seed + 9.0) * 1.6) * depth_scale
	var top_tris := PackedVector3Array()
	var th: Dictionary = THEMES[clampi(theme, 0, THEMES.size() - 1)]
	var grass_a: Color = th["a"]
	var grass_b: Color = th["b"]
	var earth: Color = th["earth"]
	var accent: Color = th["acc"]
	var rock_hi: Color = th["rock"]
	var rock_lo := Color(0.24, 0.23, 0.25)
	var P := func(k: Vector2i, y: float) -> Vector3: return Vector3((pos[k] as Vector2).x, y, (pos[k] as Vector2).y)
	var rockc := func(y: float, x: float, z: float) -> Color:
		var c := rock_hi.lerp(rock_lo, clampf(-y / (9.0 * depth_scale), 0.0, 1.0))
		return c.darkened((vnoise(x * 0.6, z * 0.6 + y * 0.4, seed + 5.0) - 0.5) * 0.25)
	var vcache := {}
	var vcol := func(k: Vector2i) -> Color:
		if vcache.has(k):
			return vcache[k]
		var p: Vector2 = pos[k]
		var n1 := vnoise(p.x * 0.11, p.y * 0.11, seed + 1.0)
		var n2 := vnoise(p.x * 0.45, p.y * 0.45, seed + 2.0)
		var col := grass_a.lerp(grass_b, clampf(n1 * 0.75 + n2 * 0.35, 0.0, 1.0))
		var d := float(dist.get(k, 0))
		if d < 1.0:
			col = col.lerp(earth, 0.35)
		elif d < 2.0:
			col = col.lerp(earth, 0.12)
		if n2 > (0.62 if theme >= 2 else 0.8) and d >= 2.0:
			col = col.lerp(accent, 0.45 if theme < 2 else 0.6)
		vcache[k] = col
		return col
	for t in tiles:
		var k00 := Vector2i(t.x, t.y)
		var k10 := Vector2i(t.x + 1, t.y)
		var k11 := Vector2i(t.x + 1, t.y + 1)
		var k01 := Vector2i(t.x, t.y + 1)
		var a: Vector3 = P.call(k00, top[k00])
		var b: Vector3 = P.call(k10, top[k10])
		var c: Vector3 = P.call(k11, top[k11])
		var d: Vector3 = P.call(k01, top[k01])
		var cx := (a.x + c.x) * 0.5
		var cz := (a.z + c.z) * 0.5
		# v32：岛面颜色按顶点取（两层噪声 + 外沿泥土 + 零星野花），相邻格平滑过渡，消除棋盘格
		quad4(st, a, b, c, d, Vector3.UP, vcol.call(k00), vcol.call(k10), vcol.call(k11), vcol.call(k01))
		for v in [a, b, c, a, c, d]:
			top_tris.append(v)
		var ua: Vector3 = P.call(k00, bot[k00])
		var ub: Vector3 = P.call(k10, bot[k10])
		var uc: Vector3 = P.call(k11, bot[k11])
		var ud: Vector3 = P.call(k01, bot[k01])
		quad(st, ua, ub, uc, ud, Vector3.DOWN, rockc.call((ua.y + uc.y) * 0.5, cx, cz))
	# 崖壁：每条外沿边从岛面拉到岛底，分两段让颜色有过渡
	var done := {}
	var rim := PackedVector3Array()
	for k in nb:
		for m in nb[k]:
			var key := [k, m] if (k.x < m.x or (k.x == m.x and k.y < m.y)) else [m, k]
			if done.has(key):
				continue
			done[key] = true
			var a1: Vector3 = P.call(k, top[k])
			var b1: Vector3 = P.call(m, top[m])
			var a3: Vector3 = P.call(k, bot[k])
			var b3: Vector3 = P.call(m, bot[m])
			var a2: Vector3 = ledge[k]
			var b2: Vector3 = ledge[m]
			var mid := (a1 + b1) * 0.5
			var ed: Vector2 = edir.get(key, Vector2(mid.x - cen.x, mid.z - cen.y))
			var out := Vector3(ed.x, 0, ed.y).normalized()
			var la: Array = layers[k]
			var lb: Array = layers[m]
			for li in la.size() - 1:
				var pa: Vector3 = la[li]
				var pb: Vector3 = lb[li]
				var qa: Vector3 = la[li + 1]
				var qb: Vector3 = lb[li + 1]
				var ym := (pa.y + qa.y) * 0.5
				var col: Color
				match li:
					0: col = grass_a.lerp(earth, 0.35).darkened(0.1)   # 顶缘：草皮压土
					1: col = grass_a.lerp(rock_hi, 0.55).darkened(0.15)   # 岩肩：苔面（朝上，读作草地，不要亮土色）
					3: col = (rockc.call(ym, mid.x, mid.z) as Color).darkened(0.32)
					5: col = (rockc.call(ym, mid.x, mid.z) as Color).lerp(Color(0.30, 0.34, 0.42), 0.35)
					_: col = rockc.call(ym, mid.x, mid.z)
				var w := out + Vector3.DOWN * (0.3 if li >= 4 else 0.0)
				quad(st, pa, pb, qb, qa, w, col)
			rim.append(a1)
	# v101：岛底垂下几根短石笋（仙岛常见的悬石），只在岛底内圈
	var hang := 0
	var want := clampi(maxd / 3, 1, 6)
	for k in verts:
		if hang >= want:
			break
		var d := float(dist.get(k, 0))
		if d < float(maxd) * 0.45 or h2(float(k.x), float(k.y), seed + 41.0) < 0.985:
			continue
		var p0: Vector3 = P.call(k, bot[k] + 0.6)
		var rr := 1.2 + h2(float(k.y), float(k.x), seed + 42.0) * 1.6
		var ln := (2.5 + h2(float(k.x), float(k.y), seed + 43.0) * 5.0) * depth_scale
		_stalactite(st, p0, rr, ln, seed + float(hang) * 3.1, rockc.call(p0.y - ln * 0.5, p0.x, p0.z), rock_lo)
		hang += 1
	return {"top_tris": top_tris, "rim": rim, "centroid": Vector3(cen.x, 0, cen.y)}


static func _stalactite(st: SurfaceTool, top: Vector3, r: float, length: float, seed: float, c0: Color, c1: Color) -> void:
	const SEG := 7
	var tip := top + Vector3((h2(seed, 1.0, 5.0) - 0.5) * r, -length, (h2(seed, 2.0, 5.0) - 0.5) * r)
	var mid := top.lerp(tip, 0.45)
	var ring0: Array = []
	var ring1: Array = []
	for i in SEG:
		var a := float(i) / float(SEG) * TAU
		var j := 0.8 + 0.4 * h2(float(i), seed, 7.0)
		ring0.append(top + Vector3(cos(a) * r * j, 0, sin(a) * r * j))
		ring1.append(mid + Vector3(cos(a) * r * 0.55 * j, 0, sin(a) * r * 0.55 * j))
	for i in SEG:
		var i2 := (i + 1) % SEG
		var out := Vector3(cos(float(i) / float(SEG) * TAU), 0, sin(float(i) / float(SEG) * TAU))
		quad(st, ring0[i], ring0[i2], ring1[i2], ring1[i], out, c0)
		tri(st, ring1[i], ring1[i2], tip, out, c0.lerp(c1, 0.6))


## 岛面三角形里 (x, z) 处的高度；不在岛面上返回 -INF
static func ground_at(tris: PackedVector3Array, x: float, z: float) -> float:
	var best := -INF
	for t in range(0, tris.size(), 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		if minf(a.x, minf(b.x, c.x)) > x or maxf(a.x, maxf(b.x, c.x)) < x or minf(a.z, minf(b.z, c.z)) > z or maxf(a.z, maxf(b.z, c.z)) < z:
			continue
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-6:
			continue
		var w1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var w2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		var w3 := 1.0 - w1 - w2
		if w1 >= 0.0 and w2 >= 0.0 and w3 >= 0.0:
			best = maxf(best, w1 * a.y + w2 * b.y + w3 * c.y)
	return best


static func blob(r: int) -> Array:
	var out: Array = []
	for x in range(-r, r + 1):
		for z in range(-r, r + 1):
			if x * x + z * z <= r * r + r:
				out.append(Vector2i(x, z))
	return out
