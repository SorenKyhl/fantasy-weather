"""Dioramas. Recover the plan from the waterline and roof coordinates.

Each source is the perspective view of a compact circular island. Invert
its camera to lift the visible landmarks to a plan, placing hidden edges
and backs by hand. Coordinates in the design tables are on a 310 pt proof.
"""
from math import cos, sin, radians

import numpy as np

from plate import Plate


# Title, row across widest part of land, near lip, elevation, base
CITIES = {
    'buffalo': ('Buffalo',235,254,9,'5e91ca'),
    'chicago': ('Chicago',220,246,9,'244d79'),
    'denver': ('Denver',219,247,10,'8199bc'),
    'miami': ('Miami',221,226,9,'06b9cf'),
    'nola': ('New Orleans',217,235,10,'477a99'),
    'phoenix': ('Phoenix',216,236,11,'b74f36'),
    'sanantonio': ('San Antonio',220,243,13,'bb835a'),
    'seattle': ('Seattle',231,246,9,'36658e'),
}
SOURCES = {key+'Island': ('c_'+key,row[0]) for key,row in CITIES.items()}


class Island(Plate):
    def __init__(self,folder,name):
        art,title = SOURCES[name]
        super().__init__(folder,name,art,title+' · city medallion')
        _,mid,lip,pitch,tint = CITIES[art[2:]]
        self.notes.update(pitch=pitch,tints={})
        self.eye = self.notes['unit']*1.08
        self.focal = 14*self.notes['unit']
        self.c,self.s = cos(radians(pitch)),sin(radians(pitch))
        _,r = self.width_at(mid)
        self.deck = self.lift(155,lip,r)[1]
        # Allow for the bulge of the bank and the perspective scale
        # at the measured equator. Land and water follow the same disc.
        r *= 1-self.deck*self.s/self.focal
        self.put('rock',tint,0,self.deck*.38,0,r*.978,self.deck*.38,r*.978)
        self.put('rim',tint,0,self.deck*.8,0,r,self.deck*.2,r,10)

    def put(self,key,tint,x,y,z,w,h,d,rounding=None):
        self.notes['tints'][key] = tint
        self.part(key,'#'+tint,x+155,self.notes['foot']-y,w,h,z,d,rounding)

    def lift(self,x,y,z):
        v = self.notes['foot']-self.eye-y
        h = (self.eye+v*(1-self.c*z/self.focal)+self.s*z)/(self.c+v*self.s/self.focal)
        scale = 1-(self.c*z+self.s*h)/self.focal
        return (x-155)*scale,h,scale

    def mass(self,key,tint,x,y,z,w,h,d,rounding=None):
        a,b,k = self.lift(x,y,z)
        self.put(key,tint,a,b,z,w*k,h*k,d,rounding)

    def tower(self,key,tint,x,y,z,width,depth):
        # Measure a roof and let the bearing wall continue down to land.
        a,b,k = self.lift(x,y,z)
        assert b>self.deck
        self.put(key,tint,a,(b+self.deck)/2,z,width*k/2,(b-self.deck)/2,depth/2,1.8)

    def blocks(self,rows):
        for i,row in enumerate(rows):
            self.tower('tower'+str(i),*row)

    def sky(self,x,y,z,w,h):
        # Upper contour from the foreground mask in a sky-only window.
        a = self.d
        yy,xx = np.where(self.mask[:round((y+h+2)*a)])
        keep = (abs(xx/a-x)<w+5) & (yy/a>y-h-6)
        top = yy[keep].min()/a
        self.mass('storm','abc7f3',x,.5*(top+y+h),z,w,.5*(y+h-top),w*.43)

    def solar(self,x,y,z,w):
        # The hot core survives cloud/rock occlusion at the foot of the
        # disc. The top and the width fix its centre.
        yy,xx = np.ogrid[:self.height,:self.width]
        mask = ((xx/self.d-x)**2+(yy/self.d-y)**2 < (w+3)**2) & (self.r>240) & (self.g>102)
        y0,x0 = np.where(mask)
        width = (x0.max()-x0.min()+1)/(2*self.d)
        self.mass('disc','ffac3d',(x0.max()+x0.min())/(2*self.d),
                  y0.min()/self.d+width,z,width,width,.8*width)


