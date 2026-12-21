#!/usr/bin/env python3
"""v85：把真实地形（NOAA ETOPO1，公有领域）做成游戏用的九州地理数据。
以豫州（嵩山一带 113.6E 34.7N）为原点，东西南北各 1300 km 的正方形，等距投影（x 向东、z 向南，单位 km）。
输出 models/geo/height.bin（G*G float32 米，海面以下为负）和 models/geo/rivers.json（按水流汇集算出的河道折线）。
河流算法参考 redblobgames/mapgen4（Apache-2.0）与 fabio-t/terrain-generator（Apache-2.0）的思路：
先填洼（priority-flood），再按 D8 最陡方向汇流，汇水面积够大的格子连成河道。代码为本项目自写。
用法：python3 tools/geo/build_geo.py <etopo_cn.csv>
"""
import sys, json, math, heapq
import numpy as np

LON0, LAT0, HALF, G = 113.6, 34.7, 1300.0, 512
KX = 111.32 * math.cos(math.radians(LAT0))
KZ = 110.57

d = np.loadtxt(sys.argv[1], delimiter=',', skiprows=2)
lats = np.unique(d[:, 0]); lons = np.unique(d[:, 1])
Z = d[:, 2].reshape(len(lats), len(lons))

cell = 2 * HALF / G
xs = -HALF + (np.arange(G) + 0.5) * cell
lon = LON0 + xs / KX
lat = LAT0 - xs / KZ          # 行号 i 对应 z（向南为正）
fi = np.clip((lat - lats[0]) / (lats[1] - lats[0]), 0, len(lats) - 1.001)
fj = np.clip((lon - lons[0]) / (lons[1] - lons[0]), 0, len(lons) - 1.001)
I0 = np.floor(fi).astype(int); J0 = np.floor(fj).astype(int)
ti = (fi - I0)[:, None]; tj = (fj - J0)[None, :]
a = Z[I0][:, J0]; b = Z[I0][:, J0 + 1]; c = Z[I0 + 1][:, J0]; e = Z[I0 + 1][:, J0 + 1]
H = (a * (1 - tj) + b * tj) * (1 - ti) + (c * (1 - tj) + e * tj) * ti   # H[iz, ix]
H = H.astype(np.float32)
print('height', H.shape, float(H.min()), float(H.max()))

# 填洼：从海与边界出发的 priority-flood（+微小坡度，保证处处有出口）
sea = H <= 0.0
# 平地（盆地、平原）里加一点平滑的起伏噪声，河道才会蜿蜒，不会走成直线
rng = np.random.default_rng(7)
from scipy.ndimage import gaussian_filter
nz = gaussian_filter(rng.standard_normal((G, G)), 3.0)
nz = nz / (np.abs(nz).max() + 1e-9)
F = H.astype(np.float64) + np.where(sea, 0.0, nz * 18.0)
done = np.zeros(H.shape, bool)
par = -np.ones((G, G, 2), int)
filled = np.zeros(H.shape, bool)
tie = rng.random((G, G))
pq = []
pop_order = []
for iz in range(G):
    for ix in range(G):
        if sea[iz, ix] or iz in (0, G - 1) or ix in (0, G - 1):
            heapq.heappush(pq, (F[iz, ix], tie[iz, ix], iz, ix)); done[iz, ix] = True
N8 = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
while pq:
    h, _, iz, ix = heapq.heappop(pq)
    pop_order.append(iz * G + ix)
    for dz, dx in N8:
        z, x = iz + dz, ix + dx
        if 0 <= z < G and 0 <= x < G and not done[z, x]:
            done[z, x] = True
            par[z, x] = (iz, ix)
            if F[z, x] <= h:
                F[z, x] = h          # 洼地填平；去向按淹没顺序（随机打破平局），河道在平地里自然弯曲
                filled[z, x] = True
            heapq.heappush(pq, (F[z, x], tie[z, x], z, x))

# D8 去向：坡地取最陡；被填平的洼地、平地沿淹没的来路走
down = -np.ones((G, G, 2), int)
for iz in range(G):
    for ix in range(G):
        if sea[iz, ix]:
            continue
        if filled[iz, ix]:
            down[iz, ix] = par[iz, ix]
            continue
        best, bz, bx = 0.0, -1, -1
        for dz, dx in N8:
            z, x = iz + dz, ix + dx
            if 0 <= z < G and 0 <= x < G:
                s = (F[iz, ix] - F[z, x]) / math.hypot(dz, dx)
                if s > best:
                    best, bz, bx = s, z, x
        down[iz, ix] = (bz, bx) if bz >= 0 else par[iz, ix]

