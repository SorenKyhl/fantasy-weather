"""Cast Studio cover and proof sheets made from the transparent Metal frames."""
from math import pi, cos, sin
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from review import (BG, LINE, MEDIA, MINT, MUTED, PAPER, PORTRAITS, TABLE,
                    catalog, fonts, header, text)
from catalogue import PRIZES
from parade import NAMES

MOMENTS = ("enter","thumbsUp","pickedBear","stamp","arriveYeti","yourTurn",
           "drop","cheerBig","lineUp","sitOut","fillPulseCold","win")
NAMES_SHORT = ("First launch","Sign in","Pick an avatar","New league","Friend joins","Your turn",
               "City drops","Last pick","Eight cities","Choose seven","First point","Week won")
LARGE = Image.Resampling.LANCZOS


def pose(plate, key, x, y, side, name="key", shadow=False):
    with Image.open(MEDIA/key/(name+".png")) as im:
        art = im.crop(im.getchannel("A").getbbox())
    art.thumbnail((side,side),LARGE)
    corner = (x-art.width//2,y-art.height//2)
    if shadow:
        mask = Image.new("L",plate.size)
        mask.paste(art.getchannel("A"),(corner[0],corner[1]+19))
        plate.paste("#071124",mask=mask.filter(ImageFilter.GaussianBlur(24)))
    plate.paste(art,corner,art)


def cover():
    y,x = np.mgrid[:1068,:1170]
    glow = np.exp(-((x-582)**2+(y-607)**2)/214000)[:,:,None]
    board = Image.fromarray((np.array([9,20,40])+glow*np.array([12,96,102])).astype("uint8"))
    pen = ImageDraw.Draw(board)
    for distance in (425,493,551):
        pen.ellipse((585-distance,610-distance,585+distance,610+distance),outline="#19485D",width=2)
    for x,y,n in [(193,263,14),(297,337,30),(901,525,17),(1010,193,21),
                  (101,665,31),(73,389,7),(961,415,8),(1085,562,38),(210,535,9),(504,220,11)]:
        pen.polygon([(x+int(n*t*cos(i*pi/4)),y+int(n*t*sin(i*pi/4)))
                     for i,t in enumerate([.72,.29,1,.29]*2)],PAPER if n>17 else MINT)
    pose(board,"win",580,500,708,shadow=True)
    pose(board,"happyBear",245,710,415,shadow=True)
    pose(board,"cheerYeti",913,712,420,shadow=True)
    board.save(MEDIA/"poster.png")
    text(pen,(585,85),"FANTASY  SNOWFALL",42,MINT,True,"mm")
    text(pen,(585,976),"Cast studio",106,PAPER,True,"mm")
    board.save(MEDIA/"cover.png")


def moments():
    cues = catalog()
    board = Image.new("RGB",(1170,1737),BG)
    pen = header(board,"Game feel","STUDIO","12 moments")
    for i,(key,title) in enumerate(zip(MOMENTS,NAMES_SHORT,strict=True)):
        x,y = 208+377*(i%3),176+385*(i//3)
        if i%3!=2: pen.line((x+188,y+19,x+188,y+346),LINE,2)
        if i>=3: pen.line((x-159,y-7,x+159,y-7),LINE,2)
        text(pen,(x-158,y+39),f"{i+1:02}",25,MINT,True)
        take = {"stamp":"hit","drop":"hit"}.get(key,"key")
        pose(board,key,x,y+146,226,take)
        text(pen,(x,y+292),title,39,PAPER,True,"mm")
        hit = cues[key]["hit"]
        word = "Every 60 ms" if key=="lineUp" else f"Hit   {round(hit,3):g} s"
        text(pen,(x,y+340),word,28,MUTED,False,"mm")
    board.save(MEDIA/"contact-sheet.png")
    board.resize((390,579),LARGE).save(MEDIA/"phone.png")


def group(name,title,count,cells,columns,width,height):
    canvas = Image.new("RGB",(width*columns,187+height*((len(cells)+columns-1)//columns)),BG)
    pen = header(canvas,title,"STUDIO",count)
    for i,(key,label) in enumerate(cells):
        x = width//2+(i%columns)*width
        y = 174+(i//columns)*height
        icon = Image.open(MEDIA/key/"44pt@3x.png")
        assert icon.size == (132,132)
        canvas.paste(icon,(x-66,y+12),icon)
        size = 28
        while pen.textlength(label,font=fonts(size,True)) > width-10: size -= 1
        text(pen,(x,y+169),label,size,PAPER,True,"mm")
    canvas.save(MEDIA/(name+".png"))


def expressions():
    columns = ("happy","smug","worried","shocked","sad","taunt","cheer")
    board = Image.new("RGB",(1440,1578),BG)
    pen = header(board,"Portraits","STUDIO","44 pt   /   3×")
    for i,key in enumerate(columns):
        x = 286+164*i
        text(pen,(x,218),key.title(),30,MINT,True,"mm")
        for j,actor in enumerate(PORTRAITS):
            y = 328+163*j
            if not i:
                text(pen,(42,y),actor,33,PAPER,True)
                pen.line((42,y+81,1389,y+81),LINE,2)
            art = Image.open(MEDIA/(key+actor)/"44pt@3x.png")
            board.paste(art,(x-66,y-66),art)
    board.save(MEDIA/"portraits.png")


def main():
    cover()
    moments()
    expressions()
    group("cities/contact-sheet","72 city toys","Landing   /   44 pt   /   3×",
          [("cities/"+m,TABLE[m][0]) for m in NAMES],8,208,207)
    captions = ("Week won","Season title","Biggest snow","Biggest upset","Perfect lineup","Invite ticket")
    group("collection","Collections","44 pt   /   3×",list(zip(PRIZES,captions,strict=True)),6,248,218)


if __name__=="__main__":
    main()
