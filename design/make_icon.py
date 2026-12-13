import os as _os
BASE=_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))  # the Liquidius folder
import sys, math
from PIL import Image, ImageDraw, ImageFilter, ImageChops
S=4  # supersample
N=1024*S
WALL=sys.argv[1]; OUT=sys.argv[2]

def bez(p0,p1,p2,p3,n=40):
    return [((1-t)**3*p0[0]+3*(1-t)**2*t*p1[0]+3*(1-t)*t*t*p2[0]+t**3*p3[0],
             (1-t)**3*p0[1]+3*(1-t)**2*t*p1[1]+3*(1-t)*t*t*p2[1]+t**3*p3[1]) for t in [i/n for i in range(n+1)]]

def corner_pts(r):
    # continuous corner around origin, x along top edge, y down the left edge (inward axes)
    P=lambda x,y:(x*r,y*r)
    pts=bez(P(1.52866483,0),P(1.08849323,0),P(0.86840689,0),P(0.66993427,0.065496))
    pts+=bez(P(0.63149399,0.074911),P(0.37282392,0.16905899),P(0.16905899,0.37282392),P(0.074911,0.63149399))
    pts+=bez(P(0.065496,0.66993427),P(0,0.86840689),P(0,1.08849323),P(0,1.52866483))
    return pts

def rrect(x0,y0,x1,y1,r):
    """continuous rounded rect polygon"""
    c=corner_pts(r)
    tl=[(x0+y, y0+x) for x,y in c]            # from left edge going up to top edge... order
    tl=[(x0+px,y0+py) for px,py in reversed(c)]  # starts on left edge, ends on top edge
    tr=[(x1-py,y0+px) for px,py in c]  # hmm placeholder
    # build properly: go clockwise starting top edge
    pts=[]
    pts+= [(x0+px,y0+py) for px,py in reversed(c)][::-1][::-1]
    pts=[]
    # top-left: from left edge (0,1.5r) to top edge (1.5r,0)
    pts+=[(x0+px,y0+py) for px,py in reversed(c)]
    # top-right: from top edge to right edge
    pts+=[(x1-px,y0+py) for px,py in c]
    # bottom-right: from right edge to bottom edge
    pts+=[(x1-px,y1-py) for px,py in reversed(c)]
    # bottom-left: from bottom edge to left edge
    pts+=[(x0+px,y1-py) for px,py in c]
    return pts

def mask_poly(pts):
    m=Image.new('L',(N,N),0); ImageDraw.Draw(m).polygon(pts,fill=255); return m

def lingrad(c0,c1,vertical=True):
    g=Image.new('RGB',(1,256))
    for i in range(256):
        t=i/255; g.putpixel((0,i),tuple(int(c0[k]+(c1[k]-c0[k])*t) for k in range(3)))
    return g.resize((N,N))

canvas=Image.new('RGBA',(N,N),(0,0,0,0))
# icon body (Apple grid: 824 body, 100 margin)
m=100*S; body=rrect(m,m,N-m,N-m,185*S/1.528*1.2)
body_mask=mask_poly(body)
# shadow
sh=Image.new('RGBA',(N,N),(0,0,0,0)); shm=body_mask.filter(ImageFilter.GaussianBlur(14*S))
sh.putalpha(shm.point(lambda v:int(v*0.35)))
canvas.alpha_composite(sh,(0,10*S))
# aluminium rim
rim=lingrad((226,232,238),(150,156,164)).convert('RGBA'); rim.putalpha(body_mask)
canvas.alpha_composite(rim)
# black bezel inset
b=12*S; bez_mask=mask_poly(rrect(m+b,m+b,N-m-b,N-m-b,(185-b)*S/1.528*1.2/ S * S if False else (185*1.2-b)*S/1.528))
black=Image.new('RGBA',(N,N),(8,8,10,255)); black.putalpha(bez_mask); canvas.alpha_composite(black)

# screen: top-left corner visible, extends past bottom-right (clipped by bezel mask)
sx=sy=226*S; R=150*S
scr_mask=mask_poly(rrect(sx,sy,N*2,N*2,R))
scr_mask=ImageChops.multiply(scr_mask,bez_mask)
w=Image.open(WALL).convert('RGB')
W,H=w.size
crop=w.crop((0,int(H*0.04),int(H*0.95),int(H*0.99)))   # top-left area: sky + mountains
size=N-sx
crop=crop.resize((size,size),Image.LANCZOS)
scr=Image.new('RGBA',(N,N),(0,0,0,0)); scr.paste(crop,(sx,sy))
scr.putalpha(scr_mask); canvas.alpha_composite(scr)

