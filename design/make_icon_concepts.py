import sys, io, math
sys.path.insert(0,'/tmp/tools')
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageEnhance
import cairosvg
S=4; N=1024*S
WALL='/mnt/user-data/uploads/3c7a2520-Screenshot_2026-12-13_at_2.08.09PM.png'
def bez(p0,p1,p2,p3,n=40):
    return [((1-t)**3*p0[0]+3*(1-t)**2*t*p1[0]+3*(1-t)*t*t*p2[0]+t**3*p3[0],(1-t)**3*p0[1]+3*(1-t)**2*t*p1[1]+3*(1-t)*t*t*p2[1]+t**3*p3[1]) for t in [i/n for i in range(n+1)]]
def corner_pts(r):
    P=lambda x,y:(x*r,y*r)
    pts=bez(P(1.52866483,0),P(1.08849323,0),P(0.86840689,0),P(0.66993427,0.065496))
    pts+=bez(P(0.63149399,0.074911),P(0.37282392,0.16905899),P(0.16905899,0.37282392),P(0.074911,0.63149399))
    pts+=bez(P(0.065496,0.66993427),P(0,0.86840689),P(0,1.08849323),P(0,1.52866483))
    return pts
def rrect(x0,y0,x1,y1,r):
    c=corner_pts(r); p=[]
    p+=[(x0+a,y0+b) for a,b in reversed(c)]; p+=[(x1-a,y0+b) for a,b in c]
    p+=[(x1-a,y1-b) for a,b in reversed(c)]; p+=[(x0+a,y1-b) for a,b in c]; return p
def mask(pts):
    m=Image.new('L',(N,N),0); ImageDraw.Draw(m).polygon(pts,fill=255); return m
