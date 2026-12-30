"""Alternate attachments on the existing mascot rig. No extra materials."""
import numpy as np
from mesh import unit
from surface import lattice, normal_grid, oval, paint, quadratic, strand

SNOW = paint(235,248,255,.68,.21,12)
WATER = paint(62,141,213,.12,.42,13)
HONEY = paint(255,184,32,.27,.42,14)
SUN = paint(255,93,37,.21,.33,15)
NAVY = paint(20,23,37,.4,.12,16)
MINT = paint(0,191,180,.31,.27,17)
PUNCH = paint(255,91,78,.38,.29,18)
ICE = paint(118,219,251,.16,.21,19)
BLUE = paint(72,186,247,.24,.32,20)
FROST = paint(151,183,225,.15,.52,21)
WOOD = paint(237,162,85,.42,.18,22)


def cube(m,joint,color,center,extent,angle=0,curve=0):
    """A small, capped, curved ribbon or enamel marking."""
    c,s = np.cos(angle),np.sin(angle)
    rotation = np.array([[c,s,0],[-s,c,0],[0,0,1]])
    for i in range(3):
        for k in (-1,1):
            u,v,tri = lattice(3 if curve and i!=0 else 1,1)
            a,b = (i+1)%3,(i+2)%3
            if b==0: a,b = b,a
            p = np.zeros(u.shape+(3,))
            p[...,i],p[...,a],p[...,b] = k,2*u-1,2*v-1
            p *= extent
            p[...,2] += curve*(p[...,0]/extent[0])**2
            n = np.zeros_like(p)
            n[...,i] = k
            if i == 2: n[...,0] = -2*curve*k*p[...,0]/(extent[0]**2)
            if (a==(i+1)%3) != (k==1): tri = tri[:,::-1]
            m.patch(p@rotation+center,tri,joint,color,np.stack([u,v],-1),unit(n)@rotation)


def drop(m,joint,color,at,r,h,angle=0):
    u,v,tri = lattice(8,6)
    a, b = 2*np.pi*u, np.pi*(v-.5)
    y = np.sin(b)
    width = np.cos(b)*(1-.48*y)*r
    p = np.stack([np.sin(a)*width,y*h,np.cos(a)*width],-1)
    normal = normal_grid(p)
    normal[0] = (0,-1,0)
    normal[-1] = (0,1,0)
    c,s = np.cos(angle),np.sin(angle)
    rot = np.array([[c,s,0],[-s,c,0],[0,0,1]])
    good = np.ones((6,8,2),bool)
    good[0,:,0] = good[-1,:,1] = False
    m.patch(p@rot+at,tri[good.ravel()],joint,color,np.stack([u,1-v],-1),normal@rot)


def flake(m,bone,pos,r):
    for a in np.arange(3)*np.pi/3:
        cube(m,bone,ICE,pos,(r,r*.101,r*.094),a)
    # Faceted branches on the six spines. Put all tips in one chart.
    ends = []
    for a in np.arange(6)*np.pi/3:
        u = np.array([np.cos(a),np.sin(a),0.])
        v = np.array([-u[1],u[0],0.])
        for side in (-1,1):
            for x,y in ((.37,0),(.608,0),(.844,.302),(.729,.39)):
                ends.append(x*u+y*side*v+[0,0,.062])
    tip = np.array(ends)
    f = (4*np.arange(12)[:,None]+[0,1,2,0,2,3]).reshape(-1,3)
    f[::4] = f[::4,::-1]
    f[1::4] = f[1::4,::-1]
    m.patch(pos+r*tip,f,bone,ICE,.5+.5*tip[:,:2])


