"""Articulated, skinned inserts for the vinyl portraits.

All new shapes rest inside the closed bust at bind. A plain CST1 idle and
the legacy portrait actions still show the original smile and shoulders.
The 600 Hz takes set local transforms on this very same skin.
"""
from contextlib import contextmanager
import numpy as np
from portrait import (HEAD, WHITE, FROST, INK, EYE, GOLD, TONGUE, TEAL,
                      vinyl, oval)


@contextmanager
def feature(a, name, pivot, *, tucked=False, parent=HEAD):
    """Retain the existing surface construction and patch order for the bind pose."""
    m = a.m
    first = len(m.verts)
    if name not in m.bones:
        home = np.array(pivot) - np.array([0,0,.236 if tucked else 0.])
        m.joint(name,home,parent)
    bone,home,_ = m.bones[name]
    yield
    assert first < len(m.verts)
    for i in range(first,len(m.verts)):
        v = m.verts[i]
        assert (v['WEIGHTS_0'][:,0] == 255).all()
        v['JOINTS_0'][:,0] = bone
        if tucked:
            v['POSITION'] = home + (v['POSITION']-pivot)*.25
        m.regions[i] = (name,m.regions[i][1])


def mouth(a, x, y):
    return feature(a,'mouth',a.skin(x,y,3.5))


def brow(a, i, x, y):
    return feature(a,'brow'+str(i),a.skin(x,y,3))


def faces(a):
    x,y,w,h,layer = {
        'a_bear':(155,178,26,14,2.3), 'a_bolt':(158,205,32,15,2.3),
        'a_cactus':(155,192,26,17,2.4), 'a_drop':(140,206,22,16,2.3),
        'a_penguin':(155,173,25,16,8), 'a_snowman':(155,185,38,21,2.8),
        'a_sun':(155,197,34,18,2.6), 'a_yeti':(155,201,38,22,3.6),
    }[a.art]
    dark = vinyl([54,21,41],.41,.22,37)
    lip = GOLD if a.art == 'a_penguin' else INK
    # The happy insert on the three line-smile heads opens into a scoop.
    # The other five keep their authored teeth, tusks or two-part bill.
    if a.art in ('a_bear','a_cactus','a_sun'):
        with feature(a,'grin',a.skin(x,y,layer),tucked=True):
            a.inset(dark,[(x-w,y-.74*h,y-.74*h),(x-.8*w,y-.45*h,y+.12*h),
                          (x,y-.32*h,y+1.12*h),(x+.8*w,y-.5*h,y+.07*h),
                          (x+w,y-.87*h,y-.87*h)],layer,3.2,n=22,k=6)
            a.inset(TONGUE,[(x-.56*w,y+.56*h,y+.56*h),(x-.31*w,y+.32*h,y+.95*h),
                            (x+.24*w,y+.28*h,y+.96*h),(x+.57*w,y+.55*h,y+.55*h)],
                    layer+4.2,1.2,n=15,k=4)
    # A lip in relief stays legible against dark storm vinyl.
    with feature(a,'gasp',a.skin(x,y,layer),tucked=True):
        if a.art in ('a_bolt','a_penguin'):
            a.lens(GOLD if a.art == 'a_penguin' else WHITE,x,y,.63*w+3,h+3,2.6,layer,n=16,r=4)
        a.lens(dark,x,y,.63*w,h,3.6,layer+2.8,n=16,r=5)
        a.lens(TONGUE,x,y+.53*h,.38*w,.26*h,1.3,layer+6.4,n=12,r=3)
    with feature(a,'pout',a.skin(x,y,layer),tucked=True):
        curve = [(x-w,y+.55*h,.1),(x-.72*w,y-.03*h,4),(x-.25*w,y-.42*h,5.8),
                 (x+.25*w,y-.42*h,5.8),(x+.72*w,y-.03*h,4),(x+w,y+.55*h,.1)]
        if a.art == 'a_bolt':
            a.stroke(WHITE,[(u,v,r+1.7) for u,v,r in curve],layer,n=18,k=7)
        a.stroke(lip,curve,layer+(5 if a.art == 'a_bolt' else 1.3),n=16,k=8)
    with feature(a,'smirk',a.skin(x,y,layer),tucked=True):
        a.stroke(WHITE if a.art=='a_bolt' else lip,[(x-.74*w,y+.04*h,.1),(x-.33*w,y+.24*h,3.9),
                      (x+.23*w,y+.18*h,4.9),(x+.79*w,y-.21*h,4.7),
                      (x+w,y-.66*h,.1)],layer+1.9,n=16,k=8)
    for i,s in enumerate((-1,1)):
        if a.art=='a_sun':
            ux,uy = 155+40*s,161
            with feature(a,'sunEye'+str(i),a.skin(ux,uy,4),tucked=True):
                a.lens(EYE,ux,uy,12.5,16,5.6,2.3,n=20,r=6)
        else:
            ux,uy,_,_,_,_ = a.box('eye'+str(i))
        # Thin crescents replace flattened pupil discs during a long
        # smile. Rotate independently for a wink or a challenge.
        lift = 6.9 if a.art in ('a_penguin','a_yeti') else 3.9
        with feature(a,'crescent'+str(i),a.skin(ux,uy,lift),tucked=True):
            a.stroke(WHITE if a.art=='a_bolt' else INK,[(ux-19,uy+5,.1),(ux-12,uy-3,3.8),(ux,uy-8,4.9),
                          (ux+12,uy-3,3.8),(ux+19,uy+5,.1)],lift,n=15,k=7)
        if 'brow'+str(i) not in a.m.bones:
            by = uy-(26 if a.art=='a_sun' else 31)
            with feature(a,'arch'+str(i),a.skin(ux,by,lift),tucked=True):
                a.stroke(INK,[(ux-17,by+2,.1),(ux-9,by-2,3.1),(ux,by-4,4.2),
                              (ux+9,by-2,3.1),(ux+17,by+2,.1)],lift,n=13,k=7)
        if i==0:
            # One catchlight and a glossy rolling bead follow the far cheek.
            anchor = a.skin(ux-6,uy+24,lift+5)
            with feature(a,'tear',anchor,tucked=True):
                oval(a.m,HEAD,vinyl([45,178,255],.18,.93),anchor,
                     np.array([9,13,6])/a.u,13,8,rotate=-.22)
                oval(a.m,HEAD,WHITE,anchor+np.array([-3,3,5])/a.u,
                     np.array([2.5,3.2,1.6])/a.u,8,5)


