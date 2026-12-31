"""Paint and light the six store sets. All coordinates relate to the output width."""
from __future__ import annotations
from math import sin,cos,pi
from functools import lru_cache
from random import Random

import numpy as np
from PIL import Image, ImageDraw, ImageColor, ImageChops
from review import fonts
from winter import AQUA, ICE, GOLD, glow, glint

WHITE = ("#FFFFFF","#F0F9FF","#8CB6E1")
YELLOW = ("#FFF181","#FFBD32","#DB6C0A")
TEAL = ("#80FFEA","#00CEB8","#047D88")
BLUE = ("#D2FAFF","#62DEF9","#3A66BD")


def rgb(color):
    return ImageColor.getrgb(color)


def ramp(size,stops):
    a = np.array([rgb(c) for _,c in stops])
    y = np.linspace(0,1,size[1])
    pixels = np.array([np.interp(y,[s for s,_ in stops],channel) for channel in a.T]).T
    return Image.fromarray(pixels.astype("uint8")[:,None,:]).resize(size,Image.Resampling.NEAREST)


@lru_cache(maxsize=30)
def enamel(word,width,height,shades=WHITE):
    """Thick Nunito caps with a catchlight along the upper edge."""
    probe = fonts(360,True)
    l,t,r,b = probe.getbbox(word)
    px = round(min(.942*width/(r-l),.90*height/(b-t))*360)
    f = fonts(px,True)
    l,t,r,b = f.getbbox(word)
    n = max(1,round((b-t)*.023))
    pad = n*7
    size = (r-l+pad*2,b-t+pad*2)
    dst = Image.new("RGBA",size)
    light,base,shade = shades
    edge = "#091332"
    def stamp(offset,stroke,color):
        ImageDraw.Draw(dst).text((pad-l,pad-t+offset),word,font=f,stroke_width=stroke,
                                 stroke_fill=color,fill=color)
    stamp(4*n,3*n,edge)
    stamp(0,3*n,edge)
    for z in range(4*n,-1,-1):
        stamp(z,n,shade)
    mask = Image.new("L",size)
    ImageDraw.Draw(mask).text((pad-l,pad-t),word,fill=255,font=f)
    face = ramp(size,[(0,light),(.28,light),(.83,base),(1,base)])
    face.paste("#ffffff",(0,0,*size),ImageChops.subtract(mask,ImageChops.offset(mask,0,n)))
    dst.paste(face,(0,0),mask)
    return dst.crop(dst.getbbox())