def rain(m,body):
    m.joint('wet',(0,1.07,0),'body')
    m.joint('pool',(0,.01,0),'base')
    oval(m,'pool',WATER,(0,.01,0),(.921,.039,.517),22,6)
    for x,z in [(.764,.166),(-.592,.29),(-.865,.02),(.447,.395),(-.18,.461)]:
        oval(m,'pool',BLUE,(x,.007,z),(.162,.012,.078),10,4)
    for x,y,s in [(-.546,1.24,.026),(-.571,.838,.019),(-.486,.67,.023),(-.32,.867,.014),
                  (.168,1.363,.016),(.473,.84,.021),(.616,.92,.016),(.064,.68,.022),
                  (.36,.562,.015),(-.129,1.313,.017),(-.16,.496,.018),(.502,1.225,.019)]:
        p = body.face(np.array([x,y]))+[0,0,.008]
        drop(m,'wet',FROST,p,s,2.13*s,.12)
    for i in range(14):
        x = -.56+1.12*((i*.61803399)%1)
        y = .52+.746*((i*.451)%1)
        if (.861<y<1.23 and abs(x)<.43):
            y -= .403
        p = body.face(np.array([x,y]))+[0,0,.013]
        drop(m,'wet',FROST,p,.01+(i%3)*.002,.025+.009*(i%4),.092)
    # Drops hanging under the cheeks cut the silhouette against the sky.
    for x,z in ((-.43,.079),(-.126,.27),(.215,.25),(.46,.165)):
        p = body.intersect(np.array([x,.812,z]),np.array([0.,-1.,0.]))
        drop(m,'wet',FROST,p-[0,.022,0],.02,.054,.18)
    for k in range(2):
        for j in range(6):
            x = (-.695 if k==0 else .702)+(j-2.5)*.041
            y = .05+.014*np.sin(j*3.)+.048*(1-j/6.)
            oval(m,'pool',WATER,(x,y,.193),(.023,.022+.01*(j%3),.021),6,4)
    # Stagger the groups so their high return happens above the silhouette.
    for i,group in enumerate([(-.93,-.35,.87),(-.75,.22,.99),(-.62,.46,1.18)]):
        j = m.joint('rain'+str(i),(0,1.36,0))
        for k,x in enumerate(group):
            drop(m,j,WATER,(x,2.17-.20*k,-.13+.21*k),.026,.112,-.24)


def powder(m,body):
    # A ledge of snow caught on the lowest roll of the cloud.
    j = m.joint('drift',(0,.68,.554),'body')
    for i in range(13):
        x = (i-6)*.09
        y = .684+.32*x*x-.045*np.sin(15*x)+.024*np.cos(7*i)
        p = body.face(np.array([x,y]))+[0,0,-.006]
        r = .079+.025*np.sin(8*i)
        oval(m,j,SNOW,p,(.095,r,.063),8,5)
    for i in range(19):
        x = -.512+1.076*((i*.618034)%1)
        y = .596+.447*x*x+.063*np.cos(9*i)
        p = body.face(np.array([x,y]))+[0,0,.013]
        s = .008+.009*(i%4)
        oval(m,j,SNOW,p,(s,)*3,6,4)

    m.joint('powder',(0,1.58,0),'body')
    oval(m,'powder',SNOW,(.066,1.785,0),(.49,.269,.425),16,10)
    for i in range(11):
        x = (i-5)*.121
        h = 1.846-.49*x*x+.042*x+.022*np.sin(13*i)
        z = .396-.653*x*x
        oval(m,'powder',SNOW,(x,h,z),(.134,.128,.147),9,6)
    for i in range(12):
        x = -.64+.116*i
        y = 1.782-.295*x*x+.061*x+.026*np.cos(17*i)
        z = .472-.58*x*x
        oval(m,'powder',SNOW,(x,y,z),(.079,.075,.088),8,5)
    m.joint('mound',(0,0,0))
    oval(m,'mound',SNOW,(0,.015,0),(.824,.103,.38),22,7)
    for k in range(14):
        x = -.76+.116*k
        oval(m,'mound',SNOW,(x,.051+.019*np.sin(8*k),.319-.27*x*x),
            (.127,.057+.021*(k%3),.145),7,5)
    for d,s in [(-1,'L'),(1,'R')]:
        j = m.joint('catch'+s,(d*.54,.414,.094),'hand'+s)
        for i in range(3):
            oval(m,j,SNOW,(d*.54+(i-1)*.07,.506,.211),(.089,.07,.094),8,5)
    for i in (0,1):
        j = m.joint('flake'+str(i),(0,1.08,0))
        for x,y,z in [(-.857,1.792,.19),(-.433,1.929,.726),(-1.025,1.306,.461),
                      (.21,1.806,.513),(.786,1.941,.18),(.921,1.41,.32)]:
            if i: x,y,z = -x+.04,y-.38,z-.14
            flake(m,j,(x,y,z),.061 if x>0 else .056)
            oval(m,j,SNOW,(x-.078,y+.113,z),(.022,)*3,6,4)


