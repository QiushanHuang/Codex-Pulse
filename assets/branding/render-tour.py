"""Render the README tour from original vector shapes and fictional data.

On macOS with Pillow 12, run python3 render-tour.py OUTPUT_DIRECTORY.
Use --proof to export just the four keyframes. No live Pulse data or screen captures.
"""
import argparse
from functools import lru_cache
from math import cos, sin, pi, exp
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageColor

W, H, S = 1540, 280, 2
HOLD, WIPE, MS = 66, 18, 40
TAU = pi * 2
SCENES = [
    ("Tasks", "任务状态", "#08192C", "#16737D", "#58E8C1", "#67DBE2"),
    ("Quota", "额度趋势", "#FFEAC8", "#F7A778", "#853F2F", "#FFF6D6"),
    ("Desktop", "多屏便签", "#091B3A", "#427BB6", "#90CAFF", "#77FFF2"),
    ("Lighting", "键盘联动", "#141A32", "#6C479B", "#A9B9FF", "#FF89BB"),
]
WHITE, MINT, VIOLET, AMBER = "#F7FBFF", "#69F0C8", "#C4ACFF", "#FFD08A"
FONTS = Path('/System/Library/Fonts')


def find_pingfang():
    candidates = [FONTS / 'PingFang.ttc']
    candidates.extend(Path('/System/Library/AssetsV2').glob('com_apple_MobileAsset_Font*/*.asset/AssetData/PingFang.ttc'))
    for path in candidates:
        if not path.exists():
            continue
        for index in range(40):
            try:
                if ImageFont.truetype(str(path), 20, index=index).getname() == ('PingFang SC', 'Semibold'):
                    return str(path), index
            except OSError:
                break
    raise RuntimeError('The system PingFang SC font is required for the Chinese titles.')


FACES = {'zh': find_pingfang(), 'title': (FONTS / 'Avenir Next.ttc', 0),
         'text': (FONTS / 'Avenir Next.ttc', 2), 'body': (FONTS / 'Avenir Next.ttc', 5),
         'number': (FONTS / 'HelveticaNeue.ttc', 1)}


@lru_cache(None)
def font(size, face):
    path, index = FACES[face]
    return ImageFont.truetype(str(path), int(size*S), index=index)


def smooth(x):
    x = min(1, max(0, x))
    return x*x*(3-2*x)


def rgb(color):
    return ImageColor.getrgb(color) if isinstance(color, str) else color


def mix(a, b, f):
    return tuple(round(x + (y-x)*f) for x, y in zip(rgb(a), rgb(b)))


def px(*values):
    return tuple(round(n*S) for n in values)


def gradient(size, a, b):
    strip = Image.new('RGB', (size[0], 1))
    strip.putdata([mix(a, b, x/(size[0]-1)) for x in range(size[0])])
    return strip.resize(size)


class Canvas:
    def __init__(self, image):
        self.image = image
        self.draw = ImageDraw.Draw(image, 'RGBA')

    def text(self, x, y, string, size, ink=WHITE, face='text', align='lm'):
        self.draw.text(px(x, y), string, font=font(size, face), fill=ink, anchor=align)

    def rect(self, x, y, w, h, r, fill, edge=None, weight=1):
        self.draw.rounded_rectangle(px(x, y, x+w, y+h), r*S, fill=fill, outline=edge, width=round(weight*S))

    def circle(self, x, y, r, fill, edge=None, weight=1):
        self.draw.ellipse(px(x-r, y-r, x+r, y+r), fill=fill, outline=edge, width=round(weight*S))

    def path(self, pts, color, width=2):
        self.draw.line([px(*p) for p in pts], fill=color, width=round(width*S), joint='curve')
        for x, y in (pts[0], pts[-1]):
            self.circle(x, y, width/2, color)

    def ring(self, x, y, r, f, ink, width=9, track=(245, 255, 255, 35)):
        self.circle(x, y, r, None, track, width)
        if f <= 0:
            return
        self.draw.arc(px(x-r, y-r, x+r, y+r), -90, -90+360*f, fill=ink, width=round(width*S))
        for a in (0, f*TAU):
            self.circle(x+(r-width/2)*sin(a), y-(r-width/2)*cos(a), width/2, ink)

    def pulse(self, x, y, w, ink, stroke, amp=1):
        pts = [(-.5, 0), (-.31, 0), (-.2, -.24), (-.035, .23), (.125, -.36), (.25, 0), (.5, 0)]
        self.path([(x+dx*w, y+dy*w*amp) for dx, dy in pts], ink, stroke)