# menu bar: translucent white strip
mb_h=72*S
mb=Image.new('RGBA',(N,N),(0,0,0,0)); d=ImageDraw.Draw(mb)
d.rectangle((sx,sy,N,sy+mb_h),fill=(255,255,255,0))
mb.putalpha(ImageChops.multiply(mb.getchannel('A'),scr_mask)); canvas.alpha_composite(mb)
# stand-in menu glyph: small rounded-corner mark (instead of Apple's logo)
g=Image.new('RGBA',(N,N),(0,0,0,0)); d=ImageDraw.Draw(g)
gx,gy=sx+150*S, sy+76*S
gx=350*S
gs=22*S
# menu bar logo from an optional SVG (argv[3]), centred at gx, gy
if len(sys.argv) > 3:
    import cairosvg, io
    lh = int(86*S); lw = int(lh*814/1000)
    png = cairosvg.svg2png(url=sys.argv[3], output_width=lw, output_height=lh)
    logo = Image.open(io.BytesIO(png)).convert('RGBA')
    tint = Image.new('RGBA', logo.size, (16,20,34,255)); tint.putalpha(logo.getchannel('A'))
    g.alpha_composite(tint, (int(gx-lw/2), int(gy-lh/2-2*S)))
canvas.alpha_composite(g)
# menu text stubs
d=ImageDraw.Draw(canvas)
from PIL import ImageFont
import os
SF = '/System/Library/Fonts/SFNS.ttf'   # SF Pro, present on every Mac
if os.path.exists(SF):
    font = ImageFont.truetype(SF, int(77*S))
    try: font.set_variation_by_name('Medium')
    except Exception: pass
else:  # not on a Mac: Inter Medium is the closest free match
    font = ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-Medium.otf', int(77*S))
x = 422*S
for word in ['File', 'Edit']:
    d.text((x, gy), word, font=font, fill=(16,20,34,255), anchor='lm')
    x += d.textlength(word, font=font) + 51*S

# window chip like the appearance thumbnails
win=Image.new('RGBA',(N,N),(0,0,0,0)); d=ImageDraw.Draw(win)
wx,wy=int(gx-int(86*S*814/1000)/2),520*S
d.rounded_rectangle((wx,wy,N+200*S,N+200*S),radius=56*S,fill=(246,247,250,245))
import cairosvg, io, os
here=os.path.dirname(os.path.abspath(__file__))
lights=[]
for name in ['light-red.svg','light-yellow.svg','light-green.svg']:
    p=os.path.join(here,name)
    if not os.path.exists(p): p=os.path.join(BASE+'/design',name)
    lights.append(Image.open(io.BytesIO(cairosvg.svg2png(url=p,output_width=40*S,output_height=40*S))).convert('RGBA'))
for i,L in enumerate(lights):
    cx=wx+70*S+i*62*S; cy=wy+66*S
    win.alpha_composite(L,(int(cx-20*S),int(cy-20*S)))
# blue pill
ws=Image.new('RGBA',(N,N),(0,0,0,0)); ws.putalpha(win.getchannel('A').filter(ImageFilter.GaussianBlur(18*S)).point(lambda v:int(v*0.35)))
ws.putalpha(ImageChops.multiply(ws.getchannel('A'),scr_mask)); canvas.alpha_composite(ws,(0,0))
win.putalpha(ImageChops.multiply(win.getchannel('A'),scr_mask)); canvas.alpha_composite(win)

# subtle glass highlight on screen
hl=Image.new('RGBA',(N,N),(255,255,255,0)); d=ImageDraw.Draw(hl)
d.polygon([(sx,sy),(N*0.75,sy),(sx,N*0.75)],fill=(255,255,255,22))
hl=hl.filter(ImageFilter.GaussianBlur(90*S))
hl.putalpha(ImageChops.multiply(hl.getchannel('A'),scr_mask)); canvas.alpha_composite(hl)

canvas=canvas.resize((1024,1024),Image.LANCZOS)
canvas.save(OUT)
