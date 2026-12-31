"""Construct the five rigid toys from the weather card measurements.

The stem/descent ticks are independent surfaces. A fill is an articulated
tube plus a separate cap so the meniscus keeps its shape at any reading.
"""
import numpy as np

from mesh import Mesh
from surface import paint, oval, strand
from forms import panel, ring, tube, relief, lathe, capsule, fillet
from volume import Sculpt

GOLD = paint(255,185,6,.16,.84,25)
INK = paint(26,28,39,.28,.47,26)
SNOW = paint(226,237,255,.69,.39,12)
BLUE = paint(20,140,249,.11,.86,28)
GLASS = paint(159,206,236,.07,.92,27)
CHIP = paint(75,151,246,.12,.72,29)
FROST = paint(83,213,254,.19,.70,34)
RED = paint(252,73,52,.16,.9,30)
COLD = paint(8,188,255,.13,.9,31)
STORM = paint(41,48,69,.18,.93,32)
ELECTRIC = paint(255,173,4,.145,.88,33)
ORANGE = paint(255,95,49,.16,.77,30)


def rain_drop(m,joint,p,w,h,spin=0,material=BLUE):
    profile = np.array([(0,-1),(.43,-.93),(.73,-.75),(.91,-.51),
                        (1,-.24),(.97,.01),(.81,.26),(.49,.62),
                        (.235,.91),(.13,.976),(0,1)])*[w,h]
    part = lathe(m,joint,material,[0.,0.,0.],profile,16)
    s,c = np.sin(spin),np.cos(spin)
    rot = np.array([[c,s,0],[-s,c,0],[0,0,1]])
    part['POSITION'] = part['POSITION']@rot+p
    part['NORMAL'] = part['NORMAL']@rot


def markers(m,forms,curve=None):
    for k,(center,r) in forms.items():
        if not k.startswith('tick'): continue
        if curve is None:
            # Sink enough of every graduation into the curved shoulder
            # to stay attached in profile.
            panel(m,'base',INK,center-[0,0,.024],r+[0,0,.019],
                  r[1],r[2]*.82,n=4,steps=3)
        else:
            # Wrap each raised dash along the barrel.
            x,y,z = center
            a = np.arcsin(x/curve)
            c,s = np.cos(a),np.sin(a)
            rot = np.array([[c,0,-s],[0,1,0],[s,0,c]])
            panel(m,'base',INK,(x,y+.049,c*curve),(r[0]/c,r[1],r[2]),
                  r[1],r[2]*.85,pose=rot,n=4,steps=2)


