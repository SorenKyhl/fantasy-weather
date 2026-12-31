"""Local illustration for the title reel and store drafts. Only the backdrop,
shadows and particle effects are drawn here. Actors come from the Metal pass."""
from __future__ import annotations
from functools import lru_cache
from math import pi, cos, sin, exp
from random import Random

import numpy as np
from PIL import Image, ImageColor, ImageDraw, ImageFilter

FINE = Image.Resampling.LANCZOS
ICE = (218,255,255)
AQUA = (64,253,220)
GOLD = (255,224,95)


def ease(a,b,t):
    f = max(0,min(1,(t-a)/(b-a)))
    return f*f*(3-2*f)


def dot(draw,x,y,r,color):
    draw.ellipse((x-r,y-r,x+r,y+r),fill=color)


@lru_cache(maxsize=100)
def halo(width,height,color):
    y,x = np.ogrid[-1:1:complex(height),-1:1:complex(width)]
    a = np.maximum((np.exp(-4*(x*x+y*y))-.019)*1.019,0)
    pic = Image.new("RGBA",(width,height),color[:3])
    pic.putalpha(Image.fromarray(np.rint(a*color[3]).astype('uint8')))
    return pic


def glow(pic,x,y,width,height,rgb,alpha):
    if alpha>1 and width>2 and height>2:
        layer = halo(round(width),round(height),tuple(rgb)+(round(min(255,alpha)),))
        pic.paste(layer,(round(x-width/2),round(y-height/2)),layer)


def glint(pic,x,y,r,rgb=ICE,angle=0):
    if r<1: return
    glow(pic,x,y,r*5,r*5,rgb,110)
    d = ImageDraw.Draw(pic,"RGBA")
    points = []
    for i in range(16):
        t = angle + i*pi/8
        n = r*(.171 if i%2 else .128 if i%4 else .74 if i%8==0 else 1)
        points.append((x+n*cos(t),y+n*sin(t)))
    d.polygon(points,rgb+(245,))
    dot(d,x,y,r*.153,"#ffffff")


def sky(size,center=.53,theme="night",seed=19):
    """A pair of luminous curtains over the same dark sky as the app icon."""
    w,h = size
    v,x = np.ogrid[0:1:complex(h),0:1:complex(w)]
    y = (v-center)*h/w
    colors = {
        "night":("#090f2b","#095489","#00d7c0","#0cebd4","#6475fe"),
        "dusk":("#191535","#69457d","#ff9272","#ff7e60","#ffca73"),
        "arena":("#100d2b","#343583","#795bea","#35acff","#eb54dc"),
        "dawn":("#121431","#0a3782","#159fe2","#27dcfa","#7d73ff"),
    }
    a,b,c,lo,hi = [np.asarray(ImageColor.getrgb(z),dtype=np.float32) for z in colors[theme]]
    def disc(dx,dy,rx,ry):
        return np.exp(-(((x-dx)/rx)**2+((y-dy)/ry)**2)).astype("f")
    def expanded(g):
        return g.astype("f")[...,None]
    light = disc(.49,.03,.67,.49)
    fog = disc(.55,.11,.37,.36)
    rgb = a+(b-a)*expanded(light)+(c-b)*expanded(fog)
    # The veil narrows where the curtain folds over. Its rays terminate at
    # different heights. Leave the middle quiet around the yellow meter.
    for i,color in enumerate((lo,hi)):
        u = x+(0.24-0.44*i)*y+.006*np.sin(y*12)
        d = y+.28-.2*i+(.114-.037*i)*np.sin(u*6.8+1.2+1.7*i)+.025*np.cos(13*u+2*i)
        g = np.exp(-np.maximum(-d,0)*(6+7*i)-np.maximum(d,0)*58)
        g *= (.81+.071*np.sin(u*50)+.088*np.cos(u*113)+.043*np.sin(u*354))
        g *= np.exp(-((u-(.29+.56*i))/.5)**2)
        rgb += expanded(g*(.47-.19*i))*color
    # Dither the gradient before delivering an 8 bit image.
    n = np.random.default_rng(seed).normal(0,.82,(h,w)).astype("f")
    rgb += n[...,None]
    canvas = Image.fromarray(np.clip(rgb,0,255).astype("uint8"))
    rng = Random(seed)
    d = ImageDraw.Draw(canvas,"RGBA")
    for _ in range(round(110*h/w)):
        x,y = rng.random()*w,rng.random()*h
        r = w*rng.uniform(.00065,.0024)
        dot(d,x,y,r,(214,255,255,rng.randrange(75,211)))
        if r>.0018*w:
            glow(canvas,x,y,r*13,r*13,ICE,46)
    return canvas


