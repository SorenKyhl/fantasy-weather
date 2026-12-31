"""Freeze the OFL Nunito Black outlines before starting Blender.

The typeface and licence are already in assets/fonts. All dimensions in
this intermediate are font units so the two rows can be set independently.
"""
import json
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont


def boundary(points):
    # Nunito 1000 overlaps strokes in the A and W. Split at each crossing
    # and keep the exterior of that contour. Preserve the counter as its
    # own contour, tested again against Blender's cap triangles.
    def cross(a,b): return a[0]*b[1]-a[1]*b[0]
    def diff(a,b): return [x-y for x,y in zip(a,b)]
    def size(ring): return abs(sum(cross(q,ring[k-1]) for k,q in enumerate(ring)))
    for i,a in enumerate(points):
        b = points[(i+1)%len(points)]
        r = diff(b,a)
        for j in range(i+2,len(points)):
            c,d = points[j],points[(j+1)%len(points)]
            s = diff(d,c)
            den = cross(r,s)
            if not den: continue
            ac = diff(c,a)
            t,u = cross(ac,s)/den,cross(ac,r)/den
            if 0<t<1 and 0<u<1:
                p = [x+t*y for x,y in zip(a,r)]
                first = [p]+points[i+1:j+1]
                second = [p]+points[j+1:]+points[:i+1]
                return boundary(max((first,second),key=size))
    return points


class Outlines(BasePen):
    def __init__(self,glyphs):
        super().__init__(glyphs)
        self.rows = []

    def _moveTo(self,p):
        self.row = [p]

    def _lineTo(self,p):
        self.row.append(p)

    def _qCurveToOne(self,p1,p2):
        p0 = self.row[-1]
        n = 1
        # Subdivide until maximum midpoint sag is under 0.5% of cap height.
        while sum((a-2*b+c)**2 for a,b,c in zip(p0,p1,p2)) > (12*n*n)**2:
            n *= 2
        for i in range(1,n+1):
            t = i/n
            self.row.append(tuple(a*(1-t)**2+2*b*t*(1-t)+c*t*t for a,b,c in zip(p0,p1,p2)))

    def _closePath(self):
        pts = []
        for x,y in self.row:
            q = [int(round(x)),int(round(y))]
            if not pts or sum((a-b)**2 for a,b in zip(q,pts[-1]))>16:
                pts.append(q)
        while len(pts)>3 and sum((a-b)**2 for a,b in zip(pts[0],pts[-1]))<=16:
            pts.pop()
        assert len(pts)>=3
        self.rows.append(boundary(pts))


def outlines(file,dest):
    with TTFont(file) as font:
        assert font["head"].unitsPerEm==1000
        glyphs = font.getGlyphSet(location={"wght":1000})
        mapping = font.getBestCmap()
        rows = {}
        for char in sorted(set("FANTASYSNOWFALL")):
            glyph = glyphs[mapping[ord(char)]]
            pen = Outlines(glyphs)
            glyph.draw(pen)
            assert len(pen.rows)==(2 if char in "AO" else 1)
            rows[char] = [round(glyph.width),pen.rows]
    dest.write_text(json.dumps(rows,sort_keys=True,separators=(",",":"))+"\n")
