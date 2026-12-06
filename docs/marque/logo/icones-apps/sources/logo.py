import os as _os, sys as _sys
_ICI=_os.path.dirname(_os.path.abspath(__file__)); _sys.path.insert(0,_ICI)
POLICES=_os.environ.get('SIMONE_POLICES',_os.path.join(_ICI,'polices'))
SORTIE=_os.environ.get('SIMONE_SORTIE',_os.path.join(_ICI,'sortie'))
import math, json
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.recordingPen import RecordingPen
import pathops

C=dict(papier='#F6F1E7',encre='#1F2A2E',foret='#2F6B4F',foretp='#24543E',sauge='#A8C3A0',terra='#C8643B',action='#A84B26')
F=TTFont(_os.path.join(POLICES,'Garet-Heavy.woff2')); GS=F.getGlyphSet(); CM=F.getBestCmap(); HM=F['hmtx']

def adv(c): return HM[CM[ord(c)]][0]

def r1(v): return f"{round(v,1):g}"

class P(SVGPathPen):
    def _svgNum(self,v): return r1(v)

def glyph_path(c, x, base, s=1.0, open_e=False):
    """path d of glyph c, origin at (x, base) in SVG coords, font y up -> svg y down"""
    rec=RecordingPen(); GS[CM[ord(c)]].draw(rec)
    if c=='e' and open_e:
        # ouvre l'oeil du e : on recoupe droit la terminaison basse (coupe horizontale)
        p=pathops.Path(); rec.replay(p.getPen())
        cut=pathops.Path(); pen=cut.getPen()
        pen.moveTo((339,145)); pen.lineTo((700,145)); pen.lineTo((700,216)); pen.lineTo((339,216)); pen.closePath()
        p=pathops.op(p,cut,pathops.PathOp.DIFFERENCE)
        rec=RecordingPen(); p.draw(rec)
    sp=P(GS); tp=TransformPen(sp,(s,0,0,-s,x,base)); rec.replay(tp)
    return sp.getCommands()

def pt(cx,cy,R,a):  # a degrés, 0 = haut, sens horaire
    t=math.radians(a); return cx+R*math.sin(t), cy-R*math.cos(t)

def sector(cx,cy,R,r,a1,a2):
    x1,y1=pt(cx,cy,R,a1); x2,y2=pt(cx,cy,R,a2); x3,y3=pt(cx,cy,r,a2); x4,y4=pt(cx,cy,r,a1)
    large=1 if (a2-a1)>180 else 0
    return (f"M{r1(x1)} {r1(y1)}A{r1(R)} {r1(R)} 0 {large} 1 {r1(x2)} {r1(y2)}"
            f"L{r1(x3)} {r1(y3)}A{r1(r)} {r1(r)} 0 {large} 0 {r1(x4)} {r1(y4)}Z")

def symbol(cx,cy,R,r,dot,gap=8,pal=None,prefix='',dotcol=None):
    pal=pal or [C['foret'],C['sauge'],C['terra']]; names=['foret','sauge','terracotta']
    out=[]
    for i,(col,n) in enumerate(zip(pal,names)):
        a1=i*120+gap/2; a2=(i+1)*120-gap/2
        out.append(f'<path id="{prefix}arc-{n}" fill="{col}" d="{sector(cx,cy,R,r,a1,a2)}"/>')
    out.append(f'<circle id="{prefix}point-aine" fill="{dotcol or C["encre"]}" cx="{r1(cx)}" cy="{r1(cy)}" r="{r1(dot)}"/>')
    return out

LETTER_NAMES={'S':'S-majuscule','i':'i','m':'m','o':'o','n':'n','e':'e'}

def svg_doc(w,h,body,bg=None,title='Simone'):
    bgr=f'<rect id="fond" width="{r1(w)}" height="{r1(h)}" fill="{bg}"/>' if bg else ''
    return (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" '
            f'viewBox="0 0 {r1(w)} {r1(h)}" width="{r1(w)}" height="{r1(h)}"><title>{title}</title>{bgr}{body}</svg>')

def layer(id_,inner):
    return f'<g id="{id_}" inkscape:groupmode="layer" inkscape:label="{id_}">'+''.join(inner)+'</g>'

def split_contours(d_rec_char, x, base, open_e=False):
    """renvoie la liste des sous-chemins (un par contour) d'une lettre"""
    d=glyph_path(d_rec_char,x,base,open_e=open_e)
    import re
    parts=[p for p in re.split(r'(?=M)',d) if p.strip()]
    return parts

def contrast(a,b):
    def L(h):
        h=h.lstrip('#'); c=[int(h[i:i+2],16)/255 for i in (0,2,4)]
        c=[v/12.92 if v<=0.03928 else ((v+0.055)/1.055)**2.4 for v in c]
        return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2]
    la,lb=sorted([L(a),L(b)],reverse=True); return (la+0.05)/(lb+0.05)
