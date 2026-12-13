#!/usr/bin/env python3
"""R6 界面框体（本作自制）：墨底 + 金色双线 + 云纹角花，九宫格 PNG → art/ui/frames/。
4 倍尺寸绘制后缩小，得到抗锯齿边。用法：python3 tools/ui/make_frames.py
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "art", "ui", "frames")
SS = 4
GOLD = (217, 181, 106)
GOLD_HI = (246, 222, 160)
GOLD_DIM = (140, 114, 70)
INK = (18, 14, 11)


def grad(w, h, top, bot, alpha):
    img = Image.new("RGBA", (w, h))
    px = img.load()
    rnd = random.Random(7)
    for y in range(h):
        t = y / max(1, h - 1)
        c = [int(top[i] * (1 - t) + bot[i] * t) for i in range(3)]
        for x in range(w):
            n = rnd.randint(-4, 4)
            px[x, y] = (max(0, c[0] + n), max(0, c[1] + n), max(0, c[2] + n), alpha)
    return img


def rounded_mask(w, h, r):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], r, fill=255)
    return m


def cloud(d, cx, cy, s, sx, sy, col, wdt):
    """角上的如意云头：两个反向小卷 + 一条弧。sx/sy 为朝向（±1）。"""
    def arc_pts(ox, oy, r, a0, a1, n=24):
        return [(ox + sx * r * math.cos(a), oy + sy * r * math.sin(a)) for a in [a0 + (a1 - a0) * i / n for i in range(n + 1)]]
    # 大卷
    pts = []
    for i in range(60):
        a = i / 59 * math.pi * 1.6
        r = s * (0.55 - 0.32 * i / 59)
        pts.append((cx + sx * (s * 0.55 + r * math.cos(a + math.pi)), cy + sy * (s * 0.55 + r * math.sin(a + math.pi))))
    d.line(pts, fill=col, width=wdt, joint="curve")
    # 两条外延的细线
    d.line(arc_pts(cx, cy, s * 1.35, 0.05, math.pi * 0.45), fill=col, width=max(1, wdt // 2))


def frame(name, w, h, r, top, bot, alpha, border, inner, ornament, highlight=0):
    W, H, R = w * SS, h * SS, r * SS
    base = grad(W, H, top, bot, alpha)
    if highlight:
        hl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        hd = ImageDraw.Draw(hl)
        for i in range(int(H * 0.45)):
            a = int(highlight * (1 - i / (H * 0.45)))
            hd.line([(0, i), (W, i)], fill=(255, 240, 210, a))
        base = Image.alpha_composite(base, hl)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    img.paste(base, (0, 0), rounded_mask(W, H, R))
    d = ImageDraw.Draw(img)
    bw = border[1] * SS
    d.rounded_rectangle([bw // 2, bw // 2, W - 1 - bw // 2, H - 1 - bw // 2], R, outline=border[0], width=bw)
    if inner:
        ins = inner[1] * SS
        d.rounded_rectangle([ins, ins, W - 1 - ins, H - 1 - ins], max(2, R - ins), outline=inner[0], width=max(1, inner[2] * SS))
    if ornament:
        s = ornament * SS
        o = (inner[1] if inner else border[1]) * SS + SS * 2
        for sx, sy, cx, cy in [(1, 1, o, o), (-1, 1, W - 1 - o, o), (1, -1, o, H - 1 - o), (-1, -1, W - 1 - o, H - 1 - o)]:
            cloud(d, cx, cy, s, sx, sy, GOLD, max(2, SS + 1))
    img = img.resize((w, h), Image.LANCZOS)
    img.save(os.path.join(OUT, name + ".png"))


def topbar():
    w, h = 64, 112
    W, H = w * SS, h * SS
    img = grad(W, H, (22, 17, 13), (12, 10, 8), 236)
    d = ImageDraw.Draw(img)
    # 底部：粗金线 + 细金线 + 回纹带
    y0 = H - 14 * SS
    d.rectangle([0, H - 3 * SS, W, H], fill=GOLD)
    d.rectangle([0, y0, W, y0 + SS], fill=GOLD_DIM)
    step = 16 * SS
    for x in range(0, W, step):
        # 回纹：一个方折
        yb = H - 4 * SS
        yt = y0 + 3 * SS
        pts = [(x + 2 * SS, yb), (x + 2 * SS, yt), (x + 12 * SS, yt), (x + 12 * SS, yb - 5 * SS), (x + 6 * SS, yb - 5 * SS), (x + 6 * SS, yb - 2 * SS)]
        d.line(pts, fill=GOLD_DIM, width=SS + 1)
    img = img.resize((w, h), Image.LANCZOS)
    img.save(os.path.join(OUT, "topbar.png"))


def seal():
    """红印章底（宗门印、急字印）"""
    w = 56
    W = w * SS
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([2 * SS, 2 * SS, W - 2 * SS, W - 2 * SS], 8 * SS, fill=(160, 48, 36, 255), outline=(220, 120, 90), width=SS * 2)
    d.rounded_rectangle([6 * SS, 6 * SS, W - 6 * SS, W - 6 * SS], 5 * SS, outline=(240, 200, 160, 140), width=SS)
    rnd = random.Random(3)
    for _ in range(70):  # 印泥斑驳
        x, y = rnd.randint(0, W - 1), rnd.randint(0, W - 1)
        if img.getpixel((x, y))[3] > 0:
            d.ellipse([x, y, x + SS * 2, y + SS * 2], fill=(120, 30, 22, 255))
    img = img.filter(ImageFilter.GaussianBlur(SS * 0.4)).resize((w, w), Image.LANCZOS)
    img.save(os.path.join(OUT, "seal.png"))


def pill_icon():
    """灵丹：金橙圆丹 + 高光 + 墨描边 + 投影（自绘，替换胶囊图标）"""
    n = 128
    N = n * SS
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    sh = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([22 * SS, 26 * SS, 110 * SS, 114 * SS], fill=(0, 0, 0, 120))
    sh = sh.filter(ImageFilter.GaussianBlur(4 * SS))
    img = Image.alpha_composite(img, sh)
    d = ImageDraw.Draw(img)
    c0, r0 = (62 * SS, 62 * SS), 44 * SS
    d.ellipse([c0[0] - r0 - 4 * SS, c0[1] - r0 - 4 * SS, c0[0] + r0 + 4 * SS, c0[1] + r0 + 4 * SS], fill=(26, 18, 11, 255))
    ball = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    bp = ball.load()
    for y in range(c0[1] - r0, c0[1] + r0):
        for x in range(c0[0] - r0, c0[0] + r0):
            dx, dy = (x - c0[0]) / r0, (y - c0[1]) / r0
            q = dx * dx + dy * dy
            if q <= 1.0:
                lx, ly = dx + 0.35, dy + 0.4
                t = min(1.0, math.sqrt(lx * lx + ly * ly) / 1.5)
                col = [int(255 * (1 - t) + 196 * t), int(214 * (1 - t) + 92 * t), int(130 * (1 - t) + 34 * t)]
                bp[x, y] = (col[0], col[1], col[2], 255)
    img = Image.alpha_composite(img, ball)
    d = ImageDraw.Draw(img)
    # 丹纹：一道金色云旋
    pts = []
    for i in range(80):
        a = i / 79 * math.pi * 2.2
        r = r0 * (0.62 - 0.4 * i / 79)
        pts.append((c0[0] + r * math.cos(a), c0[1] + r * math.sin(a) * 0.9))
    d.line(pts, fill=(255, 240, 190, 200), width=3 * SS, joint="curve")
    d.ellipse([c0[0] - 26 * SS, c0[1] - 30 * SS, c0[0] - 8 * SS, c0[1] - 16 * SS], fill=(255, 252, 235, 210))
    img = img.resize((n, n), Image.LANCZOS)
    img.save(os.path.join(OUT, "..", "icons", "pill.png"))


def head_cloud():
    """R6c 标题云纹：左侧一朵如意云卷 + 向右渐隐的金线（右侧由引擎水平翻转复用）。"""
    w, h = 160, 40
    W, H = w * SS, h * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cy = H * 0.5
    # 渐隐金线（两条，上粗下细）
    for x in range(int(W * 0.30), W):
        t = (x - W * 0.30) / (W * 0.70)
        a = int(230 * (1 - t) ** 1.4)
        d.line([(x, cy - SS), (x, cy + SS)], fill=GOLD + (a,))
        d.point((x, cy + SS * 4), fill=GOLD_DIM + (int(a * 0.7),))
    # 云卷：外旋 + 内旋 + 尾钩
    def spiral(ox, oy, r0, r1, a0, turns, sgn, wd, col):
        pts = []
        n = 80
        for i in range(n + 1):
            t = i / n
            a = a0 + sgn * turns * 2 * math.pi * t
            r = r0 + (r1 - r0) * t
            pts.append((ox + r * math.cos(a), oy + r * math.sin(a)))
        d.line(pts, fill=col, width=wd, joint="curve")
    s = H * 0.42
    spiral(W * 0.16, cy, s, s * 0.18, math.pi * 0.5, 0.95, 1, SS * 2 + 1, GOLD + (255,))
    spiral(W * 0.27, cy + s * 0.25, s * 0.55, s * 0.12, -math.pi * 0.5, 0.85, -1, SS * 2, GOLD + (240,))
    d.line([(W * 0.16, cy + s), (W * 0.30, cy + s * 0.8), (W * 0.32, cy)], fill=GOLD + (220,), width=SS + 1, joint="curve")
    # 一点高光宝珠
    r = SS * 2.5
    d.ellipse([W * 0.16 - r, cy - r, W * 0.16 + r, cy + r], fill=GOLD_HI + (255,))
    img = img.filter(ImageFilter.GaussianBlur(0.6)).resize((w, h), Image.LANCZOS)
    img.save(os.path.join(OUT, "head_cloud.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    # 大面板（弹出页）
    frame("panel", 128, 128, 14, (30, 24, 19), (14, 11, 9), 244, (GOLD_DIM, 2), (GOLD, 7, 1), 18)
    # 浮层小卡（目标卡、警报条底）
    frame("card", 64, 64, 10, (32, 25, 19), (16, 13, 10), 232, (GOLD_DIM, 2), None, 0)
    # 按钮：漆木 + 金边
    frame("button", 64, 64, 10, (88, 60, 36), (44, 30, 19), 255, (GOLD_DIM, 2), (INK + (0,), 3, 1), 0, highlight=46)
    frame("button_hi", 64, 64, 10, (112, 78, 44), (58, 40, 24), 255, (GOLD, 2), None, 0, highlight=60)
    frame("button_down", 64, 64, 10, (44, 30, 19), (70, 48, 28), 255, (GOLD, 2), None, 0)
    frame("button_off", 64, 64, 10, (40, 34, 28), (26, 22, 18), 235, ((90, 78, 60), 2), None, 0)
    # 侧边圆钮
    frame("round", 80, 80, 40, (60, 44, 30), (26, 20, 14), 240, (GOLD_DIM, 2), (GOLD, 5, 1), 0, highlight=40)
    # 分页：选中金底 / 未选暗底
    frame("tab_on", 64, 48, 8, (236, 204, 132), (190, 150, 80), 255, (GOLD_HI, 2), None, 0, highlight=50)
    frame("tab_off", 64, 48, 8, (34, 27, 21), (22, 18, 14), 220, (GOLD_DIM, 1), None, 0)
    # 建造卡
    frame("bcard", 96, 128, 10, (52, 38, 26), (24, 18, 13), 250, (GOLD_DIM, 2), (GOLD + (90,), 5, 1), 0, highlight=30)
    frame("bcard_lock", 96, 128, 10, (30, 26, 22), (18, 16, 14), 235, ((80, 70, 56), 2), None, 0)
    # 资源格
    frame("chip", 64, 64, 9, (12, 10, 8), (24, 19, 15), 180, (GOLD_DIM + (120,), 1), None, 0)
    topbar()
    head_cloud()
    seal()
    pill_icon()
    print("frames ok")


if __name__ == "__main__":
    main()
