# 自绘法阵贴图：同心圆 + 八组三爻 + 中心太极 + 刻度；白色带透明，游戏里着色。
from PIL import Image, ImageDraw, ImageFilter
import math
S=1024; C=S/2
im=Image.new("L",(S,S),0); d=ImageDraw.Draw(im)
def ring(r,w): d.ellipse([C-r,C-r,C+r,C+r],outline=255,width=w)
ring(500,10); ring(470,4); ring(330,8); ring(300,3); ring(160,6)
for i in range(72):  # 外圈刻度
    a=i/72*math.tau; r0,r1=(474,496) if i%3==0 else (478,488)
    d.line([C+math.cos(a)*r0,C+math.sin(a)*r0,C+math.cos(a)*r1,C+math.sin(a)*r1],fill=255,width=4)
# 八组三爻（先天序），每爻一条或断成两段
pats=[(1,1,1),(0,1,1),(1,0,1),(0,0,1),(1,1,0),(0,1,0),(1,0,0),(0,0,0)]
for k,p in enumerate(pats):
    a=k/8*math.tau-math.pi/2
    for j,yang in enumerate(p):
        r=355+j*36; half=58-j*0  # 爻长
        ux,uy=math.cos(a),math.sin(a); tx,ty=-uy,ux
        cx,cy=C+ux*r,C+uy*r
        lw=20
        if yang:
            d.line([cx-tx*half,cy-ty*half,cx+tx*half,cy+ty*half],fill=255,width=lw)
        else:
            g=12
            d.line([cx-tx*half,cy-ty*half,cx-tx*g,cy-ty*g],fill=255,width=lw)
            d.line([cx+tx*g,cy+ty*g,cx+tx*half,cy+ty*half],fill=255,width=lw)
# 两圈之间的辐条
for k in range(8):
    a=(k+0.5)/8*math.tau-math.pi/2
    d.line([C+math.cos(a)*165,C+math.sin(a)*165,C+math.cos(a)*296,C+math.sin(a)*296],fill=255,width=3)
    d.ellipse([C+math.cos(a)*232-9,C+math.sin(a)*232-9,C+math.cos(a)*232+9,C+math.sin(a)*232+9],fill=255)
# 太极
R=140
tj=Image.new("L",(S,S),0); t=ImageDraw.Draw(tj)
t.pieslice([C-R,C-R,C+R,C+R],-90,90,fill=255)
t.ellipse([C-R/2,C-R,C+R/2,C],fill=0); t.ellipse([C-R/2,C,C+R/2,C+R],fill=255)
t.ellipse([C-16,C-R/2-16,C+16,C-R/2+16],fill=255); t.ellipse([C-16,C+R/2-16,C+16,C+R/2+16],fill=0)
im=Image.composite(Image.new("L",(S,S),255),im,tj.point(lambda v:255 if v>128 else 0))
d=ImageDraw.Draw(im); 
# 太极阴半边留暗（透明度 35%）
dark=Image.new("L",(S,S),0); dd=ImageDraw.Draw(dark)
dd.ellipse([C-R,C-R,C+R,C+R],fill=90)
im=Image.eval(Image.merge("L",[im]),lambda v:v)
a=Image.composite(im,dark,im)
glow=a.filter(ImageFilter.GaussianBlur(10)).point(lambda v:int(v*0.6))
a=Image.eval(Image.blend(glow,a,0.75),lambda v:min(255,int(v*1.25)))
out=Image.merge("RGBA",[Image.new("L",(S,S),255)]*3+[a]).resize((512,512),Image.LANCZOS)
out.save("art/fx/rune_circle.png")