def dune(pic,crest,stops,slope=.35):
    w,h = pic.size
    x = np.linspace(0,1,w)
    line = np.array(crest(x)*h,dtype="f")
    top = max(0,int(line.min())-2)
    depth = (np.arange(top,h)[:,None]-line)/w
    shade = np.gradient(line)
    depth = np.maximum(depth,0)*(1+.26*np.cos(12*x)+.18*np.sin(25*x))
    pal = np.array([ImageColor.getrgb(c) for c in stops])
    rgb = np.stack([np.interp(depth,[0,.018,.075,.36],k) for k in pal.T],axis=-1)
    rgb *= np.maximum(.65,1-slope*np.clip(shade,-.17,.5)*np.exp(-depth*7))[...,None]
    mask = Image.fromarray(np.clip((np.arange(top,h)[:,None]-line+.5)*255,0,255).astype('uint8'))
    pic.paste(Image.fromarray(np.clip(rgb,0,255).astype('uint8')),(0,top),mask)


def pine(d,x,base,h,colors,sway):
    """Snow-covered tiers. Overlap them from the bottom to catch rim light."""
    low,mid,snow,cap = colors
    w = h*.246
    d.rounded_rectangle((x-w*.131,base-.16*h,x+w*.131,base+.022*h),w*.08,low)
    for i in range(4):
        v = i/3
        y = base-(.063+.205*i)*h
        r = w*(1-.52*v)
        stem = x+sway*h*(v-.2)
        for tint,dx,dy,width,height in (
            (low,0,0,1,.31),(mid,-.072,-.026,.903,.306),
            (snow,-.046,-.095,.881,.25),(cap,-.12,-.124,.744,.235)):
            corner = r*(.29 if i<3 else .39)
            m,b,z = stem+r*dx,y+h*dy,r*width
            p = [(m-z,b-corner),(m,b-h*height),(m+z,b-corner),
                 (m+z*.84,b-corner*.52),(m,b-corner*.09),(m-z*.84,b-corner*.52)]
            d.polygon(p,tint)
            for j in (-1,0,1):
                dot(d,m+j*(z-corner*.82),b-corner*(.94 if j else .49),corner,tint)
            dot(d,m,b-h*height+corner*.354,.56*corner,tint)


def landscape(pic,ground,seed=19):
    w,h = pic.size
    rng = Random(seed)
    clear = ("#dbfaff","#afdfff","#6d9be5","#3453b1")
    far = ("#1c699e","#2f83b0","#53b6cc","#83d5e0")
    near = ("#0a3069","#0d5982","#5aa3d5","#c0f6ff")
    for i in range(61):
        f = rng.random()
        z = (.029+.093*rng.random())*(.35+abs(f-.5))
        y = ground-.056-.035*sin(f*7+.47)
        pine(ImageDraw.Draw(pic),w*f,y*h,w*z,far,rng.uniform(-.036,.036))
    dune(pic,lambda x: ground-.066-.035*np.sin(x*7+.47),clear)
    for i in range(12):
        a = .018+.051*(i%6)+rng.random()*.027
        b = a if i<6 else 1-a
        ht = (.384-.84*a)*rng.uniform(.68,1.12)
        pine(ImageDraw.Draw(pic),b*w,h*(ground-.006-.021*cos(8*b+.54)),ht*w,near,rng.uniform(-.044,.044))
    dune(pic,lambda x: ground-.017-.021*np.cos(x*8+.54),clear)
    dune(pic,lambda x: ground+.012-.017*np.sin(x*8-2.57),
         ("#f5ffff","#d5f6ff","#c2d9ff","#5277da"))
    dune(pic,lambda x: ground+.098+.056*np.sin(x*5.66-.95),
         ("#e8faff","#cce2ff","#95bcff","#5273c8"))
    d = ImageDraw.Draw(pic,"RGBA")
    for _ in range(170):
        x = rng.random()*w
        y = (ground+rng.uniform(0,1-ground))*h
        dot(d,x,y,rng.uniform(.4,2.75)*w/1170,(251,255,255,rng.randrange(100,255)))


