"""Blocking for the poster shoot and silent preview, with actual CST1 performances."""
from __future__ import annotations
from dataclasses import dataclass
from functools import lru_cache
from itertools import groupby
from math import pi, sin, cos
from random import Random
import json

from PIL import ImageDraw

from review import MEDIA, PAIRS, SHOTS, catalog, render, fonts
from store_art import (BLUE, TEAL, YELLOW, arena, confetti, dais, headline, planet,
                       rays, sparks, tag)
from winter import (AQUA, GOLD, ICE, actor, dot, ease, glow, impact, landscape, sky, snow)

BOOK = catalog()


@dataclass(frozen=True)
class Part:
    cue: str
    x: float
    foot: float
    side: float
    start: float = 0
    angle: float = 0
    city: str = ""
    before: str = ""
    after: str = ""

    @property
    def model(self):
        return self.city or BOOK[self.cue]["rig"]

    def sample(self,t):
        name,value = self.cue,t-self.start
        if self.before and value<0:
            name = self.before
            value += BOOK[name]["seconds"]
        elif self.after and value>=BOOK[name]["seconds"]:
            name = self.after
            value -= BOOK[self.cue]["seconds"]
        key = BOOK[name]
        value = max(0,value)
        assert key["rig"]==BOOK[self.cue]["rig"]
        return name,round(value%key["seconds"] if key["loop"] else min(key["seconds"],value),7)


@dataclass(frozen=True)
class Stage:
    slug: str
    headline: tuple[str,str]
    length: int
    moment: int
    cast: tuple[Part,...]


# The same blocking drives both poster sizes and the cut. Each poster
# corresponds to a precise frame of its chapter, before video compression.
SCENES = (
    Stage("01-snowfall",("Fantasy","Snowfall"),180,111,(
        Part("titleBeat",.5,.419,1.415),
        Part("cheerBig",.5,.86,1.023,1.5,before="idleBreath",after="idleBreath"),
    )),
    Stage("02-league",("Start a","league"),180,87,(
        Part("cheerBear",.161,.441,.366,1.018,12),
        Part("tauntPenguin",.823,.441,.377,.659,-15),
        Part("cheerYeti",.491,.446,.477,1.064),
        Part("showInvite",.5,.692,1.118,.245),
        Part("cheerCactus",.164,.87,.371,1.2,13),
        Part("tauntSun",.834,.865,.381,.949,-14),
        Part("cheerBolt",.498,.927,.535,1.056),
    )),
    Stage("03-draft",("Draft 8 cities","Start 7"),210,99,(
        Part("scoredHouston",.5,.453,.495,.216,0),
        Part("idleBoston",.165,.497,.357,0,11),
        Part("idlePhoenix",.812,.516,.392,0,-14),
        Part("scoredMiami",.147,.683,.39,1.938),
        Part("idleDenver",.846,.697,.31),
        Part("scoredNewOrleans",.247,.855,.407,2.378,4),
        Part("scoredCheyenne",.751,.882,.457,.736,-11),
        Part("scoredBuffalo",.497,.698,.723,1.33,9),
    )),
    Stage("04-weather",("Score with","real weather"),210,104,(
        Part("bigSnowCity",.274,.561,.751,1.26,6,"cityBuffalo"),
        Part("bigRainCity",.724,.561,.682,1.225,-7,"citySeattle"),
        Part("bigHeatCity",.247,.854,.642,1.272,11,"cityPhoenix"),
        Part("bigColdCity",.746,.848,.575,1.261,-8,"cityDenver"),
    )),
    Stage("05-faceoff",("Go head","to head"),210,57,(
        Part("duelStareBear",.5,.512,1.115,.54,after="duelFlexBear"),
        Part("duelShakeSun",.5,.864,1.183,.47),
    )),
    Stage("06-week",("Win the","week"),210,148,(
        Part("revealWeek",.499,.496,.805,.232),
        Part("win",.495,.812,.983,1.114),
        Part("revealSnow",.211,.91,.29,1.66,-12),
        Part("revealUpset",.795,.92,.304,1.831,13),
        Part("revealLineup",.5,.937,.348,1.943),
    )),
)


@lru_cache(maxsize=128)
def polycount(stem,cue):
    folder = MEDIA/"cities"/stem if stem.startswith("city") else MEDIA/cue
    row = json.loads((folder/"review.json").read_text())
    assert row["model"] == stem
    return row["triangles"]


def entry(p):
    k = p.cue
    info = dict(cue=k,model=p.model,triangles=polycount(p.model,k))
    if k in PAIRS:
        stem,mate = PAIRS[k]
        info.update(prop=stem,propCue=mate,propTriangles=polycount(stem,mate))
    info["sequence"] = [s for s in (p.before,k,p.after) if s]
    for s in info["sequence"]:
        assert PAIRS.get(s,(None,None))[0]==info.get("prop")
    info["tracks"] = sorted({t for s in info["sequence"] for t in ([s,PAIRS[s][1]] if s in PAIRS else [s])})
    return info


