"""Silhouettes for the eight approved character busts.

Width, eyes, and accessory landmarks are sampled on the original plates.
The estimates for the circular sections and rear surfaces come from the
round vinyl style direction and are independent of the front photograph.
"""
import numpy as np
from plate import Plate

SOURCES = {
    "bearAvatar": ("a_bear","Polar bear"),
    "boltAvatar": ("a_bolt","Storm cloud"),
    "cactusAvatar": ("a_cactus","Desert cactus"),
    "dropAvatar": ("a_drop","Raindrop"),
    "penguinAvatar": ("a_penguin","Penguin"),
    "snowmanAvatar": ("a_snowman","Snowman"),
    "sunAvatar": ("a_sun","Sun"),
    "yetiAvatar": ("a_yeti","Yeti"),
}

WHITE = '#fbfaff'
NAVY = '#25284d'
INK = '#231e2a'
ROSE = '#ff8786'
TEAL = '#00a3ba'
BLUE = '#63c3ff'
GOLD = '#ffb817'
ICE = '#c0eaff'
GREEN = '#92c841'


def eyes(c,points,z,tint=INK):
    dark = np.maximum.reduce([c.r,c.g,c.b]) < 78
    for k,(x,y) in enumerate(points):
        p = c.bounds_at(dark,x,y,20,23)
        c.part('eye'+str(k),tint,*p,z,7)


def bear(c):
    c.part('head',WHITE,155,139,105,91,0,91)
    c.part('chin',WHITE,155,181,100,51,6,82)
    c.part('bridge',TEAL,155,88,109,65,-12,19)
    c.pair('ear',WHITE,87,84,40,39,-9,22)
    c.pair('inner',ROSE,87,86,21,21,10,7)
    c.pair('pad',TEAL,112,150,35,55,1,58)
    c.part('muzzle',WHITE,155,163,49,37,85,21)
    c.part('nose',INK,155,149,23,14,108,11)
    eyes(c,[(106,134),(203,134)],83)
    c.pair('blush',ROSE,70,165,19,15,76,3)
    c.part('scarf',TEAL,155,248,111,35,0,111,25)
    c.part('tail',TEAL,218,269,37,42,110,14,12)


def bolt(c):
    c.part('head',NAVY,149,180,103,81,0,87)
    for i,p in enumerate([(149,119,85,69,-4,79),(62,191,55,48,-21,54),
                          (249,163,47,47,-24,55),(91,146,56,50,23,59),
                          (198,138,54,55,26,63),(98,207,62,44,19,64),
                          (229,198,73,50,14,63)]):
        c.part('lobe'+str(i),NAVY,*p)
    c.pair('white',WHITE,47,163,26,24,83,6)
    # The dark irises are connected to the brows in this drawing.
    c.part('eye0',INK,114,164,12,17,92,4)
    c.part('eye1',INK,193,162,13,18,92,4)
    c.part('grin',WHITE,160,202,39,14,92,4)
    c.part('strike',GOLD,171,51,42,45,66,17)
    contour = [(127,64),(143,27),(201,3),(184,40),(218,43),(157,100),(165,62)]
    c.notes['bolt'] = [((x-171)/42,(51-y)/45) for x,y in contour]
    c.pair('arm',NAVY,100,286,48,32,-3,41)


def cactus(c):
    x,w = c.width_at(172)
    c.part('head',GREEN,x,159,w*.964,109,0,102)
    c.part('jaw',GREEN,x,194,w*.87,75,1,92)
    eyes(c,[(101,169),(205,167)],91,'#50241d')
    c.pair('blush',ROSE,74,196,16,13,76,4)
    for k in range(5):
        a = 2*np.pi*k/5
        c.part('petal'+str(k),ROSE,98+29*np.cos(a),50+27*np.sin(a),24,19,
               58+8*np.sin(a),15)
    c.part('pollen',GOLD,98,50,17,13,76,14)
    c.part('sweat',BLUE,236,129,11,22,68,8)
    for k in range(9):
        a = -2.29+.58*k
        c.part('thorn'+str(k),GOLD,152+118*np.sin(a),160-109*np.cos(a),
               9,9,7,10)