M=100*S; BR=185*S/1.528*1.2
body=mask(rrect(M,M,N-M,N-M,BR))
def wallpaper(crop_box=None):
    w=Image.open(WALL).convert('RGB'); W,H=w.size
    box=crop_box or ((W-H)//2-200, 0, (W-H)//2-200+H, H)
    return w.crop(box).resize((N,N),Image.LANCZOS).convert('RGBA')
def finish(img,out):
    sh=Image.new('RGBA',(N,N),(0,0,0,0)); sh.putalpha(body.filter(ImageFilter.GaussianBlur(14*S)).point(lambda v:int(v*0.3)))
    base=Image.new('RGBA',(N,N),(0,0,0,0)); base.alpha_composite(sh,(0,10*S))
    img=img.copy(); img.putalpha(ImageChops.multiply(img.getchannel('A'),body)); base.alpha_composite(img)
    base.resize((1024,1024),Image.LANCZOS).save(out)
def glass(img,glyph_mask,blur=10):
    # frosted, brightened backdrop seen through the shape + top rim + shadow
    shd=Image.new('RGBA',(N,N),(0,0,0,0)); shd.putalpha(glyph_mask.filter(ImageFilter.GaussianBlur(16*S)).point(lambda v:int(v*0.30)))
    img.alpha_composite(shd,(0,8*S))
    bd=img.convert('RGB').resize((int(N*1.06),)*2,Image.LANCZOS).crop((int(N*0.03),)*2+(int(N*0.03)+N,)*2)
    bd=bd.filter(ImageFilter.GaussianBlur(blur*S)); bd=ImageEnhance.Brightness(bd).enhance(1.45); bd=ImageEnhance.Color(bd).enhance(0.8)
    l=bd.convert('RGBA'); l.alpha_composite(Image.new('RGBA',(N,N),(255,255,255,70))); l.putalpha(glyph_mask); img.alpha_composite(l)
    for col,dy in [((255,255,255,235),6*S),((10,20,60,70),-5*S)]:
        m=ImageChops.subtract(glyph_mask,ImageChops.offset(glyph_mask,0,dy))
        r=Image.new('RGBA',(N,N),col); r.putalpha(m.point(lambda v:int(v*col[3]/255))); img.alpha_composite(r)

# 1. One bold corner: wallpaper icon with a concentric black corner at top-left
img=wallpaper()
t=150*S  # bezel thickness
outer=rrect(M,M,N-M,N-M,BR)
inner_r=BR*1.9
blk=Image.new('L',(N,N),0); d=ImageDraw.Draw(blk); d.polygon(outer,fill=255)
# screen = inset rect, extends off the bottom-right so only the top-left corner shows
d.polygon(rrect(M+t,M+t,N*2,N*2,inner_r),fill=0)
b=Image.new('RGBA',(N,N),(6,6,10,255)); b.putalpha(blk); img.alpha_composite(b)
img.save('/tmp/mb/c1raw.png'); finish(img,'/tmp/mb/concept1.png')

# 2. Glass corner brackets (G3 mark) over the wallpaper
img=wallpaper()
png=cairosvg.svg2png(url='/mnt/project-files/Liquidius/design/menubar/menubar-icon-final.svg',output_width=int(N*0.5),output_height=int(N*0.5))
g=Image.open(io.BytesIO(png)).getchannel('A')
gm=Image.new('L',(N,N),0); gm.paste(g,(N//4,N//4))
glass(img,gm,blur=12)
finish(img,'/tmp/mb/concept2.png')

# 3. A liquid drop pouring into one rounded corner
img=Image.new('RGBA',(N,N)); 
grad=Image.new('RGB',(1,256))
for i in range(256):
    k=i/255; c0=(70,140,240); c1=(14,30,120); grad.putpixel((0,i),tuple(int(c0[j]+(c1[j]-c0[j])*k) for j in range(3)))
img=wallpaper()
dm=Image.new('L',(N,N),0); d=ImageDraw.Draw(dm)
# rounded corner stroke (bottom-left quarter of a concentric corner) — like a screen corner
R=300*S; cx,cy=N*0.66,N*0.66; w=88*S
d.arc((cx-R- w/2 - 0, cy-R- w/2, cx+R+w/2, cy+R+w/2),0,0,fill=0)
cm=Image.new('L',(N,N),0); dc=ImageDraw.Draw(cm)
x0,y0=300*S,300*S  # corner origin (top-left of the shape)
L=420*S; r=230*S
dc.rounded_rectangle((x0,y0,x0+L*2,y0+L*2),radius=r,outline=255,width=w)
# keep only the top-left L of that rounded rect
keep=Image.new('L',(N,N),0); ImageDraw.Draw(keep).rectangle((0,0,x0+L,y0+L),fill=255)
cm=ImageChops.multiply(cm,keep)
# round caps on the two ends
for (ex,ey) in [(x0+L,y0+w/2),(x0+w/2,y0+L)]:
    dc2=ImageDraw.Draw(cm); dc2.ellipse((ex-w/2,ey-w/2,ex+w/2,ey+w/2),fill=255)
# drop falling into the corner curve
dd=ImageDraw.Draw(cm); px,py,pr=x0+330*S,y0+330*S,62*S
dd.ellipse((px-pr,py-pr,px+pr,py+pr),fill=255)
dd.polygon([(px-pr*0.92,py-pr*0.4),(px+pr*0.92,py-pr*0.4),(px,py-pr*2.3)],fill=255)
glass(img,cm,blur=6)
finish(img,'/tmp/mb/concept3.png')

# 4. One bold corner + a minimal window
img=Image.open('/tmp/mb/c1raw.png')
win=Image.new('RGBA',(N,N),(0,0,0,0)); dw=ImageDraw.Draw(win)
wx,wy=420*S,470*S
dw.rounded_rectangle((wx,wy,N+300*S,N+300*S),radius=70*S,fill=(246,247,250,250))
ws=Image.new('RGBA',(N,N),(0,0,0,0)); ws.putalpha(win.getchannel('A').filter(ImageFilter.GaussianBlur(22*S)).point(lambda v:int(v*0.35)))
img.alpha_composite(ws); img.alpha_composite(win)
for i,n in enumerate(['light-red','light-yellow','light-green']):
    L=Image.open(io.BytesIO(cairosvg.svg2png(url=f'/mnt/project-files/Liquidius/design/{n}.svg',output_width=52*S,output_height=52*S))).convert('RGBA')
    img.alpha_composite(L,(wx+60*S+i*80*S,wy+52*S))
finish(img,'/tmp/mb/concept4.png')

# comparison sheet
from PIL import ImageFont
f=ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf',26)
sheet=Image.new('RGB',(1990,640),(245,245,247)); d=ImageDraw.Draw(sheet)
for i,(p,lab) in enumerate([('/tmp/mb/concept1.png','1  One bold corner'),('/tmp/mb/concept2.png','2  Glass brackets'),('/tmp/mb/concept3.png','3  Liquid corner'),('/tmp/mb/concept4.png','4  Bold corner + window')]):
    im=Image.open(p).resize((440,440),Image.LANCZOS); sheet.paste(im,(30+i*490,30),im)
    d.text((60+i*490,480),lab,font=f,fill=(40,40,40))
    for j,sz in enumerate([128,64,32]):
        sm=Image.open(p).resize((sz,sz),Image.LANCZOS); sheet.paste(sm,(60+i*490+[0,150,240][j],530+(128-sz)//2 - 20 + 20),sm)
sheet.save('/mnt/project-files/Liquidius/design/icon-concepts.png')
