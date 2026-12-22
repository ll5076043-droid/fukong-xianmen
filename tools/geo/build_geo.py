#!/usr/bin/env python3
"""九州真实地理数据（v85 起，v86 加细）。
高程：NOAA ETOPO1（1 弧分，约 1.8 km，公有领域），用 ERDDAP etopo180 下载后存成 npz（见 notes/rounds.md v86）。
以豫州（嵩山一带 113.6E 34.7N）为原点，东西南北各 1300 km 的正方形，等距投影（x 向东、z 向南，单位 km）。
输出 models/geo/：
  height.bin  G*G float32 米（海面以下为负），G=1024（约 2.5 km 一格）
  river.bin   G*G float32 河道影响 0..1
  rivers.json 河道折线（按水流汇集算出）
  albedo.png  4096² 地表颜色（按高程、湿润度、坡度、雪线，河湖画进去）
  normal.png  4096² 法线贴图（OpenGL 约定，按 1 km 水平 : 0.045 m 每米 的夸张比例）
河流算法参考 redblobgames/mapgen4（Apache-2.0）与 fabio-t/terrain-generator（Apache-2.0）的思路：
先填洼（priority-flood，平局随机，平地沿淹没来路走，河道自然弯曲），再按 D8 汇流，汇水面积够大的格子连成河道。代码为本项目自写。
用法：python3 tools/geo/build_geo.py <etopo1_cn.npz>   （需要 numpy scipy pillow）
"""
import sys, json, math, heapq
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from PIL import Image, ImageDraw

LON0, LAT0, HALF, G, TEX = 113.6, 34.7, 1300.0, 1024, 4096
KX = 111.32 * math.cos(math.radians(LAT0))
KZ = 110.57
OUT = 'models/geo/'

src = np.load(sys.argv[1])
Z, lats, lons = src['Z'].astype(np.float64), src['lats'], src['lons']


def sample(n, order=1):
    """在 n×n 的投影网格上采样原始经纬度网格。返回 [iz, ix]。"""
    cell = 2 * HALF / n
    xs = -HALF + (np.arange(n) + 0.5) * cell
    lon = LON0 + xs / KX
    lat = LAT0 - xs / KZ
    fi = (lat - lats[0]) / (lats[1] - lats[0])
    fj = (lon - lons[0]) / (lons[1] - lons[0])
    FI, FJ = np.meshgrid(fi, fj, indexing='ij')
    return map_coordinates(Z, [FI, FJ], order=order, mode='nearest'), xs, cell


H, xs, cell = sample(G, 1)
H = H.astype(np.float32)
print('height', H.shape, float(H.min()), float(H.max()))
sea = H <= 0.0

# —— 填洼 + 汇流 ——
rng = np.random.default_rng(7)
nz = gaussian_filter(rng.standard_normal((G, G)), 3.0)
nz = nz / (np.abs(nz).max() + 1e-9)
F = (H.astype(np.float64) + np.where(sea, 0.0, nz * 18.0)).ravel()
tie = rng.random(G * G)
done = np.zeros(G * G, bool)
par = -np.ones(G * G, np.int64)
filled = np.zeros(G * G, bool)
sea_f = sea.ravel()
pq = []
pop_order = []
for iz in range(G):
    for ix in range(G):
        k = iz * G + ix
        if sea_f[k] or iz in (0, G - 1) or ix in (0, G - 1):
            pq.append((F[k], tie[k], k)); done[k] = True
heapq.heapify(pq)
N8 = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
while pq:
    h, _, k = heapq.heappop(pq)
    pop_order.append(k)
    iz, ix = divmod(k, G)
    for dz, dx in N8:
        z, x = iz + dz, ix + dx
        if 0 <= z < G and 0 <= x < G:
            m = z * G + x
            if not done[m]:
                done[m] = True
                par[m] = k
                if F[m] <= h:
                    F[m] = h
                    filled[m] = True
                heapq.heappush(pq, (F[m], tie[m], m))
print('filled')

