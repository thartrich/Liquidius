# DMG window backgrounds for Liquidius, in a light and a dark style.
# Each shows the wallpaper as a rounded "screen" inside a black bezel, a menu bar with the
# Apple logo / Liquidius / File / Edit, and two overlapping windows (a calendar and a notes
# window). Writes Resources/dmg/background-{light,dark}.png (660x400) and @2x (1320x800).
import os, io
import cairosvg
from PIL import Image, ImageDraw, ImageFilter, ImageFont
HERE=os.path.dirname(os.path.abspath(__file__)); BASE=os.path.dirname(HERE)
S=2; W,H=660*S,400*S
BZ=14*S; R=20*S
OX=OY=0  # shifts the windows, used by the README hero
MS=TL=1.0  # menu bar and traffic light scale, smaller in the README hero
SF='/System/Library/Fonts/SFNS.ttf'
def font(size, weight='Medium'):
    if os.path.exists(SF):
        f=ImageFont.truetype(SF,int(size))
        try: f.set_variation_by_name(weight)
        except Exception: pass
        return f
    return ImageFont.truetype(f'/usr/share/fonts/opentype/inter/Inter-{weight}.otf',int(size))

STYLES={
 'light':dict(wall='dmg-wallpaper-light.jpg',menu=(16,20,34,255),win=(250,250,252,245),bar=(236,237,241,255),
              line=(222,224,230,255),text=(28,30,36,255),sub=(140,144,152,255),muted=(205,208,214,255),
              shadow=(0,10,40,95),rim=(212,214,220,255)),
 'dark': dict(wall='dmg-wallpaper-dark.jpg',menu=(240,242,248,255),win=(34,35,40,245),bar=(44,45,51,255),
              line=(58,60,67,255),text=(236,238,242,255),sub=(150,154,164,255),muted=(70,73,82,255),
              shadow=(0,0,0,150),rim=(66,68,76,255)),
}
def mix(c,bg,a):  # blend colour c over bg at alpha a, opaque result (ImageDraw doesn't blend)
    return tuple(int(c[i]*a+bg[i]*(1-a)) for i in range(3))+(bg[3],)
ACCENT=[(255,69,58),(10,132,255),(48,209,88),(255,159,10),(191,90,242)]

