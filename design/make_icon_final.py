# Liquidius app icon: silver rim, black bezel, wallpaper, glass corner brackets.
# Every layer is a circular rounded rectangle around the same corner centres, so all
# edges are exactly concentric: each radius = the next one in + the thickness between them.
import sys, math
OUT=sys.argv[1]
sys.argv=['x']
exec(open(__import__('os').path.join(__import__('os').path.dirname(__import__('os').path.abspath(__file__)),'make_icon_concepts.py')).read().split('# 1. One bold corner')[0])
R_OUT=225*S; RIM=14*S; BEZ=64*S; PAD=64*S; SW=69*S; LEG=150*S
def rr(inset, color=None):
    m=Image.new('L',(N,N),0)
    ImageDraw.Draw(m).rounded_rectangle((M+inset,M+inset,N-M-inset,N-M-inset),radius=R_OUT-inset,fill=255)
    return m
body_m=rr(0)
img=Image.new('RGBA',(N,N),(0,0,0,0))
g=Image.new('RGB',(1,256))
for i in range(256):
    k=i/255; a=(214,224,232); b=(132,138,146); g.putpixel((0,i),tuple(int(a[j]+(b[j]-a[j])*k) for j in range(3)))
rim=g.resize((N,N)).convert('RGBA'); rim.putalpha(body_m); img.alpha_composite(rim)
blk=Image.new('RGBA',(N,N),(4,4,6,255)); blk.putalpha(rr(RIM)); img.alpha_composite(blk)
w=wallpaper(); w.putalpha(rr(RIM+BEZ)); img.alpha_composite(w)
# brackets: centre line is the rounded rect at inset RIM+BEZ+PAD+SW/2, kept only near corners
ci=RIM+BEZ+PAD+SW/2; rc=R_OUT-ci
x0=y0=M+ci; x1=y1=N-M-ci
gm=Image.new('L',(N,N),0); d=ImageDraw.Draw(gm)
# outline of the concentric rounded rect (exact circular arcs, no polyline joints)
# outer edge: concentric with every other layer. Inner edge: at least INNER_R so the
# inside of each bend stays soft even though strict concentricity would make it tight.
INNER_R=max(rc-SW/2, 44*S)
d.rounded_rectangle((x0-SW/2,y0-SW/2,x1+SW/2,y1+SW/2),radius=rc+SW/2,fill=255)
d.rounded_rectangle((x0+SW/2,y0+SW/2,x1-SW/2,y1-SW/2),radius=INNER_R,fill=0)
keep=Image.new('L',(N,N),0); dk=ImageDraw.Draw(keep)
for cx,cy,sx,sy in [(x0,y0,1,1),(x1,y0,-1,1),(x0,y1,1,-1),(x1,y1,-1,-1)]:
    bx0,bx1=sorted((cx-sx*SW, cx+sx*LEG)); by0,by1=sorted((cy-sy*SW, cy+sy*LEG))
    dk.rectangle((bx0,by0,bx1,by1),fill=255)
gm=ImageChops.multiply(gm,keep); d=ImageDraw.Draw(gm)
for cx,cy,sx,sy in [(x0,y0,1,1),(x1,y0,-1,1),(x0,y1,1,-1),(x1,y1,-1,-1)]:
    for ex,ey in ((cx, cy+sy*LEG),(cx+sx*LEG, cy)):
        d.ellipse((ex-SW/2,ey-SW/2,ex+SW/2,ey+SW/2),fill=255)
glass(img,gm,blur=10)
body=body_m   # finish() clips to the body shape
finish(img,OUT)
print('radii (px @1024):',[round((R_OUT-i)/S) for i in (0,RIM,RIM+BEZ,ci)])
