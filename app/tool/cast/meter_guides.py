"""Read the weather artwork into calibrated, editable four-view guides."""
import numpy as np

from cards import Card

SOURCES = {
    'snowGauge': ('w_snow','Snow depth'),
    'rainGauge': ('w_rain','Rainfall'),
    'heatGauge': ('w_heat','Heat'),
    'coldGauge': ('w_cold','Cold'),
    'lightning': ('w_bolt','Lightning'),
}
GOLD = '#ffbf13'
INK = '#171d2c'
RED = '#ff543a'
ICE = '#88dcff'
SNOW = '#f4f7ff'
RAIN = '#178cf4'
GLASS = '#badaf9'


def make(folder,name):
    c = Card(folder,name,*SOURCES[name])
    c.notes['pitch'] = {'snowGauge': 2.45, 'rainGauge': 7.6, 'coldGauge': 3.0}.get(name,0)
    r,g,b = c.r,c.g,c.b
    yellow = c.regions((r>188)&(r-b>82)&(g>105),2000)[0]
    blue = c.regions((b-r>65)&(b>168),2100)
    ticks = c.regions((r<63)&(g<65)&(b<73),950)
    gold,top,right,base = yellow
    if name == 'snowGauge':
        c.cx = (gold+right)/2
        width = (right-gold)/2
        c.add('staff',GOLD,(c.cx,(top+base)/2-3,width*.98,(base-top)/2+28),0,104,73)
        for k,p in enumerate(c.pieces[1:4]):
            c.box(f'crystal{k}',ICE,p[1:],[-24,42,84][k],21)
        c.add('crown',SNOW,(c.cx,(c.top+top)/2+12,width-10,(top-c.top)/2+22),5,116)
        c.add('bank',SNOW,(c.cx,c.bottom-79,(c.pieces[0][3]-c.pieces[0][1])/2,79),6,271)
        front = 111
        c.notes['fill'] = .73
    elif name == 'rainGauge':
        c.cx = (gold+right)/2
        half = (right-gold)/2
        c.add('rim',GOLD,(c.cx,(top+base)/2,half,32),0,half,31)
        lo,hi = top+47,c.bottom-65
        width = half*.87
        c.box('barrel',GLASS,[c.cx-width,lo,c.cx+width,hi],0,width,25)
        c.add('puddle',RAIN,(c.cx,c.bottom-57,242,35),0,213)
        for k,p in enumerate(c.pieces[1:4]):
            c.box(f'drop{k}',RAIN,p[1:],[-20,-11,24][k],(p[3]-p[1])/2)
        c.add('liquid',RAIN,(c.cx,716,width-16,186),18,width-9,26)
        front = width
        # Use the first broad blue meniscus in the middle of the barrel.
        pool = c.mask & (b-r>100)&(b>153)
        line = np.count_nonzero(pool[:,393:632],axis=1)
        y = next(i for i in range(350,740) if line[i]>154)
        c.notes['fill'] = (hi-y-48)/(hi-lo-73)
    elif name in ('heatGauge','coldGauge'):
        hot = name == 'heatGauge'
        if hot:
            liquid = c.regions((r-g>83)&(b<139),6500)
            bulb, sun = liquid[:2]
            c.cx = (bulb[0]+bulb[2])*.5
            radius = (bulb[2]-bulb[0])*.5
            tube = (max(z[0] for z in ticks)-min(z[2] for z in ticks))*.486
            c.add('sun','#ff7942',((sun[0]+sun[2])/2,(sun[1]+sun[3])/2,130,130),-114,74)
            height, outer, low = 103,137,bulb[3]-radius
            color, center = RED,c.cx
            for k,p in enumerate(ticks):
                c.box(f'tick{k}',INK,p,99,11,17)
        else:
            bulb,left,rightCube = blue[:3]
            c.cx = (gold+right)*.5
            for key,p in [('iceL',rightCube),('iceR',left)]:
                c.box(key,ICE,p,75,(p[2]-p[0])*.41,27)
            # The stem sits to the left of the graduations on the cold toy.
            center = np.mean(np.where((b[587]-r[587]>100)&(b[587]>179)&c.mask[587])[0])
            radius = (bulb[2]-bulb[0])*.5
            tube = .357*radius
            height,outer,low = 99,128,bulb[3]-radius
            color = '#16d2ff'
            # The highlights on the recess are almost cyan. Detect a
            # broad band of the darker column, excluding the cubes.
            cold = (b-r>142)&(b>220)&(r<81)&c.mask
            band = np.count_nonzero(cold[:,int(center)-20:int(center)+21],axis=1)
            redline = next(i for i in range(height,int(low)) if band[i]>11)
            c.add('cap',SNOW,(c.cx,c.top+65,159,68),0,105)
            c.add('bank',SNOW,(c.cx,c.bottom-43,296,43),-17,204)
            for k,p in enumerate(ticks):
                c.box(f'tick{k}',INK,p,101,11,17)
        h = low-height
        c.add('case',GOLD,(c.cx,height+h*.5,outer,h*.5),0,93,outer-.4)
        c.add('foot',GOLD,(c.cx,low,radius+51,radius+51),0,107)
        c.add('bulb',color,(center,low,radius,radius),81,radius*.68)
        c.add('track',GLASS,(center,low-h*.443,tube,h*.443),95,tube*.72,tube)
        if hot:
            proportion = float(np.clip((low-bulb[1])/(h*.886),0,1))
        else:
            lo,hi = low-.64*radius,low-.886*h
            proportion = float(np.clip((lo-redline-.38*tube)/(lo-hi),0,1))
        c.add('liquid',color,(center,low-h*.443*proportion,tube*.85,h*.443*proportion),
              117,tube*.61,tube)
        c.notes['fill'] = proportion
        return c
    else:
        bolt = c.regions((r>179)&(g>92)&(b<135),6800)[0]
        c.box('strike',GOLD,bolt,68,54,38)
        # Extrapolate sharp corners from the measured gold contour,
        # then round those corners in the actual extruded part.
        x0,y0,x1,y1 = bolt
        mask = ((r>179)&(g>92)&(b<135)&c.mask)[y0:y1,x0:x1]
        def edge(start,end,side):
            x = np.arange(mask.shape[1])
            samples = np.arange(round(len(mask)*start),round(len(mask)*end))
            values = [x[mask[row]][side] for row in samples]
            t = 1-2*samples/len(mask)
            slope,bias = np.polyfit(t,2*np.array(values)/len(x)-1,1)
            return lambda at: float(slope*at+bias)
        l = edge(.13,.37,0)
        r1 = edge(.098,.226,-1)
        r2 = edge(.36,.92,-1)
        toe = edge(.58,.87,0)
        c.notes['bolt'] = [[l(1),1.03],[r1(.96),.96],[r1(.45),.45],
                           [r2(.45),.45],[toe(-1.12),-1.12],[toe(-.045),-.045],
                           [l(-.045),-.045]]
        x0,y0,x1,y1 = c.bounds((r<108)&(g<115)&(b>r)&c.mask&(np.indices(r.shape)[0]<597))
        span = x1-x0
        for k,(x,y,w,h,z) in enumerate(((.493,.688,.424,.25,-.039),(.493,.387,.257,.372,.012),
                    (.292,.47,.173,.209,-.009),(.727,.47,.16,.203,-.006),(.157,.711,.142,.225,.032),
                    (.851,.696,.144,.227,.031),(.42,.683,.237,.181,.042),(.709,.662,.183,.241,.098))):
            c.add('puff'+str(k),'#242c45',(x0+x*span,y0+y*(y1-y0),w*span,h*(y1-y0)),
                  z*span,min(.253,w)*span*(.967 if k<6 else .779))
        for k,p in enumerate(c.pieces[1:3]):
            c.box('drop'+str(k),RAIN,p[1:],-18,(p[3]-p[1])/2)
        c.notes['fill'] = 1.
        return c
    for k,p in enumerate(sorted(ticks,key=lambda t:t[1])):
        c.box(f'tick{k}',INK,p,front,12,16)
    return c