@lru_cache(4)
def background(scene):
    title, zh, base, sky, accent, glow = SCENES[scene]
    day = scene == 1
    ink = "#4F281F" if day else WHITE
    img = gradient((W*S,H*S), base, sky)
    c = Canvas(img)
    rng = Random(215)
    # The four horizons have a common silhouette but different wave phases.
    for i in range(90):
        x, y = rng.uniform(340,W), rng.uniform(0,H*0.83)
        r = rng.choice([0.6,0.9,1.2,1.6])
        c.circle(x, y, r, (*rgb(WHITE), rng.randint(55,160)))
    for radius, alpha in [(97,10), (72,20), (49,33), (32,235)]:
        c.circle(1334, 47, radius, (*mix(glow, WHITE, .27), alpha))
    for j in range(4):
        pts = [(x, 238 + j*21 - 103*x/W + 28*sin(x/133+scene+j*.75) +
                30*cos(x/238+j*.55) + 13*sin(x/67+j*1.7)) for x in range(0,W+3,3)]
        tone = [mix(sky,glow,.33), mix(sky,base,.28), mix(sky,base,.59), mix(base,"#0B1224",.3)][j]
        if day:
            tone = ["#FFCB92","#E69066","#BA6155","#854457"][j]
        c.draw.polygon([px(*p) for p in pts]+[px(W,H),px(0,H)],fill=tone)
        c.path(pts,(*rgb(accent),75),1.0)
    # Keep a solid reading area for both languages on narrow GitHub renderings.
    fade = Image.linear_gradient('L').rotate(90).resize((498*S,H*S))
    fade = fade.point(lambda v: round(255*(1-smooth((v-98)/157))))
    img.paste(Image.new('RGB', fade.size, base), (0,0), fade)
    c = Canvas(img)
    c.pulse(72,49,34,accent,3.6)
    c.text(105,49,'CODEX PULSE',17.5,mix(accent,ink,.62),'title')
    c.text(52,109,title,54,ink,'title')
    c.text(55,165,zh,29,mix(accent,ink,.55),'zh')
    for i in range(4):
        c.rect(56+49*i,219,38,6,3,(*rgb(ink),65))
    c.path([(326,58),(326,224)],(*rgb(ink),100),1.4)
    # A single glass rail anchors all four displays.
    shadow = Image.new('L',img.size,0)
    ImageDraw.Draw(shadow).rounded_rectangle(px(380,64,1491,250),radius=42*S,fill=85)
    img.paste((3,5,18),mask=shadow.filter(ImageFilter.GaussianBlur(12*S)))
    mask = Image.new('L',img.size,0)
    ImageDraw.Draw(mask).rounded_rectangle(px(376,46,1488,234),radius=40*S,fill=229)
    rail = ('#FFFFFF', '#FFFBED') if day else (mix(base, '#0F1F2A',.55), mix(sky,'#071222',.82))
    img.paste(gradient(img.size, *rail),mask=mask)
    c.rect(376,46,1112,188,40,None,(230,252,255,105),1.6)
    c.path([(438,48),(1422,48)],(255,255,255,29),1)
    return img


def tasks(c, t):
    for sep in (744,1112):
        c.path([(sep,89),(sep,191)],(224,247,255,52),1.5)
    done = smooth((t-.45)/.18)
    wave = .5+.5*cos(2*TAU*t)
    for i,(x,ink,label) in enumerate([(480,AMBER,'Needs input'),(848,MINT,'Running'),(1216,'#9CC8FF','Turn ended')]):
        c.circle(x,139,52,(*rgb(ink),22),(*rgb(ink),54),1)
        if i == 0:
            c.rect(x-24,119,49,34,10,None,ink,4)
            c.path([(x-10,152),(x-12,163),(x+1,153)], ink,3.6)
            for j in range(3):
                c.circle(x-11+11*j,136,2.8+1.4*sin(TAU*t*2-j*1.5),ink)
        elif i == 1:
            c.pulse(x,142,57,ink,5,.70+wave*.45)
        else:
            c.ring(x,139,26,1,ink,4)
            c.path([(x-12,139),(x-3,148),(x+13,130)],ink,4.3)
            if 0 < done < 1:
                c.circle(x,139,29+16*done,None,(*rgb(ink),int((1-done)*165)),2)
        if i == 0:
            c.text(x+80,118,'2',61,WHITE,'number')
        else:
            a,b = ('7','6') if i==1 else ('14','15')
            digits = Image.new('L', px(142,72))
            glyphs = ImageDraw.Draw(digits)
            for j,number in enumerate([a,b]):
                glyphs.text(px(0,36+78*(j-done)),number,font=font(61,'number'),fill=255,anchor='lm')
            c.image.paste(WHITE,px(x+80,82,x+222,154),digits)
        c.text(x+81,175,label,26,mix(ink,WHITE,.58))