def record(scene):
    cast = []
    for p in scene.cast:
        cue,t = p.sample(scene.moment/60)
        assert p.cue==cue
        cast.append(dict(**entry(p),sample=t))
    count = sum(p["triangles"]+p.get("propTriangles",0) for p in cast)
    title = "Draft 8 cities. Start 7." if scene.slug=="03-draft" else " ".join(scene.headline)
    return dict(name=scene.slug,title=title,parts=cast,triangles=count,
                posterFrame=scene.moment,frames=scene.length)


def set_art(scene,size):
    w,h = size
    ident = scene.slug[:2]
    theme = {"01":"night","02":"arena","03":"dawn","04":"night","05":"arena","06":"arena"}[ident]
    pic = arena(size) if ident=="05" else sky(size,.574,theme,58+int(ident))
    if ident=="01":
        landscape(pic,.852)
        glow(pic,.5*w,.854*h,.9*w,.121*w,(37,68,149),182)
    elif ident=="02":
        rays(pic,.5*w,.578*h,21,75)
        glow(pic,.5*w,.582*h,1.36*w,1.238*w,AQUA,135)
    elif ident=="03":
        planet(pic)
    elif ident=="04":
        glow(pic,.8*w,.476*h,w,w,(34,82,241),222)
        glow(pic,.143*w,.78*h,.99*w,w,(247,90,71),239)
        glow(pic,.73*w,.81*h,.967*w,.89*w,(0,170,254),194)
        rays(pic,.215*w,.736*h,18,53)
        for p,tint in zip(scene.cast,(BLUE,BLUE,YELLOW,TEAL),strict=True):
            dais(pic,w*p.x,h*p.foot,.389*w,tint)
    elif ident=="05":
        for p in scene.cast:
            for x,tint in ((.253,BLUE),(.747,YELLOW)):
                dais(pic,x*w,h*(p.foot+.006),.437*w,tint)
    elif ident=="06":
        rays(pic,.5*w,.504*h,23,116)
        glow(pic,w*.47,h*.459,w*1.49,w*1.23,GOLD,161)
        dais(pic,w*.499,h*.814,w*.77,TEAL)
    return pic


def atmosphere(pic,scene,t):
    w,h = pic.size
    ident = scene.slug[:2]
    if ident in ("01","02","03"):
        snow(pic,t,amount=.76 if ident=="01" else .34)
    if ident=="01":
        impact(pic,.5*w,.86*h,t-2.2,energy=.76)
        if t>1.563: confetti(pic,t,11,.52*ease(1.563,1.8,t))
    if ident=="02":
        impact(pic,.5*w,.599*h,t-.695,color=AQUA,energy=1.26)
    if ident=="03":
        for i in range(8):
            theta = 2*pi*(t/9+i/8)
            pt = ((.5+.451*sin(theta))*w,(.594+.308*cos(theta))*h)
            glow(pic,*pt,.048*w,.048*w,ICE,243)
    if ident=="04":
        weather(pic,t)
    if ident=="05":
        for i in (0,1):
            u = t-.95
            impact(pic,.5*w,h*(.482 if i==0 else .814),u,AQUA if i==0 else GOLD,.773)
    if ident=="06":
        confetti(pic,t,21,1.6)
        impact(pic,w*.5,h*.506,t-.712,GOLD,.974)
        impact(pic,w*.5,h*.791,t-2.014,ICE,.945)
    sparks(pic,t,94+int(ident))


def weather(pic,t):
    w,h = pic.size
    d = ImageDraw.Draw(pic,"RGBA")
    rng = Random(72)
    for i in range(105):
        x = rng.random()
        v = (rng.random()+(.29 if x<.5 else 1.28)*t)%1
        y = (.268+.291*v)*h
        r = rng.uniform(.001,.005)*w
        y += r
        a = round(189*sin(v*pi))
        if x<.5:
            dot(d,x*w,y,r,(250,255,255,a))
        else:
            d.line((x*w,y,x*w-r*1.19,y+6*r),(209,228,255,a),max(1,round(r*.52)))
    for i in range(28):
        x = rng.random()
        v = (rng.random()+.35*t)%1
        y = (.874-.24*v)*h
        r = rng.uniform(.004,.017)*w
        color = (255,179,62) if x<.5 else (135,249,245)
        glow(pic,x*w,y,4*r,4*r,color,106*sin(v*pi))


def label(pic,scene,t):
    w,h = pic.size
    ident = scene.slug[:2]
    if ident=="01":
        tag(pic,"Real weather. Your league.",w*.5,h*.928,round(.066*w))
    else:
        tone = {"02":TEAL,"03":YELLOW,"04":BLUE,"05":YELLOW,"06":YELLOW}[ident]
        headline(pic,scene.headline,tone,.153)
    if ident=="05":
        tag(pic,"VS",w*.5,h*.607,round(.188*w),"#ffdf65")
    if ident=="04":
        for (x,y,line,tint) in ((.274,.612,"Snow","#b6fbff"),(.724,.612,"Rain","#88c7ff"),
                                (.247,.907,"Heat","#ffab77"),(.746,.907,"Cold","#7fe3f5")):
            tag(pic,line,w*x,h*y,round(.063*w),tint)