down = -np.ones(G * G, np.int64)
Fg = F.reshape(G, G)
best = np.zeros((G, G)); bestk = -np.ones((G, G), np.int64)
idx = np.arange(G * G).reshape(G, G)
for dz, dx in N8:
    sh = np.full((G, G), -np.inf)
    shk = -np.ones((G, G), np.int64)
    zs = slice(max(0, -dz), G - max(0, dz)); xs_ = slice(max(0, -dx), G - max(0, dx))
    zd = slice(max(0, dz), G - max(0, -dz)); xd = slice(max(0, dx), G - max(0, -dx))
    s = (Fg[zs, xs_] - Fg[zd, xd]) / math.hypot(dz, dx)
    better = s > best[zs, xs_]
    best[zs, xs_] = np.where(better, s, best[zs, xs_])
    bestk[zs, xs_] = np.where(better, idx[zd, xd], bestk[zs, xs_])
down = np.where(filled | (bestk.ravel() < 0), par, bestk.ravel())
down[sea_f] = -1

acc = np.ones(G * G)
for k in reversed(pop_order):
    d = down[k]
    if d >= 0:
        acc[d] += acc[k]
cell_km2 = cell * cell
T = 10000.0 / cell_km2   # 约 1 万平方公里汇水才成河
riv = (acc >= T) & ~sea_f
up = np.zeros(G * G, int)
for k in np.nonzero(riv)[0]:
    d = down[k]
    if d >= 0 and riv[d]:
        up[d] += 1
used = np.zeros(G * G, bool)


def pos(k):
    iz, ix = divmod(int(k), G)
    return [round(float(xs[ix]), 2), round(float(xs[iz]), 2)]


rivers = []
srcs = [k for k in np.nonzero(riv)[0] if up[k] == 0]
srcs.sort(key=lambda k: -acc[k])
for k0 in srcs:
    pts, ws = [], []
    k = k0
    while True:
        pts.append(pos(k)); ws.append(round(float(acc[k] * cell_km2), 0))
        if used[k]:
            break
        used[k] = True
        d = down[k]
        if d < 0:
            break
        if sea_f[d]:
            pts.append(pos(d)); ws.append(ws[-1])
            break
        k = d
    if len(pts) >= 6:
        # 每 2 点取 1 点，折线更顺
        keep = list(range(0, len(pts) - 1, 2)) + [len(pts) - 1]
        rivers.append({'p': [pts[i] for i in keep], 'a': [ws[i] for i in keep]})
rivers.sort(key=lambda r: -max(r['a']))
print('rivers', len(rivers))

# —— 河道影响图 ——
C = np.zeros((G, G), np.float32)
A0 = 10000.0
for r in rivers:
    p = np.array(r['p']); a = np.array(r['a'])
    for k in range(len(p) - 1):
        s = min(1.0, max(0.0, (math.log10(max(a[k], A0)) - math.log10(A0)) / 2.0))
        rad = 4.0 + 9.0 * s
        x0, z0 = p[k]; x1, z1 = p[k + 1]
        lo_x = max(int((min(x0, x1) - rad + HALF) / cell) - 1, 0); hi_x = min(int((max(x0, x1) + rad + HALF) / cell) + 2, G)
        lo_z = max(int((min(z0, z1) - rad + HALF) / cell) - 1, 0); hi_z = min(int((max(z0, z1) + rad + HALF) / cell) + 2, G)
        if hi_x <= lo_x or hi_z <= lo_z:
            continue
        gx = xs[lo_x:hi_x][None, :]; gz = xs[lo_z:hi_z][:, None]
        dx, dz = x1 - x0, z1 - z0
        L2 = dx * dx + dz * dz + 1e-9
        t = np.clip(((gx - x0) * dx + (gz - z0) * dz) / L2, 0, 1)
        dd = np.hypot(gx - (x0 + t * dx), gz - (z0 + t * dz))
        v = np.clip(1.0 - dd / rad, 0, 1) * (0.55 + 0.45 * s)
        C[lo_z:hi_z, lo_x:hi_x] = np.maximum(C[lo_z:hi_z, lo_x:hi_x], v)