def quota(c, t):
    mint, violet = '#007C66', '#7741AF'
    p = smooth(t/.60)
    for i,(xc,ink,percent,label) in enumerate([(503,mint,76.3,'5 hours'),(823,violet,62,'Weekly')]):
        c.ring(xc,140,62,(percent/100)*(.79+.21*p),ink,10,(*rgb(ink),33))
        c.text(xc,141,('76.3%' if not i else '62%'),28 if not i else 32,ink,'number','mm')
        c.text(xc+83,124,label,30,'#392434','title')
        c.text(xc+84,163,'remaining',21,mix(ink,'#392434',.42),'body')
    c.path([(1056,89),(1056,191)],(63,29,13,54),1.5)
    c.text(1104,93,'Last hour',22,'#4B3747')
    c.text(1438,93,'70% to 62%',23,mint,'number','rm')
    for y in (127,159,191):
        for x in range(1105,1433,13):
            c.path([(x,y),(x+4,y)],(49,24,26,56),1)
    levels=[0,0,0,1,1,1,1.25,1.25,2,2,2,2,3,3,3,3.4,4.4,4.4,4.55,5.35,5.35,5.9,5.9,6.5,6.5,7.3,7.3,8]
    pts=[(1106+325*i/(len(levels)-1),119+v*8.3) for i,v in enumerate(levels)]
    c.draw.polygon([px(*p) for p in pts]+[px(1431,200),px(1106,200)],fill=(*rgb(mint),19))
    c.path(pts,(*rgb(mint),95),3)
    u=smooth(t/.94)*(len(pts)-1)
    index=min(len(pts)-2,int(u))
    a,b=pts[index:index+2]
    dot=(a[0]+(u-index)*(b[0]-a[0]), a[1]+(u-index)*(b[1]-a[1]))
    c.path(pts[:index+1]+[dot],mint,4)
    c.circle(*dot,12,(*rgb(mint),44))
    c.circle(*dot,5,mint)


def desktop(c, t):
    # A click on the right-hand menu bar brings the same ring to that display.
    light, dark = '#ACDCFF', '#0D223E'
    for x in (426,697):
        c.rect(x+112,185,26,23,4,(*rgb(light),130))
        c.rect(x+73,205,104,6,3,light)
        c.rect(x,73,250,120,13,'#0B1529',light,3)
        c.rect(x+7,80,236,106,7,'#1B4262' if x==426 else '#305D8D')
        c.rect(x+7,80,236,15,6,(*rgb(light),44))
        for k in range(3):
            c.circle(x+18+k*9,87,2,light)
        c.pulse(x+207,88,18,MINT,2)
        c.rect(x+224,85,11,5,1.8,light)
        for j in range(3):
            c.rect(x+25,114+17*j,72-12*j,6,3,(*rgb(light),65))
    q=smooth((t-.31)/.32)
    cx,cy=600+271*q,139-29*sin(pi*q)
    c.circle(cx,cy,35,dark)
    c.ring(cx,cy,31,.62,MINT,5)
    c.text(cx,cy+1,'62',22,WHITE,'title','mm')
    u=smooth((t-.22)/.20)
    if 0 < u < 1:
        c.circle(904,90,5+24*u,None,(*rgb(WHITE),round(245*(1-u))),3)
    d=smooth(t/.29)-smooth((t-.67)/.33)*.32
    x,y=828+76*d,157-68*d
    points=[(x,y),(x+3,y+33),(x+11,y+24),(x+18,y+37),(x+24,y+34),(x+17,y+21),(x+29,y+20)]
    c.draw.polygon([px(*p) for p in points],fill=WHITE)
    c.path(points+[points[0]],dark,1.4)
    c.path([(1001,89),(1001,191)],(224,247,255,52),1.5)
    c.text(1054,99,'Sticky ring',30,WHITE,'title')
    c.text(1054,146,'+ Sidebar',27,light)
    for j in range(3):
        c.rect(1055+36*j,185,26,5,2.5,MINT if j<2 else (230,255,255,64))
    c.ring(1320,141,54,.62,MINT,7)
    c.ring(1320,141,40,.763,VIOLET,3)
    c.text(1320,141,'62%',25,WHITE,'number','mm')
    c.rect(1405,67,54,146,24,'#112842',(160,221,255,105),1.3)
    for i,(v,color) in enumerate([(.76,MINT),(.62,VIOLET)]):
        cy=99+47*i
        c.ring(1432,cy,18,v*(.4+.6*q),color,4)
        c.circle(1432,cy,4,color)
    c.rect(1420,181,24,5,2.5,light)
    c.rect(1424,192,16,4,2,(*rgb(light),136))


