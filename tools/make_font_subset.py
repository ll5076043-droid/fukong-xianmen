#!/usr/bin/env python3
"""重新生成游戏字体子集 fonts/wenkai.ttf。

源字体：霞鹜文楷 LXGW WenKai v1.530 Medium（SIL OFL 1.1）
  https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKai-Medium.ttf
  sha256 f4b8a34d1f838fe411540cb7c97b1c384ac9738a876c4104500bc42508b2312a
收字：游戏源码与数据里出现的全部字符 + GB2312 一级汉字（3755 个，覆盖 AI 生成文本和玩家输入的常用字）+ ASCII 与中文标点。
改名：OFL 规定修改版（子集也算）不得使用保留字体名「霞鹜」「LXGW」等，所以家族名改为「Fukong Kai」，版权与许可字段原样保留。
用法：python3 tools/make_font_subset.py <源字体路径>
"""
import glob, json, sys, hashlib
from fontTools.ttLib import TTFont
from fontTools import subset

SRC = sys.argv[1] if len(sys.argv) > 1 else "/home/daytona/fontsrc/LXGWWenKai-Medium.ttf"
SHA = "f4b8a34d1f838fe411540cb7c97b1c384ac9738a876c4104500bc42508b2312a"
assert hashlib.sha256(open(SRC, "rb").read()).hexdigest() == SHA, "源字体不是 v1.530 Medium"

def game_chars():
    out = set()
    for f in glob.glob("core/*.gd") + glob.glob("scenes/*.gd") + ["main.gd"] + glob.glob("data/*.json") + ["audio/CREDITS.txt"]:
        t = open(f, encoding="utf-8").read()
        if f.endswith(".json"):
            t = json.dumps(json.load(open(f, encoding="utf-8")), ensure_ascii=False)
        out |= {ord(c) for c in t if ord(c) > 127}
    return out

gb1 = set()
for hi in range(0xB0, 0xD8):
    for lo in range(0xA1, 0xFF):
        try:
            gb1.add(ord(bytes([hi, lo]).decode("gb2312")))
        except UnicodeDecodeError:
            pass
base = set(range(0x20, 0x7F)) | set(range(0x3000, 0x3040)) | set(range(0xFF00, 0xFF66)) | set(range(0x2010, 0x2030)) | {0xB0, 0xB1, 0xB7, 0x2192, 0x2212, 0x2264, 0x2265, 0x25CB, 0x2713, 0x2717, 0x26A0}

font = TTFont(SRC)
have = set(font.getBestCmap())
want = (game_chars() | gb1 | base) & have
o = subset.Options()
o.layout_features = ["*"]
o.name_IDs = ["*"]
o.name_languages = ["*"]
o.notdef_outline = True
o.hinting = False
s = subset.Subsetter(o)
s.populate(unicodes=sorted(want))
s.subset(font)
# OFL 保留字体名：子集改名
NEW = {1: "Fukong Kai", 2: "Regular", 3: "Fukong Kai Subset:1.530", 4: "Fukong Kai", 6: "FukongKai-Subset", 16: "Fukong Kai", 17: "Regular"}
for r in list(font["name"].names):
    if r.nameID in NEW:
        r.string = NEW[r.nameID]
    elif r.nameID in (18, 21, 22, 25):
        font["name"].names.remove(r)
font.save("fonts/wenkai.ttf")
print("FONT_SUBSET_OK chars=%d" % len(want))
