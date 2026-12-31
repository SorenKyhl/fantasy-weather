"""Extruded Nunito lettering, rounded enamel and powder for the title."""
import json
import os
from pathlib import Path

import numpy as np

import forms
from city_toy import star, GOLD, WHITE, NAVY as INK
from mesh import unit


def area(q):
    return (q[:,0]*np.roll(q[:,1],-1)-q[:,1]*np.roll(q[:,0],-1)).sum()/2


def glyph(m,contours,center,color,width,height,lip):
    from mathutils import Vector
    from mathutils.geometry import tessellate_polygon

    # Nunito's exteriors run clockwise and its counters run the other way.
    # Reversing both gives each raised rim the same outside normal.
    loops = [(np.array(r,dtype=float)[::-1]-[width/2,352])*height/705 for r in contours]
    assert area(loops[0])>0 and all(area(r)<0 for r in loops[1:])
    faces = []
    sides = []
    p,normals = [],[]
    offset = 0
    for r in loops:
        a,b = forms.inset(r)
        n = len(r)
        p.append(r)
        normals.append((a,b))
        for i in range(n):
            sides.append((offset+i,offset+(i+1)%n))
        offset += n
    outer = np.concatenate(p)
    directions = np.concatenate([x for x,_ in normals])
    miter = np.concatenate([y for _,y in normals])
    size = len(outer)
    bands = ((.001,-.025,-.81),(0,-.014,0),(0,.016,0),
             (.29*lip,.016+.71*lip,.707),(lip,.016+lip,1))
    positions,shading = [],[]
    for inset,z,nz in bands:
        xy = outer-miter*inset
        positions.append(np.column_stack((xy,np.full(size,z))))
        shading.append(np.column_stack((directions*(1-nz*nz)**.5,np.full(size,nz))))
    for k in range(len(bands)-1):
        for a,b in sides:
            i,j = a+k*size,b+k*size
            faces.extend([(i,j,j+size),(i,j+size,i+size)])
    for ring in (0,len(bands)-1):
        # Blender 5.2 tessellates holes as actual empty space. Verify the
        # total filled area, so a misplaced counter cannot pass unnoticed.
        section = positions[ring][:,:2]
        paths = np.split(section,np.cumsum([len(q) for q in loops])[:-1])
        expected = sum(area(a) for a in paths)
        tris = tessellate_polygon([[Vector((x,y)) for x,y in a] for a in paths])
        total = 0
        for i,j,k in tris:
            tri = area(section[[i,j,k]])
            if (tri<0) != (ring==0): j,k = k,j
            faces.append((i+ring*size,j+ring*size,k+ring*size))
            total += abs(tri)
        assert abs(total-expected)<1e-6,(total,expected)
        m.cap_vertices.extend(range(m.offset+ring*size,m.offset+(ring+1)*size))
    m.patch(np.vstack(positions)+center,faces,m.part,m.material(color,"satin"),
            np.full((len(bands)*size,2),.5),unit(np.vstack(shading)))


def letters(m,rows,word,y,z,w,h,pigment,gap,arc):
    widths = [rows[ch][0] for ch in word]
    total = sum(widths)+gap*(len(widths)-1)
    start = -total/2
    for i,(ch,width) in enumerate(zip(word,widths)):
        center = (start+width/2)/total
        location = np.array([w*center,y+arc*(1-4*center*center),z])
        with m.move("letter"+word[0]+str(i),location),m.orient(location,scale=[(w/total)/(h/705),1,1],
                                                               roll=-np.degrees(np.arctan(8*arc*center/w))):
            glyph(m,rows[ch][1],location,pigment,width,h,h*.022)
        start += width+gap


def title(m):
    rows = json.loads(Path(os.environ["CAST_TITLE_GLYPHS"]).read_text())
    with m.move("sign",(0,1,0)):
        with m.move("upper",(0,1.219,0)):
            m.box(INK,(0,1.213,0),(.812,.218,.109),.144,.032,n=6)
            m.box(GOLD,(0,1.222,.085),(.774,.184,.056),.121,.024,n=6)
            letters(m,rows,"FANTASY",1.222,.155,1.381,.191,INK,38,.015)
            for i,d in enumerate((-1,1)):
                with m.move("spark"+str(i),(d*.929,1.23,.063)):
                    m.cut(GOLD,(d*.929,1.23,.063),star(4,.467)*[.117,.147],.043,.01,.014,roll=-12*d)
                    m.ball(WHITE,(d*.975,1.41,.025),.038,n=10,finish="powder")
        with m.move("lower",(0,.86,.085)):
            m.box(GOLD,(0,.841,.06),(1.076,.237,.094),.175,.042,n=6)
            m.box(INK,(0,.878,.11),(1.07,.223,.095),.166,.045,n=7)
            letters(m,rows,"SNOWFALL",.865,.224,1.921,.285,WHITE,31,.029)
            for i,d in enumerate((-1,1)):
                with m.move("icing"+str(i),(d*.88,1.056,.15)):
                    for j in range(5):
                        cx = (.778+.055*j)*d
                        y = 1.079-.003*j*j+.017*np.sin(3.41*i+1.64*j)
                        m.ball(WHITE,(cx,y,.115+.027*j),(.092,.046+.012*(j%2),.102),n=12,finish="powder")
                    m.ball(WHITE,(d*1.015,.986,.198),(.046,.091,.046),n=10,finish="powder")