def sunshine(m, body):
    j = m.joint('sun',(.625,1.685,-.386))
    oval(m,j,SUN,(.625,1.685,-.386),(.247,.247,.132),18,9)
    for a in np.arange(10)*np.pi*.2:
        oval(m,j,SUN,(.625+.298*np.sin(a),1.685+.298*np.cos(a),-.39),
             (.034,.061,.054),8,5,rotate=-a)
    j = m.joint('sweat',(0,.839,0),'body')
    for x,y in [(-.502,1.29),(-.646,1.07),(-.254,.644),
                (-.054,1.32),(.531,1.154),(.438,.723)]:
        p = body.face(np.array([x,y]))+[0,0,.02]
        drop(m,j,FROST,p,.025,.056,.04)
    j = m.joint('tongue',(0,.933,.569),'body')
    oval(m,j,PUNCH,(.021,.886,.649),(.089,.104,.054),12,8,rotate=.22)
    j = m.joint('fan',(.54,.414,.094),'handR')
    oval(m,j,WOOD,(.54,.542,.15),(.026,.271,.028),10,6,rotate=-.05)
    for k in range(11):
        t = -.99+k*.198
        u,v,tri = lattice(2,4)
        a = t+(u-.5)*.203
        l = .052+v*.275
        p = np.stack([.54+np.sin(a)*l,.493+np.cos(a)*l,
                      .143+.023*np.sin(u*np.pi)+.056*v],-1)
        m.patch(p,tri,j,ICE if k%2 else BLUE,np.stack([u,1-v],-1))
    j = m.joint('oops',(.521,1.323,.466),'body')
    drop(m,j,BLUE,(.521,1.323,.466),.036,.075,.436)


def celebration(m):
    for i in range(6):
        angle = i*np.pi/3+.264
        j = m.joint('paper'+str(i),(1.03*np.cos(angle),1.29+.87*np.sin(angle),.085))
        for k in range(2):
            a = angle+k*.368
            p = (1.092*np.cos(a),1.29+.952*np.sin(a),.253 if i%2 else -.183)
            cube(m,j,(PUNCH,HONEY,MINT)[(i+2*k)%3],p,(.09,.051,.009),
                 angle+2*k,.031)
    m.joint('hello',(1.042,1.543,.503))
    for i in range(3):
        a = i*.48+.028
        oval(m,'hello',BLUE,(.945+.229*np.sin(a),1.449+.276*np.cos(a),.462),
             (.024,.061,.028),10,6,rotate=-a)


def companion(m):
    """The character's small arm rest. The independent meter comes later."""
    j = m.joint('prop',(.806,.0,.283))
    center = np.array([.806,.562,.283])
    u,v,tri = lattice(22,10)
    a,b = (u-.5)*np.pi*2,(v-.5)*np.pi
    def flat(t,p):
        return np.sign(t)*np.abs(t)**p
    w = flat(np.cos(b),.286)
    p = np.stack([.211*flat(np.sin(a),.553)*w,.535*flat(np.sin(b),.39),
                  .162*flat(np.cos(a),.45)*w],-1)
    n = normal_grid(p)
    n[0] = [0,-1,0]
    n[-1] = [0,1,0]
    p[0] = [0,-.535,0]
    p[-1] = [0,.535,0]
    m.patch(p+center,tri,j,HONEY,np.stack([u,1-v],-1),n)
    for i in range(7):
        w = .088 if i%2==0 else .061
        cube(m,j,NAVY,(.652+w,.192+.124*i,.448),(w,.014,.008))
        for x in [.652,.652+2*w]:
            oval(m,j,NAVY,(x,.192+.124*i,.447),(.014,.014,.01),8,4)
    oval(m,j,SNOW,(.806,1.11,.292),(.254,.081,.182),14,8)
    for i in range(4):
        oval(m,j,SNOW,(.618+i*.126,1.097,.393),(.085,.101,.078),10,6)
    oval(m,j,SNOW,(.818,.031,.272),(.364,.108,.281),14,6)


def attach(m,body):
    rain(m,body)
    powder(m,body)
    sunshine(m,body)
    celebration(m)
    companion(m)
