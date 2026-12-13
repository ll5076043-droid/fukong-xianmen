# 自绘孔明灯贴图（R5b 天灯）：纸罩暖光渐变 + 竹篾竖纹 + 底部火光 + 纸纹噪点，带透明。
from PIL import Image, ImageDraw, ImageFilter
import random, math
W,H=128,192
im=Image.new("RGBA",(W,H),(0,0,0,0))
px=im.load()
random.seed(7)
top,bot=18,170
for y in range(top,bot):
    t=(y-top)/(bot-top)
    half=34+18*math.sin(min(1,t*1.15)*math.pi*0.55)   # 上窄下宽的灯罩
    for x in range(W):
        dx=(x-W/2)/half
        if abs(dx)>1: continue
        edge=1-dx*dx
        glow=0.45+0.55*t                                # 越靠下越亮（火在底部）
        r=255; g=int(120+110*glow*edge); b=int(40+90*glow*edge*edge)
        n=random.randint(-14,14)                        # 纸纹
        rib=0.82 if abs(((dx+1)*3.5)%1-0.5)<0.06 else 1.0   # 竹篾
        a=int(255*min(1,0.55+0.45*edge)*rib)
        px[x,y]=(min(255,r+n),max(0,min(255,int(g*rib)+n)),max(0,min(255,int(b*rib)+n)),a)
d=ImageDraw.Draw(im)
d.ellipse([W/2-30,top-6,W/2+30,top+8],fill=(150,70,30,255))       # 顶口
d.ellipse([W/2-50,bot-8,W/2+50,bot+8],outline=(120,60,25,255),width=4)  # 底圈
fl=Image.new("RGBA",(W,H),(0,0,0,0)); fd=ImageDraw.Draw(fl)
fd.ellipse([W/2-14,bot-10,W/2+14,bot+18],fill=(255,240,170,255))
fl=fl.filter(ImageFilter.GaussianBlur(5))
im=Image.alpha_composite(im,fl)
im.save("art/fx/sky_lantern.png")
print("ok")
