import os as _os, sys as _sys
_ICI=_os.path.dirname(_os.path.abspath(__file__)); _sys.path.insert(0,_ICI)
POLICES=_os.environ.get('SIMONE_POLICES',_os.path.join(_ICI,'polices'))
SORTIE=_os.environ.get('SIMONE_SORTIE',_os.path.join(_ICI,'sortie'))
import sys,base64,re
pass
from icones_apps import APPS, C
A=SORTIE
def b64(p): return 'data:image/png;base64,'+base64.b64encode(open(p,'rb').read()).decode()
def svgi(app,k,css):
    s=open(f'{A}/{app}/svg/simone-{app}-{k}.svg').read()
    s=re.sub(r'<metadata>.*?</metadata>','',s,flags=re.S)
    return re.sub(r'width="[^"]+" height="[^"]+"',f'style="{css}"',s,count=1)
ff=base64.b64encode(open(_os.path.join(POLICES,'Garet-Heavy.woff2'),'rb').read()).decode()
INFO={'famille':('apps/mobile','Couleurs sur papier','Les aidants. L\'icône officielle, telle quelle.'),
      'aine':('apps/aine','Papier sur forêt profond','L\'aîné. Le plus fort contraste (7,7:1), lisible même avec une vue basse.'),
      'partenaires':('apps/web','Papier sur encre','Communes, CCAS, associations. Plus sobre, pour un usage pro.')}
cards=''.join(f'''<div class="card"><div class="lb">{svgi(a,"icone","width:300px;height:300px;border-radius:67px;box-shadow:0 0 0 3px #1F2A2E")}</div>
<div class="cap"><b>{APPS[a]["nom"]}</b><span class="tag">{INFO[a][0]}</span><p><strong>{INFO[a][1]}</strong> · fond {APPS[a]["bg"]}</p><p>{INFO[a][2]}</p></div></div>''' for a in APPS)
def phone(bg,fg,title):
    others=''.join(f'<div class="app"><div class="ph" style="background:{c}"></div><span>Appli</span></div>' for c in ('#8a8f93','#b9b2a5','#6f7d84'))
    ours=''.join(f'<div class="app"><img src="{b64(f"{A}/{a}/ios/simone-{a}-ios-180.png")}" style="width:120px;height:120px;border-radius:27px"><span>{APPS[a]["nom"]}</span></div>' for a in APPS)
    return f'<div class="phone" style="background:{bg};color:{fg}"><div class="ttl">{title}</div><div class="grid">{ours}{others}</div></div>'
sizes=''
for a in APPS:
    row=''.join(f'<div class="sz"><img src="{b64(p)}" style="width:{w}px;height:{w}px;{r}"><small>{lab}</small></div>' for p,w,r,lab in [
        (f'{A}/{a}/ios/simone-{a}-ios-180.png',90,'border-radius:20px','60 pt'),
        (f'{A}/{a}/ios/simone-{a}-ios-80.png',40,'border-radius:9px','40 px'),
        (f'{A}/{a}/web/favicon-32.png',32,'','32 px'),
        (f'{A}/{a}/web/favicon-16.png',16,'','16 px')])
    sizes+=f'<div class="srow"><b>{APPS[a]["nom"]}</b>{row}</div>'
def masks(a):
    bg=APPS[a]['bg']; fg=svgi(a,'adaptive-premier-plan','width:100%;height:100%')
    mono=svgi(a,'adaptive-monochrome','width:100%;height:100%').replace('#FFFFFF','#2E4A3A')
    ios=svgi(a,'icone','width:150px;height:150px;border-radius:34px')
    ad=lambda r: f'<div class="msk" style="background:{bg};border-radius:{r}"><div style="width:150%;height:150%;margin:-25%">{fg}</div></div>'
    mk=svgi(a,'maskable','width:150px;height:150px;border-radius:50%')
    th=f'<div class="msk" style="background:#D6E8D0;border-radius:50%"><div style="width:150%;height:150%;margin:-25%">{mono}</div></div>'
    cells=[(ios,'iOS'),(ad('50%'),'Android rond'),(ad('30%'),'Android carré arrondi'),(ad('50% 50% 50% 12%'),'Android goutte'),(mk,'Web maskable'),(th,'Android 13 thème')]
    return f'<div class="mrow"><b>{APPS[a]["nom"]}</b>'+''.join(f'<div class="sz">{h}<small>{l}</small></div>' for h,l in cells)+'</div>'
