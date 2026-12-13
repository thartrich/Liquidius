import os as _os
BASE=_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))  # the Liquidius folder
from PIL import Image, ImageDraw, ImageFilter, ImageFont
import io, cairosvg
S=2; W,H=420*S,701*S
F='/usr/share/fonts/opentype/inter/Inter-'
f13=ImageFont.truetype(F+'Regular.otf',13*S); f12=ImageFont.truetype(F+'Regular.otf',12*S)
img=Image.new('RGBA',(W+80*S,H+80*S),(0,0,0,0))
# window shadow + body
sh=Image.new('L',img.size,0); ImageDraw.Draw(sh).rounded_rectangle((40*S,48*S,40*S+W,40*S+H),radius=16*S,fill=110)
sh=sh.filter(ImageFilter.GaussianBlur(18*S)); img.paste((0,0,0,255),(0,0),sh)
ox,oy=40*S,40*S
d=ImageDraw.Draw(img)
d.rounded_rectangle((ox,oy,ox+W,oy+H),radius=16*S,fill=(255,255,255,255),outline=(200,200,200,255),width=1)
# traffic lights
for i,n in enumerate(['light-red','light-yellow','light-green']):
    L=Image.open(io.BytesIO(cairosvg.svg2png(url=f'{BASE}/design/{n}.svg',output_width=12*S,output_height=12*S))).convert('RGBA')
    img.alpha_composite(L,(ox+14*S+i*20*S,oy+12*S))
