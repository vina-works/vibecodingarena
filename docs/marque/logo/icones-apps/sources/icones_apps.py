import os as _os, sys as _sys
_ICI=_os.path.dirname(_os.path.abspath(__file__)); _sys.path.insert(0,_ICI)
POLICES=_os.environ.get('SIMONE_POLICES',_os.path.join(_ICI,'polices'))
SORTIE=_os.environ.get('SIMONE_SORTIE',_os.path.join(_ICI,'sortie'))
import sys, os, io
pass
from logo import C, layer, svg_doc
import v4, cairosvg
from PIL import Image
OUT=sys.argv[1] if len(sys.argv)>1 else SORTIE
COUL=[C['foret'],C['sauge'],C['terra']]
APPS={
 'famille':     dict(nom='Famille',      bg=C['papier'], pal=COUL,          dot=C['encre']),
 'aine':        dict(nom='Aîné',         bg=C['foretp'], pal=[C['papier']]*3, dot=C['papier']),
 'partenaires': dict(nom='Partenaires',  bg=C['encre'],  pal=[C['papier']]*3, dot=C['papier']),
}
# échelles (diamètre du cercle / côté) : plein cadre 0.78 comme l'icône officielle ;
# zone sûre maskable (cercle 80 %) et adaptive Android (66 dp sur 108) plus serrées
SC=dict(plein=0.78, favicon=0.88, maskable=0.62, adaptive=0.52)
def svg(app,scale,size=1024,fond=True,mono=None):
    a=APPS[app]; c=size/2
    pal=[mono]*3 if mono else a['pal']; dot=mono or a['dot']
    els=([f'<rect id="fond" width="{size}" height="{size}" fill="{a["bg"]}"/>'] if fond else [])+[layer('symbole',v4.official(c,c,c*scale,pal,dot))]
    return svg_doc(size,size,''.join(els),title=f'Simone {a["nom"]}')
def png(s,px,path,rgb=False):
    os.makedirs(os.path.dirname(path),exist_ok=True)
    im=Image.open(io.BytesIO(cairosvg.svg2png(bytestring=s.encode(),output_width=px,output_height=px)))
    im=im.convert('RGB') if rgb else im.convert('RGBA')
    im.save(path,optimize=True)
for app,a in APPS.items():
    d=f'{OUT}/{app}'; os.makedirs(f'{d}/svg',exist_ok=True)
    S={'icone':svg(app,SC['plein']),'favicon':svg(app,SC['favicon']),'maskable':svg(app,SC['maskable']),
       'adaptive-premier-plan':svg(app,SC['adaptive'],fond=False),
       'adaptive-monochrome':svg(app,SC['adaptive'],fond=False,mono='#FFFFFF')}
    for k,s in S.items(): open(f'{d}/svg/simone-{app}-{k}.svg','w').write(s)
    # iOS : 1024 plein cadre, sans transparence
    png(S['icone'],1024,f'{d}/ios/simone-{app}-ios-1024.png',rgb=True)
    for px in (180,167,152,120,87,80,76,60,58,40,29,20):
        png(S['icone'],px,f'{d}/ios/simone-{app}-ios-{px}.png',rgb=True)
    # Android : Play Store 512, lanceur classique, adaptive 108 dp
    png(S['icone'],512,f'{d}/android/simone-{app}-play-512.png')
    for dens,px,fg in (('mdpi',48,108),('hdpi',72,162),('xhdpi',96,216),('xxhdpi',144,324),('xxxhdpi',192,432)):
        png(S['icone'],px,f'{d}/android/mipmap-{dens}/ic_launcher.png')
        png(S['adaptive-premier-plan'],fg,f'{d}/android/mipmap-{dens}/ic_launcher_foreground.png')
        png(S['adaptive-monochrome'],fg,f'{d}/android/mipmap-{dens}/ic_launcher_monochrome.png')
    # Web
    png(S['favicon'],32,f'{d}/web/favicon-32.png'); png(S['favicon'],16,f'{d}/web/favicon-16.png')
    png(S['icone'],180,f'{d}/web/apple-touch-icon-180.png',rgb=True)
    for px in (192,512):
        png(S['icone'],px,f'{d}/web/Icon-{px}.png'); png(S['maskable'],px,f'{d}/web/Icon-maskable-{px}.png')
print('ok')