def snow(pic,t,*,front=False,seed=51,wind=.028,amount=1):
    rng = Random(seed+int(front))
    w,h = pic.size
    d = ImageDraw.Draw(pic,"RGBA")
    for i in range(round((8 if front else 53)*amount*h/w)):
        z = rng.uniform(.62,1) if front else rng.uniform(.044,.55)
        speed = (.024+.36*z**1.4)
        x = ((rng.random()+wind*t+.017*sin(3*z*t+i))%1.06-.03)*w
        y = ((rng.random()+speed*t*w/h)%1.08-.04)*h
        r = max(1,w*z**1.33*.021)
        if front:
            if abs(x/w-.5)<.41: continue
            glow(pic,x,y,4*r,4*r,ICE,100)
        elif z<.28:
            dot(d,x,y,r,(229,255,255,190))
            glow(pic,x,y,6*r,6*r,ICE,55)
        else:
            glow(pic,x,y,r*4,r*4,ICE,149)
            dot(d,x,y,r*.61,(243,255,255,149))


def impact(pic,x,y,t,color=ICE,energy=1):
    if not 0<=t<=.62: return
    w = pic.width
    g = exp(-t*13)
    glow(pic,x,y-.09*w,1.05*w,.72*w,color,155*g)
    d = ImageDraw.Draw(pic,"RGBA")
    rng = Random(17)
    for i in range(76):
        u = t/rng.uniform(.23,.62)
        f = max(0,1-u)
        dX = rng.uniform(.17,.43)*energy
        dY = rng.uniform(.029,.32)*energy
        m = x+(-1 if i%2 else 1)*w*(.087+dX*(1-f**1.7))
        n = y-w*(4*dY*u*f)
        r = w*rng.uniform(.0025,.017)*f**.6
        if r>.54:
            dot(d,m,n,r,color+(round(240*f**.32),))
            if i%3==0: glow(pic,m,n,r*5,r*5,color,109)


def actor(pic,image,anchor,target,scale,*,shadow=None,safe=0):
    """Register an untrimmed render by its camera pivot. One uniform scale."""
    box = image.getbbox()
    assert box is not None and min(box[0],box[1],image.width-box[2],image.height-box[3])>=1,box
    x,y = target
    left = round(x+(box[0]-anchor[0]*image.width)*scale)
    top = round(y+(box[1]-anchor[1]*image.height)*scale)
    width,height = [max(1,round((box[i+2]-box[i])*scale)) for i in range(2)]
    inset = min(left,top,pic.width-width-left,pic.height-height-top)
    if safe is not None:
        assert inset >= safe,(box,left,top,width,height,inset)
    figure = image.crop(box).resize((width,height),FINE)
    if shadow:
        amount,disp,soft = shadow
        # Work with a padded quarter-size matte. Keep alpha out of the
        # RGB channels to avoid dark rims on the white snow.
        pad = round(soft*.82)+2
        matte = Image.new("L",(width//4+2*pad,height//4+2*pad))
        alpha = figure.getchannel("A").resize((width//4,height//4),Image.Resampling.BOX)
        matte.paste(alpha,(pad,pad))
        matte = matte.filter(ImageFilter.GaussianBlur(soft/4)).point(lambda a: a*amount)
        matte = matte.resize((matte.width*4,matte.height*4),Image.Resampling.BILINEAR)
        px,py = left-4*pad,top-4*pad+round(disp)
        pic.paste("#101542",(px,py,px+matte.width,py+matte.height),matte)
    pic.paste(figure,(left,top),figure)
    return left,top,left+width,top+height
