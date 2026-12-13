import os as _os
BASE=_os.path.dirname(_os.path.dirname(_os.path.dirname(_os.path.abspath(__file__))))  # the Liquidius folder
import sys, re
src=open(BASE+'/design/menubar/menubar-icon.svg').read()
shape=re.search(r'<g id="[^"]*-copy".*?</g>',src,re.S).group(0)
sw=float(sys.argv[1]); R=float(sys.argv[2]); leg=float(sys.argv[3]); out=sys.argv[4]
W,H=858.6,862
h=sw/2
# top-left bracket: down-leg end -> bend -> right-leg end, inset by half stroke
x0,y0=h,h
d=f'M{x0:.1f},{y0+leg:.1f} L{x0:.1f},{y0+R:.1f} A{R:.1f},{R:.1f} 0 0 1 {x0+R:.1f},{y0:.1f} L{x0+leg:.1f},{y0:.1f}'
cx,cy=W/2,H/2
paths=[f'<path d="{d}"/>',f'<path d="{d}" transform="translate({W:.1f},0) scale(-1,1)"/>',
       f'<path d="{d}" transform="translate(0,{H:.1f}) scale(1,-1)"/>',f'<path d="{d}" transform="translate({W:.1f},{H:.1f}) scale(-1,-1)"/>']
open(out,'w').write(f'''<svg xmlns="http://www.w3.org/2000/svg" width="859" height="863" viewBox="0 0 859 863">
  <g transform="translate(0.346, 0.947)">
    {shape}
    <g fill="none" stroke="#222222" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round">{"".join(paths)}</g>
  </g>
</svg>
''')