def seattle(p):
    p.sky(157,40,-35,62,26)
    p.mass('rainier','aec8e9',93,150,-63,64,36,35)
    p.blocks([
        ('4d80b6',77,140,-41,28,23), ('386187',109,135,-27,17,19),
        ('6aaee1',110,141,-54,37,24), ('39649a',129,160,-15,16,18),
        ('3765a1',169,123,-47,16,22), ('285087',191,107,-43,22,22),
        ('456ba9',202,144,-16,20,20), ('488aca',218,128,-44,25,22),
        ('d47866',237,141,-18,18,21), ('6889c3',252,152,-32,13,16),
        ('9b6d60',102,170,6,29,24), ('6385aa',181,150,-4,24,18),
        ('c6664e',194,177,19,33,17), ('7084ac',214,163,-6,15,14),
    ])
    p.tower('spire','f1def0',153,52,24,7,8)
    p.mass('saucer','ebb17a',153,78,24,19,9,18)
    p.mass('wheel','ffc569',239,185,40,17,17,3)
    p.tower('market','edbb90',80,201,61,66,23)
    p.mass('sails','e8efff',80,193,61,34,18,18)
    p.mass('ferry','eff7ff',201,226,91,25,7,7,4)
    for i,(x,y,z) in enumerate([(39,153,-13),(32,165,35),(66,195,87),(136,188,67),
                                (269,163,-21),(279,172,26)]):
        p.tower('fir'+str(i),'28746f',x,y,z,20,19)


def chicago(p):
    p.blocks([
        ('42587c',52,128,-20,14,18), ('495375',69,105,-55,21,21),
        ('b55232',77,117,-21,24,17), ('3b5c99',115,88,-52,20,21),
        ('825c76',102,113,-22,26,23), ('395581',177,88,-50,25,28),
        ('394a6d',207,67,-49,16,20), ('b96942',227,100,-65,17,14),
        ('455076',239,119,-40,15,19), ('564670',64,141,9,32,23),
        ('a7554b',101,141,2,25,21), ('c3745b',118,151,-7,21,20),
        ('805063',200,102,-19,16,12), ('5277a2',219,145,-24,18,15),
    ])
    p.tower('prism','4366a2',91,76,-69,20,23)
    p.tower('willis','28344a',143,14,-39,26,28)
    p.tower('clock','fbd497',59,142,44,33,26)
    p.mass('wheel','ffae5a',255,148,-24,15,18,3)
    p.mass('track','a16a4a',123,184,46,85,7,10,2)
    p.mass('train','efe1d6',127,171,47,62,8,7,3)
    p.mass('gate','939ab2',110,218,91,31,18,14)
    p.tower('quay','ff9b4e',236,164,-57,48,24)


def denver(p):
    p.mass('summit','cfebff',157,114,-84,95,65,42)
    p.mass('west','81a9db',92,138,-61,57,57,33)
    p.mass('east','a5c5e8',229,133,-51,53,52,34)
    p.blocks([
        ('457197',58,134,-17,21,19),('2196d2',85,140,-21,24,19),
        ('324879',105,113,-42,20,18),('2985d1',128,77,-43,24,21),
        ('dcb48f',155,93,-47,19,19),('585491',182,84,-45,23,23),
        ('3382ca',216,105,-31,29,29),('589ed0',259,127,-29,17,16),
        ('495799',146,125,-12,26,18),('4289c8',167,142,-10,15,21),
        ('dc7455',240,141,2,25,19),('9b4950',107,162,4,34,17),
        ('a65f4c',121,169,30,50,24),
    ])
    p.tower('capitol','fad8b7',197,123,26,48,23)
    p.tower('depot','c26953',73,164,28,37,25)
    p.mass('span','efecff',136,210,78,43,14,9)
    for i,(x,y,z) in enumerate([(36,148,5),(39,173,42),(74,205,87),(92,216,101),
                               (124,224,121),(164,164,35),(223,176,65),
                               (266,160,33),(274,143,-7)]):
        p.tower('fir'+str(i),'20605d',x,y,z,24,19)


def buffalo(p):
    p.blocks([
        ('d8bca7',64,111,-32,38,31),('428bc7',94,88,-60,34,25),
        ('b39379',121,131,-40,28,22),('73476a',217,97,-53,37,30),
        ('6590c5',203,127,-19,27,29),('a0b6d8',254,116,-31,27,25),
        ('be835a',99,139,-10,34,23),
    ])
    p.tower('hall','d3ac83',155,28,-11,54,38)
    p.mass('viaduct','638abb',244,149,4,44,6,8,1)
    for i,(x,y,z,tint) in enumerate([(61,161,39,'759ce9'),(110,168,23,'e2bb68'),
                                    (192,165,51,'e6855e')]):
        p.tower('home'+str(i),tint,x,y,z,48,29)
    p.mass('bison','654d46',238,209,72,21,15,9)
    for i,(x,y,z) in enumerate([(39,142,5),(275,164,19),(141,188,58)]):
        p.mass('maple'+str(i),'ccdaef',x,y+20,z,19,20,18)