H.astype('<f4').tofile(OUT + 'height.bin')
C.astype('<f4').tofile(OUT + 'river.bin')
json.dump({'g': G, 'half': HALF, 'lon0': LON0, 'lat0': LAT0, 'rivers': rivers},
          open(OUT + 'rivers.json', 'w'), separators=(',', ':'))

# —— 贴图 ——
HT, txs, tcell = sample(TEX, 3)
HT = HT.astype(np.float64)
seaT = HT <= 0.0
# 法线（场景比例：水平 1 km，竖直 0.045 / 米）
VZ = 0.045
hz = HT * VZ
gz_, gx_ = np.gradient(hz, tcell)       # 行方向 = +z，列方向 = +x
nx = -gx_; ny = gz_; nzc = np.ones_like(hz)   # OpenGL：绿 = 贴图上方（-z）
L = np.sqrt(nx * nx + ny * ny + nzc * nzc)
nrm = np.stack([nx / L, ny / L, nzc / L], -1)
Image.fromarray(((nrm * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(OUT + 'normal.png', optimize=True)
slope = 1.0 - 1.0 / L

TX, TZ = np.meshgrid(txs, txs)
lat = LAT0 - TZ / KZ; lon = LON0 + TX / KX
m = np.clip(0.5 + (33.0 - lat) * 0.09 + (lon - 110.0) * 0.035, 0, 1)[..., None]
n = gaussian_filter(rng.standard_normal((TEX, TEX)), 2.0); n = (n / np.abs(n).max())[..., None] * 0.5


def col(c):
    return np.array(c, np.float64)[None, None, :]


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return (t * t * (3 - 2 * t))[..., None]


h = HT
plain = col([0.80, 0.70, 0.46]) * (1 - m) + col([0.46, 0.64, 0.34]) * m
k = np.clip((lat - 38.0) * 0.12, 0, 0.4)[..., None] * (1 - m)
c = plain * (1 - k) + col([0.62, 0.70, 0.40]) * k
forest = col([0.24, 0.40, 0.24]) * m + col([0.48, 0.46, 0.34]) * (1 - m)
w = np.maximum(ss(400, 1400, h), ss(0.12, 0.4, slope) * m) * 0.85   # 湿润处的丘陵也是林
c = c * (1 - w) + forest * w
w = ss(2600, 3600, h); c = c * (1 - w) + col([0.56, 0.54, 0.40]) * w
w = ss(0.6, 0.92, slope) * 0.8; c = c * (1 - w) + col([0.52, 0.50, 0.47]) * w
w = ss(4600, 5300, h + n[..., 0] * 600); c = c * (1 - w) + col([0.95, 0.96, 0.99]) * w
c = c * (1 + n * 0.12)
deep = np.clip(-h / 120.0, 0, 1)[..., None]
seac = col([0.24, 0.46, 0.60]) * (1 - deep) + col([0.10, 0.26, 0.42]) * deep
c = np.where(seaT[..., None], seac, c)
img = Image.fromarray((np.clip(c, 0, 1) ** (1 / 1.0) * 255).round().astype(np.uint8))
# 河流：按汇水面积画出宽窄（贴图上约 0.63 km 一像素）
dr = ImageDraw.Draw(img)
sc = TEX / (2 * HALF)
for r in rivers:
    p = r['p']; a = r['a']
    for k2 in range(len(p) - 1):
        s = min(1.0, max(0.0, (math.log10(max(a[k2], A0)) - math.log10(A0)) / 2.2))
        wd = max(1, int(round(1.0 + s * 5.0)))
        dr.line([((p[k2][0] + HALF) * sc, (p[k2][1] + HALF) * sc), ((p[k2 + 1][0] + HALF) * sc, (p[k2 + 1][1] + HALF) * sc)],
                fill=(78, 128, 160), width=wd)
img.save(OUT + 'albedo.png', optimize=True)
print('textures done')
