# DMG window background for Liquidius: the wallpaper as a rounded "screen" inside a black
# bezel, a menu bar with the Apple logo / File / Edit, two windows, and a drag arrow
# between the app icon (left) and the Applications shortcut (right).
# Writes Resources/dmg/background.png (660x400) and background@2x.png (1320x800).
import os, io, math
import cairosvg
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance
BASE=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S=2; W,H=660*S,400*S
FONT_SF='/System/Library/Fonts/SFNS.ttf'
def font(size, weight='Medium'):
    if os.path.exists(FONT_SF):
        f=ImageFont.truetype(FONT_SF,int(size))
        try: f.set_variation_by_name(weight)
        except Exception: pass
        return f
    return ImageFont.truetype(f'/usr/share/fonts/opentype/inter/Inter-{weight}.otf',int(size))

img=Image.new('RGBA',(W,H),(6,6,8,255))
# screen inside a bezel, corners concentric with the window
BZ=14*S; R=26*S
wall=Image.open(os.path.join(BASE,'Resources','Wallpaper.jpg')).convert('RGBA')
sw,sh=W-2*BZ,H-2*BZ
sc=max(sw/wall.width,sh/wall.height); wall=wall.resize((int(wall.width*sc)+1,int(wall.height*sc)+1),Image.LANCZOS)
wall=wall.crop(((wall.width-sw)//2,(wall.height-sh)//2,(wall.width-sw)//2+sw,(wall.height-sh)//2+sh))
m=Image.new('L',(sw,sh),0); ImageDraw.Draw(m).rounded_rectangle((0,0,sw-1,sh-1),radius=R,fill=255)
img.paste(wall,(BZ,BZ),m)
d=ImageDraw.Draw(img)

SCREEN=Image.new('L',(W,H),0); ImageDraw.Draw(SCREEN).rounded_rectangle((BZ,BZ,W-BZ-1,H-BZ-1),radius=R,fill=255)
def clip(layer):
    a=Image.composite(layer.getchannel('A'),Image.new('L',(W,H),0),SCREEN); layer.putalpha(a); return layer
def window(x,y,w,h,alpha=235,title=True):
    sh_=Image.new('RGBA',(W,H),(0,0,0,0))
    ImageDraw.Draw(sh_).rounded_rectangle((x,y+6*S,x+w,y+h+6*S),radius=12*S,fill=(0,0,0,90))
    img.alpha_composite(clip(sh_.filter(ImageFilter.GaussianBlur(10*S))))
    lay=Image.new('RGBA',(W,H),(0,0,0,0)); dl=ImageDraw.Draw(lay)
    dl.rounded_rectangle((x,y,x+w,y+h),radius=12*S,fill=(246,247,250,alpha))
    img.alpha_composite(clip(lay))
    for i,n in enumerate(['light-red','light-yellow','light-green']):
        L=Image.open(io.BytesIO(cairosvg.svg2png(url=os.path.join(BASE,'design',f'{n}.svg'),output_width=12*S,output_height=12*S))).convert('RGBA')
        img.alpha_composite(L,(x+12*S+i*20*S,y+12*S))

# two windows, low and to the sides so the icons sit on open wallpaper
window(470*S,44*S,150*S,92*S,alpha=215)
window(44*S,296*S,190*S,120*S,alpha=230)

# menu bar: transparent, logo + File + Edit
my=BZ+14*S
logo=Image.open(io.BytesIO(cairosvg.svg2png(url=os.path.join(BASE,'design','menu-logo.svg'),output_width=int(13*S*814/1000),output_height=13*S))).convert('RGBA')
tint=Image.new('RGBA',logo.size,(16,20,34,255)); tint.putalpha(logo.getchannel('A'))
lx=BZ+R+4*S
img.alpha_composite(tint,(lx,int(my-6.5*S)))
f=font(12*S); x=lx+logo.width+16*S
for word in ['Liquidius','File','Edit']:
    d.text((x,my),word,font=font(12*S,'Bold' if word=='Liquidius' else 'Medium'),fill=(16,20,34,255),anchor='lm')
    x+=d.textlength(word,font=f)+16*S

# drag arrow between the icon slots (app at x=170, Applications at x=490, y=190)
ay=190*S
arrow=Image.new('RGBA',(W,H),(0,0,0,0)); da=ImageDraw.Draw(arrow)
da.line([(250*S,ay),(400*S,ay)],fill=(255,255,255,210),width=5*S)
da.polygon([(412*S,ay),(396*S,ay-11*S),(396*S,ay+11*S)],fill=(255,255,255,210))
for ex in (250*S,):
    da.ellipse((ex-2.5*S,ay-2.5*S,ex+2.5*S,ay+2.5*S),fill=(255,255,255,210))
sha=Image.new('RGBA',(W,H),(0,0,0,0)); sha.putalpha(arrow.getchannel('A').filter(ImageFilter.GaussianBlur(4*S)).point(lambda v:int(v*0.35)))
img.alpha_composite(sha,(0,2*S)); img.alpha_composite(arrow)
# caption
cap='Drag Liquidius to Applications'
cf=font(13*S,'Medium')
shc=Image.new('RGBA',(W,H),(0,0,0,0)); ImageDraw.Draw(shc).text((W/2,ay+92*S),cap,font=cf,fill=(0,0,0,150),anchor='mm')
img.alpha_composite(shc.filter(ImageFilter.GaussianBlur(3*S)))
d.text((W/2,ay+92*S),cap,font=cf,fill=(255,255,255,240),anchor='mm')

out=os.path.join(BASE,'Resources','dmg')
os.makedirs(out,exist_ok=True)
img.convert('RGB').save(os.path.join(out,'background@2x.png'))
img.convert('RGB').resize((W//2,H//2),Image.LANCZOS).save(os.path.join(out,'background.png'))
