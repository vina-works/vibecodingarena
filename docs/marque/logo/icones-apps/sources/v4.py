import os as _os, sys as _sys
_ICI=_os.path.dirname(_os.path.abspath(__file__)); _sys.path.insert(0,_ICI)
POLICES=_os.environ.get('SIMONE_POLICES',_os.path.join(_ICI,'polices'))
SORTIE=_os.environ.get('SIMONE_SORTIE',_os.path.join(_ICI,'sortie'))
import sys,re,base64; pass
from logo import *
GAP=8; TOP=715
def official(cx,cy,R,pal,dot):
    return symbol(cx,cy,R,R*31/44,R*11/44,GAP,pal=pal,dotcol=dot)
def build(pal,dot,word,i_mode='a'):
    base=TOP; x=0; L=[]; S=[]
    for c in 'Simone':
        if c=='o': S=official(x+342,base-266,288,pal,dot)
        elif c=='i':
            cx=x+171
            if i_mode=='a':   # fût intact, point réduit
                g=34; r=(TOP-533-g)/2; stem_top=533
            else:             # fût raccourci, point plus gros
                r=95; g=34; stem_top=TOP-2*r-g
            L.append(f'<path id="lettre-i-fut" fill="{word}" d="M{r1(x+57)} {r1(base)}H{r1(x+285)}V{r1(base-stem_top)}H{r1(x+57)}Z"/>')
            L.append(f'<circle id="lettre-i-point" fill="{word}" cx="{r1(cx)}" cy="{r1(base-TOP+r)}" r="{r1(r)}"/>')
        else: L.append(f'<path id="lettre-{"S-majuscule" if c=="S" else c}" fill="{word}" d="{glyph_path(c,x,base,open_e=True)}"/>')
        x+=adv(c)+24
    w=x-24-23; h=base+15
    return w,h,layer('mot-simone',L)+layer('symbole-o',S)
def doc(pal,dot,word,bg=None,M=120,i_mode='a',title='Simone'):
    w,h,b=build(pal,dot,word,i_mode)
    return svg_doc(w+2*M,h+2*M,f'<g transform="translate({M},{M})">{b}</g>',bg=bg,title=title)
V={
 'A1-couleurs':([C['foret'],C['sauge'],C['terra']],C['encre'],C['encre'],C['papier']),
 'A3-foret':([C['foretp']]*3,C['foretp'],C['foretp'],C['papier']),
 'A6-nom-foret':([C['foret'],C['sauge'],C['terra']],C['foretp'],C['foretp'],C['papier']),
 'blanc-sur-vert':([C['papier']]*3,C['papier'],C['papier'],C['foretp']),
}
if __name__=='__main__':
    mode=sys.argv[2] if len(sys.argv)>2 else 'a'
    for n,(p,d,w,bg) in V.items():
        open(f'{sys.argv[1]}/simone-logotype-{n}.svg','w').write(doc(p,d,w,bg=bg if n=='blanc-sur-vert' else None,i_mode=mode,title=f'Simone, logotype {n}'))
        open(f'{SORTIE}/v4-{n}-{mode}.svg','w').write(doc(p,d,w,bg=bg,i_mode=mode))