def phoenix(p):
    p.solar(134,81,-84,45)
    p.mass('butte','d86136',206,113,-58,53,47,29)
    p.blocks([
        ('f2b889',49,148,-26,23,17),('ec936a',62,140,-18,22,18),
        ('597fb4',129,90,-42,26,21),('b67352',141,115,-17,22,18),
        ('708ab8',169,84,-42,18,19),('e3a274',159,131,-9,31,27),
        ('ad7666',231,134,-13,34,22),('7d98b9',261,134,-39,22,15),
        ('f0ae79',262,165,1,20,22),
    ])
    p.tower('campanile','ffd287',80,85,-41,23,24)
    p.tower('dome','ffc48b',199,103,-19,32,26)
    p.tower('adobe','ffb87c',152,136,43,94,54)
    p.tower('porch','d98c60',218,152,22,57,39)
    p.tower('saguaro','449954',98,110,75,42,15)
    p.mass('pool','6cd9ff',216,222,85,46,9,36)


def miami(p):
    p.sky(157,33,-44,61,20)
    p.blocks([
        ('f7e3a6',83,114,-49,21,22), ('83bbf4',99,107,-26,25,23),
        ('7ccdc8',126,98,-32,25,23), ('ffdaa1',164,73,-58,30,26),
        ('91bde5',183,95,-33,26,21), ('ff9aaf',217,78,-44,28,24),
        ('ffc57c',235,107,-15,20,20), ('98afef',75,143,-16,24,17),
    ])
    p.tower('ocean','80e6e2',148,86,9,43,36)
    p.tower('pink','ff8f8a',215,95,7,51,35)
    p.tower('mint','65bed5',109,118,6,37,25)
    for i,(x,y,z,w) in enumerate([(62,114,4,23),(94,82,39,26),(196,144,52,19),
                                 (256,104,17,21),(266,142,-25,15)]):
        p.mass('fronds'+str(i),'459340',x,y,z,w,w*.54,w)
    p.tower('hut','89e1e0',262,172,66,25,18)
    p.mass('parasol','ff7f55',75,189,82,15,7,15)


def nola(p):
    p.tower('cathedral','e4d5af',154,16,-79,70,35)
    p.tower('cottage','e3aa7e',79,59,15,96,69)
    p.tower('veranda','74adb6',192,82,-46,76,53)
    p.mass('liveoak','366958',241,93,3,54,39,47)
    p.mass('tram','bf433b',164,178,62,36,21,18,4)
    p.mass('gaslight','ffd143',230,128,93,10,11,9)


def sanantonio(p):
    p.solar(84,81,-71,15)
    p.blocks([
        ('b68370',113,88,-74,31,20), ('e4976c',129,103,-46,36,22),
        ('c4b196',168,84,-62,27,26), ('ac8876',191,110,-54,23,22),
        ('d1ae83',230,116,-24,42,26), ('d09571',259,141,-21,18,19),
        ('d19380',73,129,-48,37,26),
    ])
    p.tower('needle','e4c399',210,29,-44,8,8)
    p.mass('lookout','d39358',210,51,-44,15,9,16)
    p.tower('alamo','ffe1ad',157,102,4,103,34)
    p.mass('oak','6f982b',77,112,1,38,31,33)
    for i,(x,y,z) in enumerate([(34,129,32),(48,131,68),(57,123,35),
                                (232,93,-4),(257,110,-34)]):
        p.tower('cypress'+str(i),'466d39',x,y,z,15,17)
    p.mass('bridge','dea06c',235,184,16,42,14,12)
    p.mass('barge','ffc343',208,205,70,33,10,9,3)


LAYOUTS = {
    'buffalo': buffalo, 'chicago': chicago, 'denver': denver, 'miami': miami,
    'nola': nola, 'phoenix': phoenix, 'sanantonio': sanantonio, 'seattle': seattle,
}


def make(folder,name):
    card = Island(folder,name)
    LAYOUTS[card.art[2:]](card)
    return card