html=f'''<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><style>
@font-face{{font-family:Garet;src:url(data:font/woff2;base64,{ff})}}@page{{size:1920px 1080px;margin:0}}
*{{box-sizing:border-box}}body{{margin:0;font-family:Arial,sans-serif;color:#1F2A2E}}
.slide{{width:1920px;height:1080px;background:#F6F1E7;padding:64px 96px;position:relative;break-after:page;overflow:hidden}}
.k{{font:700 20px Arial;letter-spacing:.14em;text-transform:uppercase;color:#A84B26;margin-bottom:14px}}
h1{{font-family:Garet;font-size:56px;margin:0 0 10px}}.lead{{font-size:24px;margin:0 0 34px;max-width:1700px;line-height:1.4}}
.g3{{display:grid;grid-template-columns:repeat(3,1fr);gap:32px}}
.card{{background:#fff;border:3px solid #1F2A2E;border-radius:16px;overflow:hidden}}
.lb{{height:420px;display:flex;align-items:center;justify-content:center;border-bottom:3px solid #1F2A2E;background:#EDE6D8}}
.cap{{padding:20px 26px;font-size:20px;line-height:1.4}}.cap b{{font-family:Garet;font-size:36px;margin-right:14px}}.cap p{{margin:8px 0 0}}
.tag{{font:700 17px monospace;background:#F6F1E7;border:2px solid #1F2A2E;border-radius:8px;padding:2px 8px}}
.two{{display:grid;grid-template-columns:760px 1fr;gap:56px}}
.phones{{display:flex;gap:28px}}.phone{{width:366px;height:700px;border:10px solid #1F2A2E;border-radius:48px;padding:36px 22px}}
.ttl{{font:700 17px Arial;margin-bottom:26px;opacity:.75}}.grid{{display:grid;grid-template-columns:repeat(2,1fr);gap:34px 10px}}
.app{{display:flex;flex-direction:column;align-items:center;gap:10px;font-size:20px}}.ph{{width:120px;height:120px;border-radius:27px}}
.srow,.mrow{{display:flex;gap:44px;align-items:flex-end;background:#fff;border:3px solid #1F2A2E;border-radius:16px;padding:22px 30px;margin-bottom:20px}}
.srow b,.mrow b{{font-family:Garet;font-size:26px;width:190px;align-self:center}}
.sz{{display:flex;flex-direction:column;gap:10px;align-items:center}}.sz small{{font:700 16px Arial;white-space:nowrap}}
.msk{{width:150px;height:150px;overflow:hidden}}
.foot{{position:absolute;left:96px;right:96px;bottom:34px;font-size:18px;color:#4a5558;display:flex;justify-content:space-between}}
</style></head><body>
<section class="slide"><div class="k">Icônes d'applis · une par appli</div><h1>Le même cercle, trois fonds</h1>
<p class="lead">Le cercle validé ne bouge pas. Seul le fond change, et chaque fond est déjà autorisé par les règles du logo (section 6) : on reconnaît Simone partout, et on distingue l'appli au premier coup d'œil.</p>
<div class="g3">{cards}</div>
<div class="foot"><span>Simone · L'assistance de gestion des aînés</span><span>Icônes d'applis v1 · décembre 2026</span></div></section>
<section class="slide"><div class="k">Icônes d'applis · à l'écran</div><h1>Sur l'écran d'accueil</h1>
<p class="lead">Rendus réels des PNG livrés. Sur un fond clair comme sur un fond sombre, les trois restent lisibles et distinctes.</p>
<div class="two"><div class="phones">{phone("#E4DED2","#1F2A2E","Fond d'écran clair")}{phone("#15191B","#F6F1E7","Fond d'écran sombre")}</div><div>{sizes}</div></div>
<div class="foot"><span>Favicon dessiné un peu plus grand (cercle à 88 % du carré) pour rester lisible à 16 px</span><span>Icônes d'applis v1</span></div></section>
<section class="slide"><div class="k">Icônes d'applis · masques des plateformes</div><h1>Découpes iOS, Android et web</h1>
<p class="lead">Android découpe l'icône selon le téléphone : le cercle est placé dans la zone sûre (66 dp sur 108), donc il n'est jamais rogné. Android 13 recolore la version monochrome avec le thème de l'utilisateur.</p>
{''.join(masks(a) for a in APPS)}
<div class="foot"><span>Fichiers : /marque/logo/icones-apps/</span><span>iOS 1024 sans transparence · Play Store 512 · adaptive 108 dp · web 192, 512 et maskable</span></div></section>
</body></html>'''
open(_os.path.join(SORTIE,'simone-icones-apps-planche.html'),'w').write(html)