def gloves(a):
    # No new right arm for Rain. Its existing fist, shaft and canopy
    # share the umbrella bone, and it waves with the other hand.
    fur,mitt,band = {
        'a_bear':(WHITE,TEAL,WHITE),
        'a_bolt':(vinyl([36,49,96]),GOLD,WHITE),
        'a_cactus':(vinyl([138,190,54]),vinyl([153,211,65]),vinyl([247,99,71])),
        'a_drop':(FROST,FROST,GOLD),
        'a_penguin':(vinyl([43,40,65]),vinyl([47,45,72]),GOLD),
        'a_snowman':(FROST,TEAL,WHITE),
        'a_sun':(GOLD,WHITE,vinyl([250,128,6])),
        'a_yeti':(FROST,vinyl([98,181,254]),WHITE),
    }[a.art]
    pivot = np.array([0,.183,-.232 if a.art=='a_sun' else 0])
    for i,d in enumerate((-1,1)):
        if i==1 and a.art=='a_drop':
            continue
        # 1/4 scale inside the chest at rest. The pose solver uses each
        # rig's own bind pivot. Sleeves run along their local positive Y.
        fore = a.m.joint('sleeve'+str(i),pivot)
        elbow = a.m.joint('elbow'+str(i),pivot)
        hand = a.m.joint('mitt'+str(i),pivot)
        def ball(j,material,offset,radii,n=12,k=7,spin=0):
            oval(a.m,j,material,pivot+.25*np.array(offset),.25*np.array(radii),n,k,rotate=spin)
        ball(fore,fur,(0,0,0),(.11,.338,.105),12,10)
        # A second influence bows the sleeve, strongest at mid-span.
        # Both ends inherit only the anchored sleeve transform.
        v = a.m.verts[-1]
        y = (v['POSITION'][:,1]-pivot[1])/(.25*.338)
        weight = np.rint(255*np.clip(1-y*y,0,1))
        v['JOINTS_0'][:,1] = a.m.bones[elbow][0]
        v['WEIGHTS_0'][:,0] = 255-weight
        v['WEIGHTS_0'][:,1] = weight
        ball(hand,band,(0,-.108,0),(.138,.062,.111))
        if a.art=='a_penguin':
            ball(hand,mitt,(0,.071,0),(.133,.228,.071),16,9,-d*.12)
            ball(hand,WHITE,(0,.048,.059),(.083,.146,.021),12,7,-d*.1)
        else:
            ball(hand,mitt,(0,.048,0),(.146,.179,.122),16,10)
            ball(hand,mitt,(-.123*d,.024,.053),(.074,.105,.068),11,7,d*.62)