def lighting(c, t):
    # Function keys measure quota. Separate keypad lights track active turns.
    c.rect(425,85,76,109,19,(229,236,255,15),(228,240,255,26),1.6)
    c.pulse(463,128,46,WHITE,4.4)
    c.path([(463+14*cos(pi*i/40),140+14*sin(pi*i/40)) for i in range(41)],MINT,3.2)
    for index in range(10):
        x=529+69*index+(12 if index>=4 else 0)+(12 if index>=8 else 0)
        phase=.5+.5*cos(TAU*(index*.095-t))
        active = index < 6
        key=mix('#288F89',MINT,.58+phase*.42) if active else '#526078'
        c.rect(x,79,59,53,10,(*rgb(key),63),key,2)
        c.text(x+30,106,'F'+str(index+1),20,MINT if active else '#AFBDD6','title','mm')
        p=exp(-((index-12*t+1.5)/2.5)**2)
        ink=mix('#443B62','#D493FF',p)
        c.rect(x,144,59,53,10,(*rgb(ink),125),mix('#606883',VIOLET,p),1.5)
        c.text(x+30,170,str((index+1)%10),21,mix('#ABB6CD',WHITE,p),'text','mm')
    c.path([(1267,82),(1267,198)],(224,247,255,64),1.5)
    for index in range(9):
        x, y=1306+(index%3)*49,164-(index//3)*43
        level = .4+.6*(.5+.5*cos(2*TAU*t-index*.6)) if index<6 else .0
        accent=mix('#667296','#E4B8FF',level)
        c.rect(x,y,40,35,7,(*rgb(accent),int(12+70*level)),accent,1.7)
        c.text(x+20,y+18,str(index+1),18,WHITE if level else '#93A3C6','text','mm')


def frame(scene, t):
    c = Canvas(background(scene).copy())
    (tasks,quota,desktop,lighting)[scene](c,t)
    c.rect(56+49*scene,219,38,6,3,'#BC8260' if scene==1 else WHITE)
    c.rect(56+49*scene,219,5+33*t,6,3,SCENES[scene][4])
    return c.image.resize((W,H),Image.Resampling.LANCZOS)


def transition(a, b, t):
    # Feathered diagonal light sweep. Both endpoints meet the held frames exactly.
    x=round(-210+(W+420)*smooth(t))
    mask = Image.new('L',(W+440,H))
    x += 220
    d=ImageDraw.Draw(mask)
    d.polygon(((0,0),(x+47,0),(x-47,H),(0,H)),fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(27)).crop((220,0,W+220,H))
    lit = Image.composite(b,a,mask)
    flash = mask.point(lambda v: round(23*sin(v/255*pi)))
    lit.paste((195,245,255),mask=flash)
    return lit


def render(folder, proof):
    folder.mkdir(parents=True,exist_ok=True)
    if proof:
        for i in range(4):
            frame(i,.76).save(folder/f'proof-{i}.png')
        return
    frame(0,.76).save(folder/'pulse-tour.png',optimize=True)
    def sequence(images):
        # Quantize related frames together. Static pixels keep the same palette
        # index, even when the waveform, chart cursor and key highlights move.
        sheet=Image.new('RGB',(W,H*len(images)+80))
        for j, img in enumerate(images):
            sheet.paste(img,(0,H*j))
        # Tiny glyphs need weight in the median cut alongside large sky gradients.
        swatches=[MINT, VIOLET, AMBER, WHITE, '#9CC8FF', '#007C66', '#7741AF',
                  '#4F281F', '#382235', '#FFB6F2', '#ACDCFF', '#F2FFC2']
        brush=ImageDraw.Draw(sheet)
        for j, ink in enumerate(swatches):
            brush.rectangle((j*W//len(swatches),H*len(images),W,sheet.height),fill=ink)
        indexed=sheet.quantize(252,method=Image.Quantize.MEDIANCUT,kmeans=1)
        return [indexed.crop((0,H*j,W,H*(j+1))) for j in range(len(images))]

    frames=[]
    for i in range(4):
        print('Drawing',SCENES[i][0],flush=True)
        held=sequence([frame(i,j/(HOLD-1)) for j in range(HOLD)])
        if frames:
            frames[-1]=held[0]
        frames.extend(held)
        a,b=frame(i,1),frame((i+1)%4,0)
        wipe=sequence([transition(a,b,j/(WIPE+1)) for j in range(1,WIPE+1)])
        wipe[0]=held[-1]
        frames.extend(wipe)
    frames[-1]=frames[0].copy()
    frames[0].save(folder/'pulse-tour.gif',save_all=True,append_images=frames[1:],
                   duration=MS,loop=0,disposal=1,optimize=True)


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output',type=Path)
    parser.add_argument('--proof',action='store_true')
    args=parser.parse_args()
    render(args.output,args.proof)
