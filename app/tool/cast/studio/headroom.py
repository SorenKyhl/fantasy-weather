"""A conservative title clearance test using the 7cedf90 stands.

Actual skinned positions and Metal depth coverage. The labels model
Headline's unscaled line boxes with Nunito. They are an illustration,
not a Flutter screenshot or an assumption about the user's text size.
"""
import json
from math import floor
from PIL import Image, ImageDraw, ImageFont, ImageChops

from catalogue import APP
from review import BG, LINE, MINT, MUTED, PAPER, TABLE, header, text, point_sizes
from stage_fit import DARK, DEST, LARGE, ALERT, poses, film_crop, read, stand

# Worst upward ratio among 120 Hz poses, padded by at least .03.
PROFILES = {"stamp": (1.72,2), "drop": (2.68,1), "arrive": (1.34,2)}
NUNITO = APP/"assets/fonts/Nunito.ttf"


def clearance(view,kind,lines):
    h = view["height"]
    linebox = 42*lines
    foot = view["foot"][1]
    old = (h-linebox)*.27
    new = min(old,foot-PROFILES[kind][0]*view["anchorHeight"]-8-linebox)
    limit = foot-view["limits"][1]
    return [round(value,2) for value in (old,new,limit-old-linebox,limit-new-linebox)]


def title(words,w):
    font = ImageFont.truetype(str(NUNITO),120)
    font.set_variation_by_axes([900])
    mask = Image.new("L",(3*w,3*42*len(words)),0)
    for i,line in enumerate(words):
        advances = [font.getlength(c)-2.4 for c in line]
        x = (w*3-sum(advances))/2
        line_image = Image.new("L",(w*3,126),0)
        d = ImageDraw.Draw(line_image)
        for c,step in zip(line,advances,strict=True):
            d.text((x,105),c,font=font,fill=255,anchor="ls")
            x+=step
        line_image = line_image.transform(line_image.size,Image.Transform.AFFINE,
                             (1,.18,-12,0,1,0),Image.Resampling.BICUBIC)
        mask.paste(line_image,(0,126*i))
    return mask