def take(part,cells,w,quality):
    """Cache only the current Metal pose. Hold it for repeated timestamps."""
    pixels = max(224,round(w*part.side*quality/4)*4)
    samples = (part.sample(i/60) for i in cells)
    for key,run in groupby(samples,key=lambda row:row[0]):
        times = [t for _,t in run]
        unique = [v for i,v in enumerate(times) if i==0 or times[i-1]!=v]
        images = render(part.model,SHOTS[part.cue],unique,pixels,BOOK[key],angle=part.angle,alpha=True)
        for i,value in enumerate(times):
            if i==0 or times[i-1]!=value: frame = next(images)
            yield frame
        assert next(images,None) is None


def place(pic,im,part,idx,scene,t):
    w,h = pic.size
    ident = scene.slug[:2]
    x,y,side = w*part.x,h*part.foot,w*part.side
    camera = SHOTS[part.cue]
    zoom = 1
    if part.cue=="titleBeat":
        # Start over centre ice. As the mascot rises, the camera reveals
        # the full double-height composition.
        y += .109*h*(1-ease(.215,1.11,t))
        zoom = .694+.306*ease(.57,1.14,t)
        impact(pic,x,y,t-.38,energy=.92)
        impact(pic,x,y-.32*side,t-.64,energy=.58)
    if part.cue=="cheerBig":
        zoom = .947+.053*ease(.48,1.244,t)
        glow(pic,x,y,w*.71,w*.108,(8,34,97),139-90*sin(pi*ease(1.65,2.2,t)))
    if ident=="02":
        u = t-.106*idx
        y += w*.056*(1-ease(.08,.438,u))
        if part.cue=="showInvite":
            zoom = .625+.375*ease(.127,.559,u)
        else:
            zoom = .74+.26*ease(-.01,.382,u)+.044*sin(pi*ease(.18,.61,u))
            y -= sin(3*t+idx*1.659)*w*.008
    if ident=="03":
        u = t-.08*idx
        zoom = .625+.375*ease(-.03,.414,u)+.059*sin(pi*ease(.21,.665,u))
        lift = sin(2.49*t+idx*1.01)*.014*w
        x += w*.013*cos(t*2.13+idx)
        y += lift+.056*w*(1-zoom)
        glow(pic,x,y-lift,.29*w,.041*w,(66,245,233),208)
    if ident=="04":
        u = t-.139*idx
        zoom = .56+.44*ease(-.04,.46,u)
        glow(pic,x,y,w*.316,w*.052,(4,14,51),209)
    if ident=="05":
        zoom = .88+.12*ease(-.1,.737,t)
        if idx==0: zoom -= .097*ease(1.71,2.173,t)*(1-ease(2.76,3.34,t))
        for x0 in (.253,.747): glow(pic,w*x0,y,w*.42,w*.054,(7,17,54),218)
    if ident=="06":
        delay = part.start-.658 if idx>=1 else -.2
        zoom = .08+.92*ease(delay,delay+.361,t)
        if idx==1: glow(pic,x,y,w*.65,w*.077,(4,14,51),214)
        if idx==0:
            y += .052*h*(1-ease(.62,1.27,t))+.008*w*sin(t*3.79)
    side *= zoom
    if part.cue=="showInvite" and part.sample(t)[1]>=.90:
        # The word is only a six-letter specimen in the blank inset.
        # A live code is never used in a store draft.
        im = im.copy()
        n = im.width
        d = ImageDraw.Draw(im)
        face = fonts(round(.099*n),True)
        l,a,r,b = face.getbbox("INVITE")
        pos = (.424*n-(l+r)*.5,.539*n-(a+b)*.5)
        box = d.textbbox(pos,"INVITE",font=face)
        assert .225*n<=box[0] and .62*n>=box[2] and .454*n<=box[1] and .62*n>=box[3],box
        assert all(hi<128 for _,hi in im.crop(box).getextrema()[:3])
        d.text(pos,"INVITE",fill="#ffffff",font=face)
    if zoom<=.081: return None
    try:
        return actor(pic,im,(.5,camera.foot),(x,y),side/im.width,
                     shadow=(.437,w*.019,w*.018) if zoom>.18 else None,safe=max(1,round(w*.016)))
    except AssertionError as exc:
        raise ValueError(scene.slug,part.cue,t,exc.args) from exc


def shots(scene,cells,size,quality=1.12,boxes=None):
    w,h = size
    backdrop = set_art(scene,size)
    performers = [take(p,cells,w,quality) for p in scene.cast]
    for k,*group in zip(cells,*performers,strict=True):
        pic = backdrop.copy()
        t = k/60
        atmosphere(pic,scene,t)
        rects = {}
        for i,(p,im) in enumerate(zip(scene.cast,group,strict=True)):
            rects[p.cue] = place(pic,im,p,i,scene,t)
        if boxes is not None: boxes.append(rects)
        if scene.slug.startswith("01"):
            snow(pic,t,front=True)
        label(pic,scene,t)
        yield pic