def drop(c):
    c.part('head',WHITE,137,188,101,73,0,84)
    c.part('peak',WHITE,122,142,65,72,0,61)
    c.part('curl',WHITE,105,83,17,29,0,24)
    eyes(c,[(93,191),(183,176)],78)
    c.part('blush0',ROSE,78,216,17,11,68,5)
    c.part('blush1',ROSE,194,198,15,12,69,5)
    c.part('grin',ROSE,142,207,20,16,84,5)
    c.part('shaft',INK,224,156,6,94,74,6)
    c.part('canopy',GOLD,212,84,94,48,66,94)
    c.part('ferrule',GOLD,231,34,10,10,56,11)
    c.part('handle',GOLD,198,251,26,25,81,13)
    c.part('hand',WHITE,221,253,25,34,98,21)


def penguin(c):
    x,w = c.width_at(172)
    c.part('head',NAVY,x,146,w*.95,102,0,104)
    c.part('chin',NAVY,x,183,w,61,4,91)
    c.pair('mask',WHITE,54,151,46,63,67,30)
    c.part('belly',WHITE,155,186,99,34,86,16)
    eyes(c,[(102,138),(208,138)],98)
    c.pair('blush',ROSE,82,162,17,14,84,6)
    c.part('beak',GOLD,155,161,34,24,111,24)
    c.part('strap',GOLD,155,218,135,36,0,124,22)
    c.part('tail',GOLD,238,254,38,53,102,19,14)
    c.pair('arm',NAVY,131,267,37,48,0,48)
    c.part('curl',NAVY,154,37,34,29,-18,15)


def snowman(c):
    x,w = c.width_at(125)
    c.part('head',WHITE,x+1,132,w,112,0,104)
    c.part('cheeks',WHITE,155,154,115,90,5,102)
    # Recover the fabric's actual boundaries along the crown.
    mask = (c.r<70)&(c.g>70)&(c.b>68)
    x,y,w,h = c.bounds_at(mask,155,75,126,42)
    c.part('band',TEAL,x,y-12,w,18,0,107)
    eyes(c,[(102,118),(205,116)],102)
    c.part('carrot','#ff7417',165,143,32,20,123,27)
    c.part('grin',WHITE,155,182,60,18,103,5)
    c.part('coal0',INK,156,263,17,16,95,12)
    c.part('coal1',INK,156,304,18,17,112,13)


def sun(c):
    c.part('head',GOLD,155,159,109,104,0,102)
    for i in range(14):
        a = 2*np.pi*i/14
        c.part('ray'+str(i),'#ff9310',155+119*np.sin(a),157-119*np.cos(a),24,27,-4,20)
    c.part('beam',INK,155,124,99,10,89,9,7)
    c.pair('lens',INK,53,140,47,34,99,12)
    c.part('smirk',INK,164,183,30,6,105,4)


def yeti(c):
    c.part('head',WHITE,155,152,121,124,0,112)
    c.pair('ear',BLUE,111,146,22,26,2,21)
    c.part('skin',BLUE,155,163,90,87,47,82)
    c.part('chin',BLUE,155,187,96,71,55,71)
    c.pair('white',WHITE,41,143,25,20,122,9)
    eyes(c,[(115,147),(193,144)],135)
    c.part('nose','#1581e4',155,162,26,13,134,14)
    c.part('lip',INK,155,194,68,28,134,7)
    c.part('tooth',WHITE,155,188,49,8,143,6)
    c.part('tongue',ROSE,155,213,35,11,143,5)
    for i in range(23):
        a = 2*np.pi*(i+.5)/23
        c.part('fur'+str(i),WHITE,155+104*np.sin(a),160-110*np.cos(a),
               19,25,69+3*np.cos(a),24)
    c.part('crest',WHITE,159,47,24,39,0,32)


def make(folder,name):
    art,title = SOURCES[name]
    c = Plate(folder,name,art,title)
    x,w = c.width_at(302)
    c.part('bust',NAVY if name=='boltAvatar' else GREEN if name=='cactusAvatar' else
           GOLD if name=='sunAvatar' else WHITE,x,277,w,34,0,.78*w,27)
    {"a_bear":bear,"a_bolt":bolt,"a_cactus":cactus,"a_drop":drop,"a_penguin":penguin,
     "a_snowman":snowman,"a_sun":sun,"a_yeti":yeti}[art](c)
    return c