x0=ox+22*S; y=oy+34*S
# preview
pw,ph=376*S,190*S
d.rounded_rectangle((x0,y,x0+pw,y+ph),radius=13*S+6*S,fill=(0,0,0,255))  # concentric: inner 13 + bezel 6
wall=Image.open(BASE+'/Resources/Wallpaper.jpg').convert('RGBA')
iw,ih=pw-12*S,ph-12*S
sc=max(iw/wall.width,ih/wall.height); wall=wall.resize((int(wall.width*sc)+1,int(wall.height*sc)+1),Image.LANCZOS)
wall=wall.crop(((wall.width-iw)//2,(wall.height-ih)//2,(wall.width-iw)//2+iw,(wall.height-ih)//2+ih))
m=Image.new('L',(iw,ih),0); ImageDraw.Draw(m).rounded_rectangle((0,0,iw-1,ih-1),radius=13*S,fill=255)
img.paste(wall,(x0+6*S,y+6*S),m)
# glass lettering, centred on the wallpaper: blurred, magnified, brightened wallpaper seen
# through the letters, plus a bright top rim, dark bottom rim and soft shadow
from PIL import ImageEnhance, ImageChops
fn=ImageFont.truetype(F+'Bold.otf',42*S)
cxw,cyw=x0+pw//2,y+ph//2
tm=Image.new('L',img.size,0); ImageDraw.Draw(tm).text((cxw,cyw),'Liquidius',font=fn,fill=255,anchor='mm')
shd=Image.new('RGBA',img.size,(0,0,0,0)); shd.putalpha(tm.filter(ImageFilter.GaussianBlur(8*S)).point(lambda v:int(v*0.22)))
img.alpha_composite(shd,(0,3*S))
bw=wall.resize((int(iw*1.08),int(ih*1.08)),Image.LANCZOS)
bw=bw.crop(((bw.width-iw)//2,(bw.height-ih)//2,(bw.width-iw)//2+iw,(bw.height-ih)//2+ih)).filter(ImageFilter.GaussianBlur(6*S))
bw=ImageEnhance.Brightness(bw).enhance(1.25); bw=ImageEnhance.Color(bw).enhance(1.25)
layer=Image.new('RGBA',img.size,(0,0,0,0)); layer.paste(bw,(x0+6*S,y+6*S))
layer.alpha_composite(Image.new('RGBA',img.size,(255,255,255,46)))
layer.putalpha(tm); img.alpha_composite(layer)
def rim(col,dy):
    sh_=ImageChops.offset(tm,0,dy); m=ImageChops.subtract(tm,sh_)
    l=Image.new('RGBA',img.size,col); l.putalpha(m.point(lambda v:int(v*col[3]/255))); img.alpha_composite(l)
rim((255,255,255,230),int(1.5*S)); rim((0,0,0,50),-int(1.2*S))
# checkboxes
for cx,cy in [(x0+18*S,y+18*S),(x0+pw-18*S-16*S,y+18*S),(x0+18*S,y+ph-18*S-16*S),(x0+pw-18*S-16*S,y+ph-18*S-16*S)]:
    d.rounded_rectangle((cx,cy,cx+16*S,cy+16*S),radius=4*S,fill=(0,122,255,255))
    d.line([(cx+4*S,cy+8.5*S),(cx+7*S,cy+11.5*S),(cx+12*S,cy+5*S)],fill='white',width=int(2*S),joint='curve')
y+=ph+16*S
def card(y,rows):
    h=44*S*len(rows)
    d.rounded_rectangle((x0,y,x0+pw,y+h),radius=12*S,fill=(244,244,245,255))
    for i,(label,kind,val) in enumerate(rows):
        ry=y+i*44*S; cy=ry+22*S
        d.text((x0+14*S,cy),label,font=f13,fill=(30,30,30),anchor='lm')
        rx=x0+pw-14*S
        if kind=='popup':
            tw=d.textlength(val,font=f13)
            d.text((rx-18*S,cy),val,font=f13,fill=(30,30,30),anchor='rm')
            d.text((rx,cy),'⌃',font=f12,fill=(90,90,90),anchor='rm')
            d.line([(rx-10*S,cy-3*S),(rx-6*S,cy-6*S),(rx-2*S,cy-3*S)],fill=(90,90,90),width=int(1.5*S))
            d.line([(rx-10*S,cy+3*S),(rx-6*S,cy+6*S),(rx-2*S,cy+3*S)],fill=(90,90,90),width=int(1.5*S))
            # erase the text caret glyph area drawn above
            d.rectangle((rx-12*S,cy-9*S,rx+1*S,cy-7*S),fill=(244,244,245))
        elif kind=='slider':
            SWD=230*S; sx0=rx-SWD; t=(val-4)/26; cy=cy-6*S
            f9=ImageFont.truetype(F+'Regular.otf',9*S)
            for k,(mv,lab) in enumerate([(20,'MacBook Pro'),(26,'Pro OLED')]):
                tx=sx0+10*S+(mv-4)/26*(SWD-20*S)
                d.line([(tx,cy+12*S),(tx,cy+16*S)],fill=(190,190,195),width=max(1,S//2))
                d.text((tx,cy+18*S),lab,font=f9,fill=(140,140,145),anchor='ra' if k==0 else 'la')
            d.rounded_rectangle((sx0,cy-2*S,rx,cy+2*S),radius=2*S,fill=(220,220,222))
            d.rounded_rectangle((sx0,cy-2*S,sx0+t*SWD,cy+2*S),radius=2*S,fill=(0,122,255))
            kx=sx0+t*SWD; d.ellipse((kx-11*S,cy-8*S,kx+11*S,cy+8*S),fill='white',outline=(205,205,208),width=1)
        elif kind=='switch':
            d.rounded_rectangle((rx-38*S,cy-11*S,rx,cy+11*S),radius=11*S,fill=(0,122,255) if val else (225,225,228))
            kx=rx-11*S if val else rx-27*S
            d.ellipse((kx-9*S,cy-9*S,kx+9*S,cy+9*S),fill='white')
        if i<len(rows)-1: d.line([(x0+14*S,ry+44*S),(x0+pw-14*S,ry+44*S)],fill=(222,222,224),width=1)
    return y+h
y=card(y,[('Shape','popup','Continuous'),('Radius','slider',10)])+16*S
y=card(y,[('Primary display','switch',True),('Secondary displays','switch',True)])+16*S
y=card(y,[('Lock screen','popup','Stay on'),('Launch at login','switch',True),('Show menu bar icon','switch',True)])+16*S
txt="To change your settings or quit Liquidius later, click the Liquidius icon in the menu bar."
words=txt.split(); lines=[]; cur=''
for w in words:
    t=(cur+' '+w).strip()
    if d.textlength(t,font=f12)>pw: lines.append(cur); cur=w
    else: cur=t
lines.append(cur)
for ln in lines: d.text((x0,y),ln,font=f12,fill=(130,130,135)); y+=17*S
y+=12*S
bx1=x0+pw; d.rounded_rectangle((bx1-60*S,y,bx1,y+26*S),radius=7*S,fill=(236,236,238))
d.text((bx1-30*S,y+13*S),'Quit',font=f13,fill=(30,30,30),anchor='mm')
y+=26*S+22*S
img=img.crop((0,0,img.width,y+40*S))
# shrink window body bottom to y
img.save(BASE+'/design/settings-mockup.png')