def render(name,st):
    img=Image.new('RGBA',(W,H),(6,6,8,255))
    sw,sh=W-2*BZ,H-2*BZ
    wall=Image.open(os.path.join(HERE,st['wall'])).convert('RGBA')
    sc=max(sw/wall.width,sh/wall.height); wall=wall.resize((int(wall.width*sc)+1,int(wall.height*sc)+1),Image.LANCZOS)
    wall=wall.crop(((wall.width-sw)//2,(wall.height-sh)//2,(wall.width-sw)//2+sw,(wall.height-sh)//2+sh))
    m=Image.new('L',(sw,sh),0); ImageDraw.Draw(m).rounded_rectangle((0,0,sw-1,sh-1),radius=R,fill=255)
    img.paste(wall,(BZ,BZ),m)
    SCREEN=Image.new('L',(W,H),0); ImageDraw.Draw(SCREEN).rounded_rectangle((BZ,BZ,W-BZ-1,H-BZ-1),radius=R,fill=255)
    def put(layer):
        layer.putalpha(Image.composite(layer.getchannel('A'),Image.new('L',(W,H),0),SCREEN)); img.alpha_composite(layer)

    def window(x,y,w,h,content):
        x,y,w,h=(x+OX)*S,(y+OY)*S,w*S,h*S; r=11*S
        sh_=Image.new('RGBA',(W,H),(0,0,0,0))
        ImageDraw.Draw(sh_).rounded_rectangle((x,y+10*S,x+w,y+h+10*S),radius=r,fill=st['shadow'])
        put(sh_.filter(ImageFilter.GaussianBlur(16*S)))
        lay=Image.new('RGBA',(W,H),(0,0,0,0)); dl=ImageDraw.Draw(lay)
        dl.rounded_rectangle((x,y,x+w,y+h),radius=r,fill=st['win'],outline=st['rim'],width=S)
        content(dl,x,y,w,h)
        for i,n in enumerate(['light-red','light-yellow','light-green']):
            L=Image.open(io.BytesIO(cairosvg.svg2png(url=os.path.join(HERE,f'{n}.svg'),output_width=int(12*S*TL),output_height=int(12*S*TL)))).convert('RGBA')
            lay.alpha_composite(L,(x+int((14+i*20*TL)*S),y+int((14+6*(1-TL))*S)))
        put(lay)

    def calendar(d,x,y,w,h):
        top=y+56*S
        d.text((x+16*S,top),'April',font=font(17*S,'Bold'),fill=st['text'],anchor='ls')
        gx,gy=x+8*S,top+12*S; gw,gh=w-16*S,y+h-10*S-gy
        cw=gw/7
        for i,dname in enumerate(['Sun','Mon','Tue','Wed','Thu','Fri','Sat']):
            d.text((gx+cw*(i+1)-6*S,gy+6*S),dname,font=font(8*S,'Medium'),fill=st['sub'],anchor='rm')
        gy+=14*S; rows=5; ch=(y+h-8*S-gy)/rows
        for rr in range(rows+1):
            d.line([(gx,gy+rr*ch),(gx+gw,gy+rr*ch)],fill=st['line'],width=S)
        events={3:(1,''),9:(0,''),17:(2,''),22:(3,''),24:(0,''),28:(4,'')}
        for rr in range(rows):
            for c in range(7):
                day=rr*7+c-2  # April 1 on a Wednesday
                if not 1<=day<=30: continue
                cx,cy=gx+cw*(c+1)-6*S,gy+rr*ch+9*S
                if day==1:
                    d.ellipse((cx-9*S,cy-8*S,cx+3*S,cy+4*S),fill=(255,69,58))
                    d.text((cx-3*S,cy-2*S),str(day),font=font(8*S,'Bold'),fill=(255,255,255),anchor='mm')
                else:
                    d.text((cx,cy-2*S),str(day),font=font(8*S,'Medium'),fill=st['text'] if c not in(0,6) else st['sub'],anchor='rm')
                if day in events:
                    k,t=events[day]; ex=gx+cw*c+3*S; ey=gy+rr*ch+16*S
                    col=ACCENT[k]; d.rounded_rectangle((ex,ey,ex+cw-6*S,ey+9*S),radius=2*S,fill=mix(col,st['win'],0.25 if name=='light' else 0.4))
                    d.rounded_rectangle((ex,ey,ex+2*S,ey+9*S),radius=1*S,fill=col+(255,))
    def notes(d,x,y,w,h):
        side=int(w*0.36)
        d.rounded_rectangle((x+S,y+S,x+side,y+h-S),radius=10*S,fill=st['bar'])
        d.rectangle((x+side-11*S,y+S,x+side,y+h-S),fill=st['bar'])
        d.line([(x+side,y),(x+side,y+h)],fill=st['line'],width=S)
        for i in range(5):
            yy=y+44*S+i*34*S
            if i==0: d.rounded_rectangle((x+8*S,yy-6*S,x+side-8*S,yy+26*S),radius=6*S,fill=mix((255,204,0),st['bar'],0.85))
            d.rounded_rectangle((x+16*S,yy,x+16*S+[70,58,80,50,64][i]*S,yy+6*S),radius=3*S,fill=(120,120,126) if i==0 else st['muted'])
            d.rounded_rectangle((x+16*S,yy+12*S,x+16*S+[46,62,40,56,38][i]*S,yy+17*S),radius=3*S,fill=st['muted'])
        tx=x+side+18*S
        d.text((tx,y+56*S),'Liquidius',font=font(15*S,'Bold'),fill=st['text'],anchor='ls')
        for i,lw in enumerate([150,170,120,160,90,0,140,165,110]):
            if lw: d.rounded_rectangle((tx,y+72*S+i*15*S,tx+min(lw*S,x+w-tx-20*S),y+78*S+i*15*S),radius=3*S,fill=st['muted'])

    window(40,62,352,262,calendar)
    window(326,146,300,220,notes)

    # transparent menu bar
    my=BZ+14*S
    logo=Image.open(io.BytesIO(cairosvg.svg2png(url=os.path.join(HERE,'menu-logo.svg'),output_width=int(13*S*MS*814/1000),output_height=int(13*S*MS)))).convert('RGBA')
    tint=Image.new('RGBA',logo.size,st['menu']); tint.putalpha(logo.getchannel('A'))
    lx=BZ+30*S; img.alpha_composite(tint,(lx,int(my-6.5*S*MS)))
    d=ImageDraw.Draw(img); f=font(12*S*MS); x=lx+logo.width+16*S*MS
    for word in ['Liquidius','File','Edit']:
        d.text((x,my),word,font=font(12*S*MS,'Bold' if word=='Liquidius' else 'Medium'),fill=st['menu'],anchor='lm')
        x+=d.textlength(word,font=f)+16*S*MS

    if name.startswith('hero'): return img
    out=os.path.join(BASE,'Resources','dmg'); os.makedirs(out,exist_ok=True)
    img.convert('RGB').save(os.path.join(out,f'background-{name}@2x.png'))
    img.convert('RGB').resize((W//2,H//2),Image.LANCZOS).save(os.path.join(out,f'background-{name}.png'))

for n,st in STYLES.items(): render(n,st)

# README hero: the same desktop at 16:9, with Liquidius' rounded corners, inside the
# Studio Display frame (design/studio-display.svg; its screen sits 69 units in from the edge).
FW,FH,FB=3089,1798.45,69
OUTW=1600
frame=Image.open(io.BytesIO(cairosvg.svg2png(url=os.path.join(HERE,'studio-display.svg'),output_width=OUTW))).convert('RGBA')
k=OUTW/FW
sx,sy=round(FB*k),round(FB*k); sw,sh=round((FW-2*FB)*k),round((FH-2*FB)*k)
S=3; W,H=704*S,396*S; BZ=0; R=7*S; OX,OY=22,-4; MS=0.75; TL=0.75
docs=os.path.join(BASE,'docs'); os.makedirs(docs,exist_ok=True)
for n,st in STYLES.items():
    scene=render('hero-'+n,st).resize((sw,sh),Image.LANCZOS)
    out=frame.copy(); out.alpha_composite(scene,(sx,sy))
    out.save(os.path.join(docs,f'hero-{n}.png'),optimize=True)