def headline(pic,words,shades=YELLOW,y=.17,angle=2.5):
    w,h = pic.size
    sides = [enamel(line,round(.921*w),round((.131 if i==0 else .158)*w),WHITE if i==0 else shades)
             for i,line in enumerate(words)]
    panel = Image.new("RGBA",(max(f.width for f in sides)+32,sum(f.height for f in sides)+32))
    top = 16
    for face in sides:
        panel.alpha_composite(face,((panel.width-face.width)//2,top))
        top += face.height-round(w*.002)
    if angle: panel = panel.rotate(angle,expand=True,resample=Image.Resampling.BICUBIC)
    l,t = round((w-panel.width)/2),round(h*y-panel.height/2)
    assert l>=0,(words,panel.size)
    pic.paste(panel,(l,t),panel)
    return t+panel.height


def rays(pic,x,y,n,alpha,seed=4):
    """Faded wedges alternate around a common light source."""
    rng = Random(seed)
    w,h = pic.size
    rays = Image.new("L",pic.size,0)
    d = ImageDraw.Draw(rays)
    for i in range(n):
        theta = 2*pi*(i+rng.uniform(-.22,.22))/n
        a = rng.uniform(.35,1.46)*pi/n
        d.polygon([(x,y)]+[(x+2*w*cos(t),y+2*w*sin(t)) for t in (theta,theta+a)],
                  fill=rng.randint(125,255))
    u,v = np.ogrid[:h,:w]
    r = ((u-y)**2+(v-x)**2)/w**2
    light = (np.exp(-r*2)*alpha).astype("uint8")
    pic.paste("#e2ffff",(0,0,w,h),ImageChops.multiply(rays,Image.fromarray(light)))


def arena(size):
    """Cool home light, warm away light. The seam follows the line of play."""
    w,h = size
    y,x = np.ogrid[0:1:complex(h),0:1:complex(w)]
    z = x-.5+.145*(y-.6)+.046*np.sin(33*y)
    v = np.exp(-(((y-.628)*2.87)**2+(x-.5)**2))
    blue = np.array([0,179,242])
    coral = np.array([244,63,97])
    u = .5+.5*np.tanh(z*43)
    base = (1-u[...,None])*blue+u[...,None]*coral
    rgb = np.array([18,13,43])+base*v[...,None]
    rgb += 116*np.exp(-abs(z*80))[...,None]*v[...,None]
    pic = Image.fromarray(np.clip(rgb,0,255).astype("uint8"))
    rays(pic,w*.5,h*.631,33,78)
    return pic


def planet(pic):
    """A blue marble prop with raised parallels and a mint atmospheric limb."""
    w,h = pic.size
    y,x = np.ogrid[0:h,0:w]
    x = (x-w*.474)/(.709*w)
    y = (y-h*.693)/(.709*w)
    ss,cc = sin(-.26),cos(-.26)
    u,v = x*cc-y*ss,x*ss+y*cc
    r2 = u*u+v*v
    z = np.sqrt(np.clip(1-r2,0,1))
    rim = (1-z)
    edge = np.exp(-17*abs(r2-1))
    ext = np.exp(-4.6*abs(r2-1))
    beta = np.arcsin(np.clip(v*.884-.467*z,-1,1))
    lam = np.arctan2(u,.884*z+.467*v)
    a = np.maximum(0,1-np.abs(np.sin(beta*10))*41)
    b = np.maximum(0,1-np.abs(np.sin(lam*10))*35)
    grid = np.maximum(a,b)*np.sqrt(z)
    colors = np.zeros((h,w,3),np.float32)
    light = np.maximum(0,-.22*u-.855*v+.335*z)
    colors += np.array([7,16,64])+light[...,None]*np.array([2,116,149])
    colors += (rim**2)[...,None]*np.array([26,113,181])
    colors += grid[...,None]*np.array([43,100,102])
    art = np.where((r2<=1)[...,None],colors,np.asarray(pic))
    art += (edge**4*.91+ext*.19)[...,None]*np.array([175,255,255])
    pic.paste(Image.fromarray(np.clip(art,0,255).astype("uint8")))
    pen = ImageDraw.Draw(pic,"RGBA")
    for i in range(3):
        theta = np.linspace(.01,2*pi,380)
        a = .36+.09*i
        x = w*(.5+a*np.cos(theta))
        y = h*(.598+.307*np.sin(theta)+.034*i*np.cos(theta))
        pen.line(list(zip(x,y)),(164,248,255,72-15*i),max(1,w//580))


def dais(pic,x,y,width,tint=BLUE):
    """A small pool of contact light on a reflective coloured floor."""
    height = width*.18
    x0,x1 = x-width*.5,x+width*.5
    light,face,shade = tint
    glow(pic,x,y,width*1.66,width*.54,rgb(face),170)
    d = ImageDraw.Draw(pic,"RGBA")
    def outline(offset,ratio,color):
        pad = .5*width*(1-ratio)
        dy = offset*height
        d.ellipse((x0+pad,y-.5*height*ratio+dy,x1-pad,y+.5*height*ratio+dy),fill=color)
    outline(.32,1,"#090d2a")
    outline(.23,.99,shade)
    outline(.08,1,light)
    outline(0,1,light)
    outline(0,.955,face)
    outline(0,.917,"#182045")
    outline(0,.872,rgb(face)+(74,))
    glow(pic,x,y,width*.93,height*.97,rgb(light),163)


def confetti(pic,t,seed=1,amount=1):
    """Tumbling foil. An edge-on strip narrows and catches a white glint."""
    w,h = pic.size
    rng = Random(seed)
    d = ImageDraw.Draw(pic,"RGBA")
    for j in range(round(65*amount)):
        z = rng.uniform(.3,1)
        x = (rng.random()+sin(j+2*t)*.036)%1*w
        y = (.18+(rng.random()+t*.23*z)%1*.91)*h
        r = w*.023*z
        a = j*2.23+t*(4+.12*j)
        b = (1+cos(8*t+j*1.4625))*.5
        color = (AQUA,GOLD,ICE,(250,102,155),(130,133,254))[j%5]
        c = tuple(round(v+(255-v)*b*.43) for v in color)
        u,v = r*cos(a)*.34,r*sin(a)*.34
        n = .066+.266*b
        m,p = -r*n*sin(a),r*n*cos(a)
        d.polygon([(x+i*u+k*m,y+i*v+k*p) for i,k in [(-1,-1),(-1,1),(1,1),(1,-1)]],c+(223,))


def sparks(pic,t,seed=7,amount=1):
    rng = Random(seed)
    w,h = pic.size
    for j in range(round(19*amount)):
        x,y = rng.random(),rng.uniform(.271,.92)
        r = rng.uniform(.006,.033)*w
        if j%4==0: y = rng.uniform(.074,.282)
        if abs(x-.5)<.407 and y<.304: continue
        glint(pic,w*x,h*y,r*(.65+.35*sin(t*5+j*11.21)),ICE if j%3 else GOLD,.13*cos(j+2*t))


def tag(pic,label,x,y,px,fill="#ffffff",halo="#11163d"):
    face = fonts(px,True)
    d = ImageDraw.Draw(pic)
    d.text((x,y),label,anchor="mm",font=face,fill=fill,stroke_width=round(px*.089),stroke_fill=halo)