def drift(m,at,radii,joint='base',lod=12):
    # Settle the snow into the ground plane without a vertical cut.
    # Flatten a low dome only where it meets the shelf underneath.
    size = np.asarray(radii)
    if at[1] < .32 and joint == 'base':
        size = size.copy()
        size[1] = min(size[1],at[1]+.009)
    oval(m,joint,SNOW,at,size,lod,max(5,lod//2))


def ice_cap(m,center,size,joint='base'):
    # A continuous crest. Let the soft foot of each lobe overhang the
    # yellow frame, with one broad shoulder on the right.
    lobes = []
    for x,y,w,h in [(-.763,-.181,.302,.58),(-.477,.123,.357,.661),
                    (-.065,.294,.476,.729),(.43,.045,.422,.734),(.796,-.241,.34,.613)]:
        p = center+size*[x,y,.122]
        lobes.append(((p,size*[w,h,1.1-.34*abs(x)]),.049))
    def scatter(p):
        h = .0036*np.sin(143*p[...,0]+226*p[...,1])*np.sin(169*p[...,2]-14*p[...,0])
        return p+h[...,None]*(p-center)/size
    Sculpt(lobes).sculpt(m,joint,SNOW,center,sides=56,rows=23,deform=scatter)
    for k in range(13):
        theta = k*2.399
        x = (k-6)*.159
        p = center+size*[x,-.318-.458*x*x+.106*np.sin(theta),.72-.21*abs(x)]
        r = .054+.017*np.sin(5*k)
        drift(m,p,[r,1.1*r,.79*r],joint,lod=9)


def enamel(m,forms):
    m.stamps = {0:[('pill',p[:2],r[:2],.39 if k.startswith('tick') else .235)
                  for k,(p,r) in forms.items() if k.startswith('tick') or k in ('track','bulb')]}
    markers(m,forms)


def flakes(m,forms):
    for i in range(3):
        center,size = forms['crystal'+str(i)]
        extent = size[1]
        arm = m.joint('flake'+str(i),center)
        for j in range(6):
            theta = np.pi*j/3+(.06 if i!=1 else -.098)
            axis = np.array([np.sin(theta),np.cos(theta),0])*extent
            side = np.array([axis[1],-axis[0],0])
            capsule(m,arm,FROST,center,center+axis*.825,.128*extent,8,2)
            oval(m,arm,FROST,center+axis*.825,[.152*extent]*3,8,5)
            for d in (-1,1):
                capsule(m,arm,FROST,center+axis*.435,center+axis*.597+side*.191*d,
                        .116*extent,7,2)


def snow(m,f):
    pos,size = f['staff']
    # Keep contact points in the shipped rig. The root is the planting
    # point. The bank remains on the floor when the staff is picked up.
    for side, sign in [('L',-1),('R',1)]:
        m.joint('hand_'+side,pos + [sign*size[0],0,0])
    m.joint('top',pos + [0,size[1],0])
    m.joint('butt',pos - [0,size[1],0])
    m.joint('hub',pos - [0,0,size[2]])
    m.joint('bank',[0,0,0])
    panel(m,'base',GOLD,pos,size,.134,.111,n=8,steps=5)
    enamel(m,f)
    # A narrow raised strip of frost reads against the exposed right edge.
    # The articulated collar is deliberately short of even the longest tick.
    lo,hi = f['tick8'][0][1]+.14,f['tick0'][0][1]+.085
    m.joint('fill',[.255,lo,.222])
    m.joint('level',[.255,hi,.222])
    panel(m,'fill',FROST,(.255,(lo+hi)/2,.213),(.036,(hi-lo)/2,.023),.029,.019)
    for j in (-1,0,1):
        drift(m,[.259+.032*j,hi+.012*np.cos(j*3),.239],(.032,.033,.032),'level')
    center = f['crown'][0]+[.019,-.025,0]
    cap = f['crown'][1]*[.972,1.113,1.22]
    m.joint('cap',center)
    first = len(m.verts)
    ice_cap(m,center,cap,'cap')
    # The palm rests on the crown's actual supporting point, including
    # displacement. Its socket compresses and rocks with the snow.
    skin = np.concatenate([part['POSITION'] for part in m.verts[first:]])
    m.joint('lean',skin[np.argmax(skin[:,1])],'cap')
    # Small solid grains come loose on impact, independently of the
    # three decorative crystals that float around the standalone gauge.
    for i in range(11):
        r = .03+.009*np.sin(7*i)+.013*(i%2)
        q = center+[(i-5)*.051,.014*np.sin(i),.069+.04*np.cos(5*i)]
        j = m.joint('powder'+str(i),q,'cap')
        drift(m,q,[r,.88*r,1.06*r],j,8)
    pos,r = f['bank']
    # Mounds higher at the back, swept low in front of the final tick.
    for k in range(14):
        theta = 2*np.pi*k/14
        x,z = .715*np.sin(theta),.674*np.cos(theta)
        h = 1.021-.741*z+.129*np.sin(5*theta)
        center = [pos[0]+x*r[0],.111+.119*h,pos[2]+z*r[2]]
        drift(m,center,[.241+.052*np.sin(1.7*k),h*r[1]*1.56,.241],joint='bank',lod=18)
    drift(m,(0,.12,0),(.86,.119,.555),joint='bank',lod=24)
    for k in range(9):
        a = k*2*np.pi/9
        drift(m,(.659*np.sin(a),.108,.374*np.cos(a)),(.205,.099,.201),joint='bank',lod=12)
    for x,z,h in ((.44,.361,.187),(-.425,.364,.188),(-.256,.477,.145),(.244,.514,.153)):
        drift(m,(x,h*1.321,z),(.242,h,.183),joint='bank',lod=16)
    drift(m,(.02,.119,.543),(.248,.112,.126),joint='bank',lod=16)
    for i in range(18):
        x = (.33+.042*np.sin(11*i))*(-1 if i%2 else 1)
        y = .345+.078*i+.018*np.cos(i)
        r = .016+.021*(np.sin(i*3.8)+1)*.5
        for j in range(3):
            drift(m,(x+.023*np.sin(12*i+2.37*j),y+.024*j,.194+.008*np.sin(i)),
                  (r*1.184,1.183*r,1.38*r),lod=8)
    flakes(m,f)


def rain(m,f):
    rim,r = f['rim']
    body,b = f['barrel']
    floor = body[1]-b[1]
    top = rim[1]-.038
    r0 = b[0]
    ring(m,'base',GOLD,rim,r[0]-.053,.079,.047,52)
    markers(m,f,r0+.003)
    # Shallow puddle and scattered drops.
    p,w = f['puddle']
    oval(m,'base',BLUE,[0,.136,0],w*[.974,1.01,1.01],32,10)
    for i in range(11):
        a = 2*np.pi*i/11
        x,z = np.sin(a),np.cos(a)
        oval(m,'base',BLUE,[.357*x,.118+.007*x,.332*z],
             [.14+.044*np.sin(7*i),.052,.147],15,7)
        if i%4:
            oval(m,'base',BLUE,[.577*x,.154,.494*z],[.047,.026,.055],8,5)
    for i in range(3):
        p,q = f['drop'+str(i)]
        joint = m.joint('drip'+str(i),p)
        rain_drop(m,joint,p,q[0],q[1],-.027+i*.028)
    rain_drop(m,'base',rim+[-.027,.042,.013],.045,.084,.035)
    lo = floor+.12
    hi = top-.067
    m.joint('fill',[0,lo,0])
    m.joint('level',[0,hi,0])
    pitch = r0-.014
    tube(m,'fill',BLUE,[0,(hi+lo)/2,0],pitch,(hi-lo)/2,.021,48)
    ring(m,'level',BLUE,[0,hi-.008,0],pitch-.012,.021,.014,40)
    for radius,offset in ((.204,.013),(.257,.01)):
        ring(m,'level',BLUE,[0,hi+offset,0],radius,.009,.014,32)
    # Falling drops end at a small ring crown, with the same pivot as
    # the meniscus. Tiny air bubbles ride in the moving water column.
    m.joint('splash',[0,hi,0],'level')
    for i in range(9):
        a = 2*np.pi*i/9
        x,z = np.sin(a),np.cos(a)
        h = .118+.029*np.sin(7*a)
        strand(m,'splash',BLUE,[(.024*x,hi-.022,.024*z),(.071*x,hi+.025,.071*z),
                 (.102*x,hi+.041,.102*z),(.125*x,hi+.071,.125*z),(.172*x,hi+h,.172*z)],
               [.033,.049,.041,.025,.008],10)
        radius = .013+.011*np.cos(a*4)**2
        oval(m,'splash',BLUE,(.18*x,hi+h+.042,.18*z),[radius]*3,8,5)
    rain_drop(m,'splash',[.039,hi+.251,0],.049,.082)
    rain_drop(m,'splash',[.18,hi+.387,.023],.034,.052)
    for i in range(8):
        a = i*2.4
        p = [.091+.123*np.sin(a),hi+.16+.291*i/8,.117*np.cos(a)]
        radius = .009+.006*np.sin(a*4)**2
        oval(m,'splash',BLUE,p,[radius]*3,8,5)
    for i in range(44):
        a = i*2.4
        radius = .007+.012*np.sin(37*a)**2
        y = lo+(.052+.862*(i/44))*(hi-lo)
        x,z = np.sin(a),np.cos(a)
        oval(m,'fill',FROST,[(pitch+.002)*x,y,(pitch+.002)*z],
             [radius]*3,8,5)
    # Broad clear wall and heavy rolled glass foot last, in the same
    # mesh, after every opaque primitive for the single blend range.
    # A pale rear wall is seen only through air. The near skin stays
    # clear enough to show the splash and bubbles inside.
    inside = lathe(m,'base',GLASS,(0,0,0),[(r0-.012,floor+.03),(r0-.012,top)],56)
    inside['NORMAL'] *= -1
    inside['COLOR_0'][:,3] = 0
    ring(m,'base',GLASS,(0,floor+.07,0),r0-.019,.044,.02,48)
    lathe(m,'base',GLASS,(0,0,0),[(r0,floor+.033),(r0,top+.01)],56)


def case(m,forms):
    center,size = forms['case']
    foot,r = forms['foot']
    width = size[0]
    high = center[1]+size[1]-width
    # A continuous outline removes the seam where a block and a
    # separate disc would otherwise meet on the sides of the bulb.
    head = np.linspace(0,np.pi,25)
    top = np.stack([width*np.cos(head),high+width*np.sin(head)],-1)
    shoulder = np.arccos(width/r[0])
    bottom = np.linspace(np.pi-shoulder,2*np.pi+shoulder,39)
    arc = np.stack([r[0]*np.cos(bottom),foot[1]+r[1]*np.sin(bottom)],-1)
    shape = np.vstack([top,arc])
    relief(m,'base',GOLD,[0,0,0],shape,size[2],.105,concave=True,steps=5)


def temperature(m,f,hot):
    case(m,f)
    enamel(m,f)
    bulb,q = f['bulb']
    p,r = f['track']
    dye = RED if hot else COLD
    # The colored column is round in section. A contrasting porcelain
    # recess remains visible above the liquid and a ring frames the bulb.
    w = r[0]*(.83 if hot else 1.44)
    x,z = p[0],.227
    # Preserve the shipped low/high calibration even with the wider
    # trough. A dark recess gives the cyan column a legible leading edge.
    lo,hi = bulb[1],p[1]+r[1]-r[0]*(.83 if hot else 1.02)*.17
    outer = paint(203,44,10,.28,.33,26) if hot else paint(30,59,104,.2,.51,26)
    panel(m,'base',outer,[x,p[1],.203],[w*1.13,r[1]+.058,.014],w,.012,n=7)
    lining = paint(176,201,223,.18,.57,35) if hot else paint(19,40,78,.3,.23,26)
    tube(m,'base',lining,[x,p[1],.184],w*.838,r[1],.051,30)
    oval(m,'base',lining,[x,p[1]+r[1]-.023,.184],[w*.823]*3,24,12)
    oval(m,'base',outer,bulb+[0,0,.021],q*[1.008,1.008,.21],32,13)
    oval(m,'base',dye,bulb+[0,0,.039],q*[.989,.989,.98],36,22)
    # Start where the top of the meniscus meets the bulb’s shoulder.
    # A small nonzero reading should already clear the colored reservoir.
    lo += q[1]*(.605 if hot else .64)
    m.joint('fill',[x,lo,z])
    m.joint('level',[x,hi,z])
    tube(m,'fill',dye,[x,(lo+hi)/2,z+.004],w*.88,(hi-lo)/2,.003,32)
    oval(m,'level',dye,[x,hi,z+.004],[.88*w,(.841 if hot else .413)*w,.88*w],28,14)
    if hot:
        pos,r = f['sun']
        axis = m.joint('sun',pos)
        oval(m,axis,ORANGE,pos,r,34,18)
        for a in np.linspace(0,2*np.pi,11,endpoint=False):
            direction = np.array([np.sin(a),np.cos(a),0])
            capsule(m,axis,ORANGE,pos+.307*direction,pos+.384*direction,.055,12,4)
    else:
        # A little enamel arrow rides the meniscus. Its point stays
        # exactly at the reading, even when the tube flexes on a score.
        profile = np.array([(-.114,-.023),(-.087,-.048),(.076,-.048),(.157,0),
                            (.076,.048),(-.087,.048),(-.114,.023)])
        edge = fillet(profile,[.015,.015,.013,.012,.013,.015,.015],4)
        relief(m,'level',INK,(x,hi,.311),edge,.029,.014,steps=3)
        relief(m,'level',SNOW,(x,hi,.34),edge*[.854,.644],.014,.009,steps=3)
        ice_cap(m,f['cap'][0]-[0,.005,0],f['cap'][1]*[.969,1.26,1.367])
        for x,y,h,rad in [(-.312,1.641,.19,.036),(-.237,1.585,.23,.026),
                          (.314,1.625,.199,.035),(.214,1.692,.147,.031),(.265,1.416,.105,.033)]:
            lathe(m,'base',CHIP,[x,y,.207],[(0,-h),(.45*rad,-h*.88),
                  (.86*rad,.24*h),(rad,.87*h),(0,h)],10)
        for i,k in enumerate(('iceL','iceR')):
            p,q = f[k]
            a = (-.413,.458)[i]
            c,s = np.cos(a),np.sin(a)
            pose = np.array([[c,0,-s],[0,1,0],[s,0,c]])
            pos = [p[0]*.982,p[1]+.036,(-.065,.22)[i]]
            panel(m,'base',CHIP,pos,q*[.837,.83,1.0],.056,.034,
                  spin=(.105,-.11)[i],pose=pose@np.array([[1,0,0],[0,.977,.213],[0,-.213,.977]]),n=5,steps=4)
        for i in range(12):
            a = i*np.pi/6
            drift(m,(.468*np.sin(a),.103,.358*np.cos(a)),
                  [.179,.086+.033*np.cos(5*a),.159],lod=12)
        for i in range(12):
            x = (.246,-.249)[i%2]+.019*np.sin(3.7*i)
            r = .025+.012*np.sin(i*7)
            drift(m,[x,.648+.079*i,.164],(r,r*1.46,r*1.67),lod=9)


def lightning(m,f,guide):
    lobes = [(f['puff'+str(i)],.053 if i<4 else .069) for i in range(8)]
    sculpt = Sculpt(lobes)
    sculpt.sculpt(m,'base',STORM,np.array([.0,1.206,.025]),sides=108,rows=66)
    for i in range(2):
        p,r = f['drop'+str(i)]
        m.joint('drip'+str(i),p)
        rain_drop(m,'drip'+str(i),p,r[0],r[1],-.036)
    p,q = f['strike']
    profile = np.array(guide['notes']['bolt'])*q[:2]
    profile[4] += [-.04,-.103]
    points = fillet(profile,[.098,.082,.035,.079,.057,.039,.084],9)
    relief(m,'base',ELECTRIC,p+[0,0,.144],points,q[2],.045,concave=True,steps=6)


def model(guide):
    m = Mesh()
    m.joint('base',[0,0,0])
    f = {key:np.array(value) for key,value in guide['forms'].items()}
    name = guide['name']
    if name == 'snowGauge':
        snow(m,f)
    elif name == 'rainGauge':
        rain(m,f)
    elif name in ('heatGauge','coldGauge'):
        temperature(m,f,name=='heatGauge')
    elif name == 'lightning':
        lightning(m,f,guide)
    else:
        raise ValueError(name)
    return m
