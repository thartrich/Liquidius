import os as _os
BASE=_os.path.dirname(_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__))))  # the Liquidius folder
import math, re, sys, cairosvg, io
from PIL import Image, ImageDraw, ImageFont
src=open(BASE+'/design/menubar/menubar-icon.svg').read()
L=198.6; RC=float(sys.argv[3]) if len(sys.argv)>3 else 70
def tri(ra):
    # top-right arrow in local coords: outer corner at (858.6,0)
    X=858.6; P=[(X-L,0),(X,0),(X,L)]; R=[ra,RC,ra]
    n=len(P); segs=[]
    for i in range(n):
        p0,p1,p2=P[i-1],P[i],P[(i+1)%n]
        v1=(p0[0]-p1[0],p0[1]-p1[1]); v2=(p2[0]-p1[0],p2[1]-p1[1])
        l1=math.hypot(*v1); l2=math.hypot(*v2)
        ang=math.acos((v1[0]*v2[0]+v1[1]*v2[1])/(l1*l2))
        t=R[i]/math.tan(ang/2)
        a=(p1[0]+v1[0]/l1*t,p1[1]+v1[1]/l1*t); b=(p1[0]+v2[0]/l2*t,p1[1]+v2[1]/l2*t)
        segs.append((a,b,R[i]))
    d=f'M{segs[0][1][0]:.2f},{segs[0][1][1]:.2f} '
    for k in range(1,n+1):
        a,b,r=segs[k%n]
        d+=f'L{a[0]:.2f},{a[1]:.2f} A{r:.2f},{r:.2f} 0 0 1 {b[0]:.2f},{b[1]:.2f} '
    return d+'Z'
def build(ra):
    d=tri(ra)
    cx,cy=429.3,431.0  # centre of the icon (859x863 viewBox, group offset applied below)
    arrows=[f'<path d="{d}" fill="#222222"/>',
            f'<path d="{d}" fill="#222222" transform="translate({2*cx:.2f},0) scale(-1,1)"/>',
            f'<path d="{d}" fill="#222222" transform="translate(0,862) scale(1,-1)"/>',
            f'<path d="{d}" fill="#222222" transform="translate({2*cx:.2f},862) scale(-1,-1)"/>']
    shape=re.search(r'<g id="[^"]*-copy".*?</g>',src,re.S).group(0)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="859" height="863" viewBox="0 0 859 863">
  <g transform="translate(0.346, 0.947)">
    {shape}
    {"".join(arrows)}
  </g>
</svg>
'''
if __name__=='__main__':
    ra=float(sys.argv[1]); out=sys.argv[2]
    open(out,'w').write(build(ra))
