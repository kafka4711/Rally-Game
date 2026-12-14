"""Zeichnet Halme, Samenstände und verzweigte Beifußbüsche in einen Freistellungsatlas."""
from pathlib import Path
import math
import random

from PIL import Image, ImageDraw

SIZE = 384
rng = random.Random(35191)
OUT = Path(__file__).resolve().parents[2] / "godot/landscape/bewuchs.png"


def tint(rgb, change):
    return tuple(max(0,min(255,round(value+change))) for value in rgb)


def grass(draw, green):
    for i in range(260):
        layer = i/260
        root = (rng.gauss(0.5,0.055)*SIZE, SIZE*(0.93+rng.uniform(-0.02,0.04)))
        angle = rng.uniform(-1,1)
        height = rng.uniform(0.18,0.81)*(1-0.31*abs(angle))*SIZE
        width = rng.uniform(0.8,2.1)*(1.45 if green else 1)
        lean = (angle*0.49+rng.uniform(-0.04,0.04))*SIZE
        fall = abs(angle)*rng.uniform(0.32,0.92)
        tone = rng.uniform(-26,22)+layer*15
        rgb = (132,141,87) if green else (164,144,99)
        points = []
        for j in range(11):
            t = j/10
            px = root[0]+lean*t**1.45
            py = root[1]-height*t*(1-fall*t)
            points.append((px,py))
        for j,(a,b) in enumerate(zip(points,points[1:])):
            t = j/10
            w = width*(1.1-t*0.79)
            shade = tone-42*(1-t)**2
            draw.polygon([(a[0]-w,a[1]),(a[0]+w,a[1]),(b[0]+w*0.65,b[1]),(b[0]-w*0.65,b[1])],
                         fill=tint(rgb,shade))
        if not green and i%7 == 0:
            end_x,end_y = points[-1]
            for j in range(8):
                py = end_y-j*1.6
                px = end_x+j*angle*1.1
                side = -1 if j%2 else 1
                draw.line([(px,py),(px+side*2.7+angle*3.1,py-5.8)],fill=tint((184,165,116),tone),width=1)
    return draw


def sage(draw):
    for i in range(38):
        x,y = rng.gauss(0.5,0.035)*SIZE, 0.97*SIZE
        angle = rng.uniform(-1.3,1.3)
        length = rng.uniform(45,76)
        branch(draw,x,y,angle,length,3)


def branch(draw,x,y,angle,length,depth):
    end_x = x+math.sin(angle)*length
    end_y = y-math.cos(angle)*length
    draw.line([(x,y),(end_x,end_y)],fill=tint((103,94,75),rng.uniform(-13,15)),width=depth+1)
    if depth:
        for sign in (-1,1):
            t = rng.uniform(0.52,0.96)
            branch(draw,x+(end_x-x)*t,y+(end_y-y)*t,angle*0.74+sign*rng.uniform(0.26,0.83),length*rng.uniform(0.48,0.78),depth-1)
    if depth < 2:
        for i in range(9):
            t = rng.random()
            ax = x+(end_x-x)*t
            ay = y+(end_y-y)*t
            a = angle+rng.uniform(-1.3,1.3)
            span = rng.uniform(3.0,9.0)
            dx,dy = math.sin(a)*span,-math.cos(a)*span
            w = rng.uniform(0.18,0.31)
            draw.polygon([(ax,ay),(ax+dx*0.55-dy*w,ay+dy*0.55+dx*w),(ax+dx,ay+dy),
                          (ax+dx*0.60+dy*w,ay+dy*0.60-dx*w)],
                         fill=tint((125,139,112),rng.uniform(-34,29)))


if __name__ == "__main__":
    atlas = Image.new("RGBA",(SIZE*3,SIZE))
    for index in range(3):
        tile = Image.new("RGBA",(SIZE,SIZE))
        painter = ImageDraw.Draw(tile)
        if index == 2:
            sage(painter)
        else:
            grass(painter,index == 1)
        # Die äußeren Pixel bleiben durchsichtig, damit die Mipmaps keinen Nachbarn einblenden.
        bounds = tile.getbbox()
        cut = tile.crop(bounds)
        cut = cut.resize((SIZE-12,SIZE-8),Image.Resampling.LANCZOS)
        atlas.paste(cut,(index*SIZE+6,4))
    atlas.save(OUT,optimize=True)
