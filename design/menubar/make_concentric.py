# Liquidius menu bar icon: rounded square + four corner brackets, all strokes, concentric.
# args: s (square half-size, centreline) rs (square corner radius, centreline) ext (straight bit past the bend) out
import sys
s=float(sys.argv[1]); rs=float(sys.argv[2]); ext=float(sys.argv[3]); out=sys.argv[4]
V=860; c=V/2; w=77
B=c-w/2                    # bracket centreline half-size so its outer edge touches the canvas edge
d=B-s                      # gap between square and bracket centrelines
R=rs+d                     # concentric: same arc centre, radius grows by the gap
def bracket():
    x0=c-B; y0=c-B         # top-left bracket
    return (f'M{x0:.1f},{y0+R+ext:.1f} L{x0:.1f},{y0+R:.1f} '
            f'A{R:.1f},{R:.1f} 0 0 1 {x0+R:.1f},{y0:.1f} L{x0+R+ext:.1f},{y0:.1f}')
b=bracket()
paths=[f'<path d="{b}"/>',f'<path d="{b}" transform="translate({V},0) scale(-1,1)"/>',
       f'<path d="{b}" transform="translate(0,{V}) scale(1,-1)"/>',f'<path d="{b}" transform="translate({V},{V}) scale(-1,-1)"/>']
sq=f'<rect x="{c-s:.1f}" y="{c-s:.1f}" width="{2*s:.1f}" height="{2*s:.1f}" rx="{rs:.1f}"/>'
open(out,'w').write(f'''<svg xmlns="http://www.w3.org/2000/svg" width="{V}" height="{V}" viewBox="0 0 {V} {V}">
  <g fill="none" stroke="#222222" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round">
    {sq}
    {"".join(paths)}
  </g>
</svg>
''')
print(f'gap={d:.1f} bracket radius={R:.1f}')
