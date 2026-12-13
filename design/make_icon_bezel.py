import sys
OUT=sys.argv[1] if len(sys.argv)>1 else '/tmp/mb/final.png'
sys.argv=['x']
exec(open('/tmp/tools/concepts.py').read().split('# 1. One bold corner')[0])
from PIL import ImageFont
def offset_poly(pts, d):
    """Parallel curve: move every point d inward along its normal (true concentric offset)."""
    import math
    n=len(pts); out=[]
    # polygon is clockwise in image coords -> inward normal is to the right of travel
    for i in range(n):
        x0,y0=pts[i-1]; x1,y1=pts[(i+1)%n]
        tx,ty=x1-x0,y1-y0; l=math.hypot(tx,ty) or 1
        nx,ny=-ty/l, tx/l
        out.append((pts[i][0]+nx*d, pts[i][1]+ny*d))
    return out
OUTER=rrect(M,M,N-M,N-M,BR)
import math
# make sure normal points inward: test with centre distance
t=offset_poly(OUTER,10)
if math.hypot(t[0][0]-N/2,t[0][1]-N/2) > math.hypot(OUTER[0][0]-N/2,OUTER[0][1]-N/2):
    _op=offset_poly; offset_poly=lambda p,d:_op(p,-d)
RIMW=14*S; BEZ=64*S
def base():
    img=Image.new('RGBA',(N,N),(0,0,0,0))
    g=Image.new('RGB',(1,256))
    for i in range(256):
        k=i/255; a=(214,224,232); b=(132,138,146); g.putpixel((0,i),tuple(int(a[j]+(b[j]-a[j])*k) for j in range(3)))
    rim=g.resize((N,N)).convert('RGBA'); img.alpha_composite(rim)
    bm=mask(offset_poly(OUTER,RIMW))
    blk=Image.new('RGBA',(N,N),(4,4,6,255)); blk.putalpha(bm); img.alpha_composite(blk)
    scr=offset_poly(OUTER,RIMW+BEZ)
    sm=mask(scr)
    w=wallpaper(); w.putalpha(sm); img.alpha_composite(w)
    xs=[p[0] for p in scr]; ins=min(xs)
    # effective corner radius of the screen = outer radius minus total inset
    return img, ins, max(BR*1.528-(RIMW+BEZ), 40*S)/1.528
# Final: option A, glass corner brackets moved further in from the bezel
img,ins,sr=base()
gm=Image.new('L',(N,N),0); d=ImageDraw.Draw(gm)
import math
pad=84*S; sw=40*S; R=max(sr*1.528-pad,30*S)*0.75+20*S; leg=R+64*S
for sx,sy in [(1,1),(-1,1),(1,-1),(-1,-1)]:
    ox=ins+pad if sx>0 else N-ins-pad; oy=ins+pad if sy>0 else N-ins-pad
    pts=[]
    for t in range(0,91,3):
        a=math.radians(180+t)
        pts.append((ox+sx*(R+R*math.cos(a)), oy+sy*(R+R*math.sin(a))))
    line=[(ox, oy+sy*leg)]+pts+[(ox+sx*leg, oy)]
    d.line(line,fill=255,width=sw,joint='curve')
    for ex,ey in [line[0],line[-1]]: d.ellipse((ex-sw/2,ey-sw/2,ex+sw/2,ey+sw/2),fill=255)
glass(img,gm,blur=10)
finish(img,OUT)