def sketch(rows):
    board = Image.new("RGB",(1660,1600),BG)
    d = header(board,"Headline clearance","DRAFT","Stamp   /   300 ms")
    for x,word in ((458,"Current position"),(1200,"With a title limit")):
        text(d,(x,211),word,37,MINT if x>500 else PAPER,True,"mm")
    results = []
    for i,w in enumerate((375,390,440)):
        v = stand(rows,"stamp",w,1)
        now,limit,gap,newgap = clearance(v,"stamp",2)
        assert v["peaks"][1]==180
        pic, = poses("stamp","mascot",v,[.3],3000)
        y = 252+407*i
        first = floor(limit)-12
        drawn = []
        for j,(top,x) in enumerate(((now,458),(limit,1200))):
            factor = 1.25
            art = film_crop(pic,v,first,254)
            panel = Image.new("RGB",art.size,DARK)
            panel.paste(art,(0,0),art)
            letters = title(("PEAKS","IS OPEN."),w)
            tile = Image.new("RGB",letters.size,PAPER)
            ImageDraw.Draw(tile).rectangle((0,126,w*3,252),fill=MINT)
            offset = round((top-first)*3)
            covered = art.getchannel("A").crop((0,offset,3*w,offset+252))
            shared = ImageChops.multiply(letters,covered)
            ink = round(sum(n*level/255 for level,n in enumerate(shared.histogram()))/9,2)
            drawn.append(ink)
            panel.paste(tile,(0,offset),letters)
            panel = panel.resize((round(w*factor),round(254*factor)),LARGE)
            board.paste(panel,(x-panel.width//2,y))
            clearance_pt = (gap,newgap)[j]
            note = "inside" if clearance_pt<0 else "clear"
            col = ALERT if clearance_pt<0 else MINT
            text(d,(x,y+354),f"{w} × {v['height']}   /   {abs(clearance_pt):.1f} pt {note}",31,col,True,"mm")
        assert drawn[1]==0 and (w>390 or drawn[0]>0)
        results.append(dict(width=w,coveragePt2=drawn))
        d.line((50,y+391,1610,y+391),LINE,2)
    text(d,(830,1498),"Independent Metal render   •   Illustrative Nunito text at 40 / 42 pt",29,PAPER,True,"mm")
    text(d,(830,1550),"Measurements use the full line box. Flutter typesetting and the final title may differ.",26,MUTED,False,"mm")
    board.save(DEST/"headroom.png")
    return results


def main():
    rows = read()
    pictures = sketch(rows)
    by_size = {}
    for (cue,stem),item in rows.items():
        if cue=="lineUp": continue
        # The second of each pair is the shipped responsive placement.
        group = "avatar" if stem.endswith("Avatar") else "city" if stem in TABLE else "mascot"
        for view in item["views"][1::2]:
            w,h = view["width"],view["height"]
            table = by_size.setdefault((w,h),{})
            table.setdefault(cue,[]).append((stem,view))
            assert view["anchorHeight"] in point_sizes(group,cue), (cue,w,h)
    summary = []
    for (w,h),table in by_size.items():
        def edge(names,right=False):
            axis = 2 if right else 0
            points = [v["foot"][0]+(1 if right else -1)*v["limits"][axis]
                      for key in names for _,v in table[key]]
            return max(points) if right else min(points)
        answers = ["pickSmall","pickGood","pickGreat"]
        gap = edge(["drop"])-edge(answers,True)
        swap = edge(["backIn"])-edge(["sitOut"],True)
        margin = min(edge(answers+["sitOut"]),w-edge(["drop","backIn"],True))
        assert min(gap,swap,margin)>=10, (w,h)
        cases = {}
        for key,(ratio,count) in PROFILES.items():
            all_rows = [(stem,v) for name,views in table.items() if name.startswith(key)
                        for stem,v in views]
            who,v = max(all_rows,key=lambda pair:pair[1]["limits"][1])
            scale = v["limits"][1]/v["anchorHeight"]
            assert scale<ratio
            current,proposed,before,after = clearance(v,key,count)
            assert after>=8
            cases[key] = dict(stem=who,height=v["anchorHeight"],ratio=round(scale,5),
                              currentTop=current,suggestedTop=proposed,before=before,after=after,
                              peak=v["peaks"][1])
        summary.append(dict(width=w,height=h,horizontalGap=round(gap,2),swapGap=round(swap,2),
                            edge=round(margin,2),titles=cases))
    assert len(summary)==9
    report = dict(placement="7cedf90",pictures=pictures,cases=summary)
    (DEST/"headroom.json").write_text(json.dumps(report,indent=2)+"\n")
    guide = ["## Room for the title","",
             "[Stamp comparison](headroom.png) · [Measured positions](headroom.json)","",
             "The card positions are from 7cedf90. The title is an illustration in the app’s Nunito. "
             "The 27 / 73 column divides space left after the unscaled 42 pt lines. The table uses "
             "two lines for a league or friend and one for a city. Negative clearance means the actor "
             "enters the vertical range of a line box. Horizontal position, the glyph shapes and wrapping "
             "determine whether actual letters touch. The illustration shows the stamp at local tick 180.","",
             "| View | Gap between pick actors | Swap gap | Stamp | Drop | Friend | Stamp with limit |",
             "|---|---:|---:|---:|---:|---:|---:|"]
    for row in summary:
        s,t,f = (row["titles"][key] for key in PROFILES)
        guide.append(f'| {row["width"]} × {row["height"]} | {row["horizontalGap"]:.1f} | {row["swapGap"]:.1f} | '
                     f'{s["before"]:.1f} | {t["before"]:.1f} | {f["before"]:.1f} | {s["after"]:.1f} |')
    guide += ["","Suggested limit in points. Keep the current headline position if its bottom is above "
              "foot y − height × reach − 8. Otherwise use that limit. Use 1.72 for the stamp, 2.68 for "
              "the falling toy or 1.34 for an arrival. Measure actual text height after wrapping. Respect "
              "the safe top. If the title cannot fit, lower the actor or fit the type to its window. "
              "Check large type and the real Flutter layout separately.",""]
    index = DEST/"index.md"
    index.write_text(index.read_text().split("## Room for the title")[0].rstrip()+"\n\n"+"\n".join(guide))


if __name__=="__main__":
    main()