# 汇水面积（格数），按填洼后高度从高到低累加
order = pop_order[::-1]   # 淹没顺序反过来：上游一定先于下游
acc = np.ones((G, G))
for k in order:
    iz, ix = divmod(int(k), G)
    bz, bx = down[iz, ix]
    if bz >= 0:
        acc[bz, bx] += acc[iz, ix]

T = 380   # 约 1 万平方公里汇水才成河
riv = (acc >= T) & ~sea
up = np.zeros((G, G), int)
for iz, ix in zip(*np.nonzero(riv)):
    bz, bx = down[iz, ix]
    if bz >= 0 and riv[bz, bx]:
        up[bz, bx] += 1
used = np.zeros((G, G), bool)
def pos(iz, ix):
    return [round(float(xs[ix]), 2), round(float(xs[iz]), 2)]
rivers = []
srcs = [(acc[iz, ix], iz, ix) for iz, ix in zip(*np.nonzero(riv)) if up[iz, ix] == 0]
srcs.sort(reverse=True)
# 先走汇水最大的源（干流），支流走到已画过的河道就停
for _, iz, ix in sorted(srcs, key=lambda s: -acc[s[1], s[2]]):
    pts, ws = [], []
    z, x = iz, ix
    while True:
        pts.append(pos(z, x)); ws.append(round(float(acc[z, x]), 1))
        if used[z, x]:
            break
        used[z, x] = True
        bz, bx = down[z, x]
        if bz < 0:
            break
        if sea[bz, bx]:
            pts.append(pos(bz, bx)); ws.append(ws[-1])
            break
        z, x = bz, bx
    if len(pts) >= 4:
        rivers.append({'p': pts, 'a': ws})
rivers.sort(key=lambda r: -max(r['a']))
print('rivers', len(rivers), 'max acc', float(acc.max()))

H.astype('<f4').tofile('models/geo/height.bin')
json.dump({'g': G, 'half': HALF, 'lon0': LON0, 'lat0': LAT0, 'cell_acc_km2': cell * cell, 'rivers': rivers},
          open('models/geo/rivers.json', 'w'), separators=(',', ':'))

# 河道影响图（0..1，河心为 1），宽度按汇水面积；地形下切、上色、摆水面都用它
C = np.zeros((G, G), np.float32)
for r in rivers:
    p = np.array(r['p']); a = np.array(r['a'])
    for k in range(len(p) - 1):
        s = min(1.0, max(0.0, (math.log10(a[k]) - math.log10(T)) / 2.0))
        rad = 4.0 + 9.0 * s       # km
        x0, z0 = p[k]; x1, z1 = p[k + 1]
        lo_x = int((min(x0, x1) - rad + HALF) / cell) - 1; hi_x = int((max(x0, x1) + rad + HALF) / cell) + 2
        lo_z = int((min(z0, z1) - rad + HALF) / cell) - 1; hi_z = int((max(z0, z1) + rad + HALF) / cell) + 2
        lo_x, lo_z = max(lo_x, 0), max(lo_z, 0); hi_x, hi_z = min(hi_x, G), min(hi_z, G)
        if hi_x <= lo_x or hi_z <= lo_z:
            continue
        gx = xs[lo_x:hi_x][None, :]; gz = xs[lo_z:hi_z][:, None]
        dx, dz = x1 - x0, z1 - z0
        L2 = dx * dx + dz * dz + 1e-9
        t = np.clip(((gx - x0) * dx + (gz - z0) * dz) / L2, 0, 1)
        d = np.hypot(gx - (x0 + t * dx), gz - (z0 + t * dz))
        v = np.clip(1.0 - d / rad, 0, 1) * (0.55 + 0.45 * s)
        C[lo_z:hi_z, lo_x:hi_x] = np.maximum(C[lo_z:hi_z, lo_x:hi_x], v)
C.astype('<f4').tofile('models/geo/river.bin')
print('river field', float(C.max()), int((C > 0.5).sum()))
