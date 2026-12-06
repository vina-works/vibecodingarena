#!/usr/bin/env python3
"""Construit les écrans statiques de ecrans/ à partir de blocs communs.

Les fichiers produits sont du HTML statique lisible, sans dépendance :
c'est eux qu'on importe ou qu'on lit pour coder l'app Flutter.
Relancer après une modification : python3 outils/construire.py
"""
import os
from pathlib import Path

RACINE = Path(__file__).resolve().parent.parent
SORTIE = RACINE / "ecrans"
# Le logo vit une seule fois dans le dépôt, dans docs/marque/logo/. Pour une
# copie autonome de ce dossier (galerie en ligne), SIMONE_LOGO=../logo/.
LOGO = os.environ.get("SIMONE_LOGO", "../../logo/")


def I(nom, cls=""):
    c = f"icone {cls}".strip()
    return f'<svg class="{c}" aria-hidden="true"><use href="../icones/icones.svg#{nom}"/></svg>'


def P(cle, texte=None):
    """Prénom-lien : ouvre la fiche « Qui est-ce ? »."""
    nom = texte or cle.capitalize()
    return f'<button type="button" class="s-prenom" data-personne="{cle}">{nom}</button>'


def ecouter_senior(cible="main", mot="Écouter"):
    return (f'<button type="button" class="s-ecouter" data-ecouter="{cible}" aria-pressed="false">'
            f'<span class="s-ecouter__rond">{I("lecture")}</span>{mot}</button>')


def lecture_famille(cible="main"):
    return (f'<button type="button" class="s-lecture" data-ecouter="{cible}" aria-pressed="false" '
            f'aria-label="Écouter cet écran">{I("lecture")}</button>')


BARRE = ('<div class="barre-etat" aria-hidden="true"><span>9:41</span><span class="barre-etat__icones">'
         '<i style="width:18px;height:11px"></i><i style="width:15px;height:11px;border-radius:50% 50% 2px 2px"></i>'
         '<i style="width:27px;height:13px;border-radius:4px"></i></span></div>')

NAV_SENIOR = [("journee", "Journée", "soleil", "robert-journee.html"),
              ("activites", "Activités", "sortie", "robert-activite.html"),
              ("messages", "Messages", "message", "robert-messages.html"),
              ("appeler", "Appeler", "telephone", "robert-appeler.html")]
NAV_FAMILLE = [("accueil", "Accueil", "accueil", "aidant-accueil.html"),
               ("planning", "Planning", "calendrier", "aidant-planning.html"),
               ("cercle", "Cercle", "symbole", "aidant-cercle.html"),
               ("activites", "Activités", "sortie", "aidant-activites.html"),
               ("equite", "Équité", "equite", "aidant-equite.html")]


def dome_svg(dome=96, sortie=36, bordure=3, f=10):
    """Dôme de la barre Famille : un arc de cercle relié au trait de la barre par deux congés
    arrondis, pour que le contour soit continu. Repère : haut du SVG à `sortie + 4` px au-dessus
    du bas du trait."""
    import math
    T = sortie + 4
    ly = T - bordure / 2                  # axe du trait de la barre
    r = dome / 2 - bordure / 2            # rayon de l'arc, sur l'axe du trait
    cy = 4 + bordure / 2 + r              # centre de l'arc
    fy = ly - f                           # centre des congés, au-dessus du trait
    fx = math.sqrt((r + f) ** 2 - (cy - fy) ** 2)
    k = r / (r + f)                       # point de tangence entre congé et arc
    tx, ty = fx * k, cy + (fy - cy) * k
    w = fx + f + 4
    W, H = 2 * w, T + 1
    X = lambda x: round(x + w, 2)
    Y = lambda y: round(y, 2)
    d = (f"M0 {Y(ly)} H{X(-fx)} A{f} {f} 0 0 0 {X(-tx)} {Y(ty)} "
         f"A{r} {r} 0 0 1 {X(tx)} {Y(ty)} A{f} {f} 0 0 0 {X(fx)} {Y(ly)} H{round(W, 2)}")
    return (f'<svg class="s-nav__dome" width="{round(W, 2)}" height="{H}" viewBox="0 0 {round(W, 2)} {H}" '
            f'aria-hidden="true" style="margin-left:-{round(w, 2)}px;top:-{T}px">'
            f'<path class="s-nav__dome-fond" d="{d} V{H} H0 Z"/><path class="s-nav__dome-trait" d="{d}"/></svg>')


def nav(items, actif):
    h = ['<nav class="s-nav" aria-label="Menu principal">']
    for cle, lib, ico, href in items:
        cur = ' aria-current="page"' if cle == actif else ""
        if ico == "symbole":
            # Entrée centrale : le symbole Simone dans un dôme qui dépasse de la barre.
            h.append(f'<a class="s-nav__item s-nav__item--centre" href="{href}"{cur}>'
                     f'{dome_svg()}<span class="s-nav__pilule"></span>{I("symbole", "s-nav__symbole")}'
                     f'<span class="s-nav__libelle">{lib}</span></a>')
            continue
        h.append(f'<a class="s-nav__item" href="{href}"{cur}><span class="s-nav__pilule">{I(ico + "-plein" if cle == actif else ico)}</span>{lib}</a>')
    h.append("</nav>")
    return "".join(h)


def page(fichier, titre, cible, corps, theme="clair", barre=None, description=""):
    style = ""
    if barre == "foret":
        style = ' style="--fond-barre: var(--c-foret-profond); --texte-barre: var(--c-sur-foret)"'
    elif barre == "carte":
        style = ' style="--fond-barre: var(--c-carte)"'
    html = f"""<!doctype html>
<html lang="fr" data-cible="{cible}" data-theme="{theme}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Simone : {titre}</title>
<meta name="description" content="{description}">
<link rel="stylesheet" href="../styles/tokens.css">
<link rel="stylesheet" href="../styles/composants.css">
<script src="../scripts/simone.js" defer></script>
</head>
<body class="ecran"{style}>
{BARRE}
{corps.strip()}
</body>
</html>
"""
    # Typographie française : espace insécable avant ? ! : ; et dans les guillemets
    import re
    html = re.sub(r" ([?!:;»])", "\u00a0\\1", html)
    html = html.replace("« ", "«\u00a0")
    (SORTIE / fichier).write_text(html, encoding="utf-8")


# ---------------------------------------------------------------------------
# ROBERT (thème senior : texte 26 px, boutons 84 px)
# ---------------------------------------------------------------------------

page("robert-journee.html", "Ma journée", "senior", description="Robert, accueil : la date en grand, la journée, le récap à écouter", corps=f"""
<main class="ecran-corps" id="contenu">
  <h1 class="sr-only">Ma journée</h1>
  <section class="s-date" aria-label="Aujourd'hui, samedi 5 décembre">
    <p class="s-date__jour">Samedi</p>
    <p class="s-date__num"><b>5</b><span>décembre</span></p>
  </section>
  <section class="pile-2" aria-labelledby="t-auj">
    <h2 class="t-fort" id="t-auj">Aujourd'hui</h2>
    <ul class="s-moments" role="list">
      <li class="s-moment"><span class="s-moment__heure">15 h</span><span>{P("massi")} passe pour le café</span></li>
      <li class="s-moment"><span class="s-moment__heure">18 h</span><span>{P("alyah")} vous appelle</span></li>
    </ul>
  </section>
  <p class="s-carte s-carte--sauge" style="flex-direction:row;align-items:flex-start">{I("coche")}<span>{P("antoine")} a fait vos courses ce matin.</span></p>
  {ecouter_senior("#contenu", "Écouter ma journée").replace('class="s-ecouter"', 'class="s-ecouter" style="align-self:stretch;justify-content:center;min-height:84px"')}
  <a class="s-btn s-btn--secondaire s-btn--plein" href="robert-semaine.html">{I("calendrier")}Voir ma semaine</a>
</main>
{nav(NAV_SENIOR, "journee")}
""")

page("robert-activite.html", "Une activité pour vous", "senior", description="Robert : une proposition d'activité, une question, deux réponses", corps=f"""
<main class="ecran-corps" id="contenu" style="padding-top:0;padding-inline:0">
  <img class="s-carte__photo" src="../img/activites/atelier-jardin.jpg" alt="Une animatrice montre un geste à deux dames, à l'atelier">
  <div class="pile-4" style="padding-inline:var(--marge-ecran)">
    <div class="rangee rangee--entre">
      <p class="t-surtitre">Une activité pour vous</p>
      {ecouter_senior("#contenu")}
    </div>
    <h1 class="t-titre-1" style="font-size:2.5rem;line-height:2.875rem">Atelier jardin</h1>
    <ul class="pile" role="list">
      <li class="s-info">{I("calendrier")}<span>Jeudi 10 décembre, 14 h</span></li>
      <li class="s-info">{I("lieu")}<span>Jardin partagé du quartier</span></li>
      <li class="s-info">{I("groupe")}<span>{P("maxime")} vous accompagne</span></li>
    </ul>
    <p>C'est {P("antoine")} qui vous le propose.</p>
  </div>
</main>
<div class="ecran-pied" style="gap:var(--espace-4)">
  <button type="button" class="s-btn s-btn--principal s-btn--plein">{I("coche")}Oui, je viens</button>
  <button type="button" class="s-btn s-btn--secondaire s-btn--plein">Pas cette fois</button>
</div>
""")

APPELS = [("kate", "votre fille"), ("maxime", "votre petit-fils"),
          ("alyah", "votre petite-fille"), ("pierre", "votre frère")]
lignes = "\n".join(
    f'''    <li class="s-appel"><img class="s-avatar s-avatar--l" src="../img/portraits/{k}.jpg" alt="">
      <span class="s-appel__qui">{P(k)}<span class="s-appel__lien">{r}</span></span>
      <a class="s-appel__btn" href="tel:" aria-label="Appeler {k.capitalize()}">{I("telephone")}Appeler</a></li>'''
    for k, r in APPELS)
page("robert-appeler.html", "Appeler", "senior", description="Robert : un gros bouton vers son aidant principal, les autres proches s'il ne répond pas", corps=f"""
<header class="s-tete">
  <div class="s-tete__textes"><h1 class="s-tete__titre">Appeler</h1></div>
  {ecouter_senior()}
</header>
<main class="ecran-corps">
  <section class="s-appel-principal" aria-labelledby="appel-principal">
    <img class="s-appel-principal__photo" src="../img/portraits/antoine.jpg" alt="">
    <p class="s-appel-principal__qui" id="appel-principal">{P("antoine")}<span class="s-appel__lien">votre fils</span></p>
    <a class="s-btn s-btn--principal s-btn--plein s-appel-principal__btn" href="tel:">{I("telephone-plein")}Appeler Antoine</a>
  </section>
  <h2 class="t-titre-2">S'il ne répond pas</h2>
  <ul class="pile" role="list">
{lignes}
  </ul>
  <p class="t-note">Touchez un prénom pour savoir qui c'est.</p>
</main>
{nav(NAV_SENIOR, "appeler")}
""")

SEMAINE = [("Aujourd'hui, sam. 5", "15 h", f'{P("massi")} passe pour le café', True),
           ("Dimanche 6", "12 h", f'Déjeuner chez {P("antoine")}', False),
           ("Lundi 7", "", "Rien de prévu", False),
           ("Mardi 8", "14 h", f'Belote avec {P("pierre")}', False),
           ("Mercredi 9", "18 h", f'{P("alyah")} vous appelle', False),
           ("Jeudi 10", "14 h", f'Atelier jardin avec {P("maxime")}', False),
           ("Vendredi 11", "10 h", f'Cardiologue avec {P("kate")}', False)]
jours = "\n".join(
    f'''    <li class="s-agenda__ligne{' s-agenda__ligne--jour' if auj else ''}"{' aria-current="date"' if auj else ''}>
      <span class="s-agenda__jour">{j}</span><span class="s-agenda__heure">{h}</span>
      <span class="s-agenda__quoi{' t-doux' if not h else ''}">{q}</span></li>'''
    for j, h, q, auj in SEMAINE)
page("robert-semaine.html", "Ma semaine", "senior", description="Robert : la semaine en liste, aujourd'hui encadré", corps=f"""
<header class="s-tete">
  <div class="s-tete__textes"><h1 class="s-tete__titre">Ma semaine</h1></div>
  {ecouter_senior()}
</header>
<main class="ecran-corps">
  <ol class="s-agenda" role="list">
{jours}
  </ol>
</main>
{nav(NAV_SENIOR, "journee")}
""")

page("robert-messages.html", "Mes messages", "senior", description="Robert : lire, écouter, répondre en parlant, envoyer une photo", corps=f"""
<header class="s-tete">
  <div class="s-tete__textes"><p class="t-surtitre">Mes messages</p><h1 class="s-tete__titre">Kate vous a écrit</h1></div>
</header>
<main class="ecran-corps">
  <article class="s-carte s-carte--grande" id="message">
    <div class="rangee"><img class="s-avatar s-avatar--l" src="../img/portraits/kate.jpg" alt=""><p>{P("kate")}, votre fille</p></div>
    <p style="font-size:1.75rem;line-height:2.375rem">« Papa, tu as aimé le jardin ? »</p>
    {ecouter_senior("#message")}
  </article>
  <div class="pile">
    <button type="button" class="s-btn s-btn--principal s-btn--plein">{I("micro")}Répondre en parlant</button>
    <button type="button" class="s-btn s-btn--secondaire s-btn--plein">{I("photo")}Envoyer une photo</button>
    <button type="button" class="s-btn s-btn--secondaire s-btn--plein">{I("message")}Donner des nouvelles</button>
  </div>
</main>
{nav(NAV_SENIOR, "messages")}
""")

page("robert-jour-grand.html", "Jeudi 10 décembre", "grand", theme="contraste", description="Robert, mode grand texte et contraste élevé : un jour par écran", corps=f"""
<main class="ecran-corps" id="contenu">
  <h1 class="t-affiche" style="font-size:3rem;line-height:3.25rem">Jeudi<br>10 décembre</h1>
  <section class="s-carte s-carte--jour s-carte--grande" aria-labelledby="t-quoi">
    <p class="s-agenda__heure" style="text-align:left;font-size:3rem;line-height:3.25rem">14 h</p>
    <h2 class="t-titre-1" id="t-quoi" style="font-size:2.5rem;line-height:2.875rem">Atelier jardin</h2>
    <p>{P("maxime")} vient vous chercher à 13 h 30.</p>
  </section>
  {ecouter_senior("#contenu").replace('class="s-ecouter"', 'class="s-ecouter" style="align-self:stretch;justify-content:center;min-height:96px"')}
  <a class="s-btn s-btn--secondaire s-btn--plein" href="#">{I("gauche")}Hier</a>
  <a class="s-btn s-btn--secondaire s-btn--plein" href="#">Demain{I("droite")}</a>
</main>
{nav(NAV_SENIOR, "journee")}
""")

# ---------------------------------------------------------------------------
# AIDANTS (thème famille : texte 20 px, cibles 56 px)
# ---------------------------------------------------------------------------

page("aidant-pour-qui.html", "Pour qui ?", "famille", description="Aidant : choisir le proche avant le tableau de bord", corps=f"""
<header class="s-tete s-tete--colonne" style="border-bottom:0">
  <div class="s-tete__marque">
    <span><img class="logo logo--clair" src="{LOGO}simone-logotype-A6-nom-foret.svg" alt="Simone">
    <img class="logo logo--sombre" src="{LOGO}simone-logotype-mono-papier-transparent.svg" alt="Simone"></span>
    <a class="s-compte" href="aidant-compte.html">{I("reglages")}Compte</a>
  </div>
  <div class="s-tete__ligne">
    <div class="s-tete__textes"><p class="t-surtitre">Bonjour Antoine</p><h1 class="s-tete__titre">Pour qui, aujourd'hui ?</h1></div>
    {lecture_famille()}
  </div>
</header>
<main class="ecran-corps">
  <a class="s-carte s-proche" href="aidant-accueil.html">
    <img class="s-avatar s-avatar--carre" src="../img/portraits/robert.jpg" alt="">
    <span class="pile-2"><span class="s-proche__nom">Robert</span><span class="t-doux">Mon père, Lyon 3e</span>
      <span class="s-statut s-statut--personne">{I("cercle-vide")}2 sans personne</span></span>
    {I("droite", "icone-fleche")}
  </a>
  <a class="s-carte s-proche" href="#">
    <img class="s-avatar s-avatar--carre" src="../img/portraits/jeanne.jpg" alt="">
    <span class="pile-2"><span class="s-proche__nom">Jeanne</span><span class="t-doux">La mère de Camille, Villeurbanne</span>
      <span class="s-statut s-statut--ok">{I("coche-pleine")}Tout est prévu</span></span>
    {I("droite", "icone-fleche")}
  </a>
  <p class="t-doux">Chaque proche a son cercle, son planning et ses comptes. On ne mélange jamais deux parents.</p>
</main>
<div class="ecran-pied" style="border-top:0">
  <a class="s-btn s-btn--secondaire s-btn--plein" href="#">{I("plus")}Ajouter un proche</a>
</div>
""")

page("aidant-compte.html", "Mon compte", "famille", description="Aidant : le compte, ouvert par la roue de « Pour qui ? »", corps=f"""
<header class="s-tete s-tete--colonne">
  <div class="s-tete__haut"><a class="s-retour" href="aidant-pour-qui.html">{I("gauche")}Retour</a>{lecture_famille()}</div>
  <h1 class="s-tete__titre">Mon compte</h1>
</header>
<main class="ecran-corps">
  <section class="s-carte s-profil" aria-label="Mon profil">
    <span class="s-profil__photo"><img src="../img/portraits/antoine.jpg" alt="Ta photo de profil"></span>
    <span class="pile-2"><span class="s-profil__nom">Antoine Martin</span><span class="t-doux">antoine@example.test</span>
      <a class="s-btn s-btn--secondaire" href="#" style="min-height:48px;padding:0 var(--espace-3)">{I("photo")}Changer ma photo</a></span>
  </section>

  <h2 class="s-reglages__titre">Mes proches</h2>
  <div class="s-carte s-reglages">
    <a class="s-reglage" href="#">{I("groupe")}<span class="s-reglage__texte"><span class="s-reglage__titre">Robert, mon père</span><span class="s-reglage__sous">Aidant principal du cercle</span></span>{I("droite", "icone-fleche")}</a>
    <a class="s-reglage" href="#">{I("groupe")}<span class="s-reglage__texte"><span class="s-reglage__titre">Jeanne, la mère de Camille</span><span class="s-reglage__sous">Membre du cercle</span></span>{I("droite", "icone-fleche")}</a>
    <a class="s-reglage" href="#">{I("inviter")}<span class="s-reglage__texte"><span class="s-reglage__titre">Inviter quelqu'un</span><span class="s-reglage__sous">Un lien par message ou par e-mail</span></span>{I("droite", "icone-fleche")}</a>
  </div>

  <h2 class="s-reglages__titre">Me prévenir quand</h2>
  <div class="s-carte s-reglages">
    <button type="button" class="s-reglage" role="switch" aria-checked="true">{I("cloche")}<span class="s-reglage__texte"><span class="s-reglage__titre">Une tâche reste sans personne</span><span class="s-reglage__sous">La veille, à 18 h</span></span><span class="s-interrupteur"><span data-etat>Oui</span><span class="s-interrupteur__piste" aria-hidden="true"></span></span></button>
    <button type="button" class="s-reglage" role="switch" aria-checked="true">{I("message")}<span class="s-reglage__texte"><span class="s-reglage__titre">Un message arrive dans le cercle</span><span class="s-reglage__sous">Une fois par heure au plus</span></span><span class="s-interrupteur"><span data-etat>Oui</span><span class="s-interrupteur__piste" aria-hidden="true"></span></span></button>
    <button type="button" class="s-reglage" role="switch" aria-checked="false">{I("journal")}<span class="s-reglage__texte"><span class="s-reglage__titre">Le carnet du mois est prêt</span><span class="s-reglage__sous">Le 1er de chaque mois</span></span><span class="s-interrupteur"><span data-etat>Non</span><span class="s-interrupteur__piste" aria-hidden="true"></span></span></button>
  </div>

  <h2 class="s-reglages__titre">Affichage</h2>
  <div class="s-carte s-reglages" style="padding:var(--espace-4);display:flex;flex-direction:column;gap:var(--espace-3)">
    <p class="s-champ__libelle" id="t-taille">Taille du texte</p>
    <div class="s-segments" role="group" aria-labelledby="t-taille" data-choix>
      <button type="button" class="s-segment" aria-pressed="true">Normale</button>
      <button type="button" class="s-segment" aria-pressed="false">Grande</button>
    </div>
    <p class="s-champ__libelle" id="t-theme">Couleurs</p>
    <div class="s-segments" role="group" aria-labelledby="t-theme" data-choix>
      <button type="button" class="s-segment" aria-pressed="true">Auto</button>
      <button type="button" class="s-segment" aria-pressed="false">Sombre</button>
      <button type="button" class="s-segment" aria-pressed="false">Contraste</button>
    </div>
  </div>

  <h2 class="s-reglages__titre">Abonnement et sécurité</h2>
  <div class="s-carte s-reglages">
    <a class="s-reglage" href="aidant-formules.html">{I("carte-paiement")}<span class="s-reglage__texte"><span class="s-reglage__titre">Ma formule</span><span class="s-reglage__sous">Simone, 6,99 € par mois</span></span>{I("droite", "icone-fleche")}</a>
    <a class="s-reglage" href="#">{I("cadenas")}<span class="s-reglage__texte"><span class="s-reglage__titre">Mot de passe</span></span>{I("droite", "icone-fleche")}</a>
    <a class="s-reglage" href="#">{I("confidentialite")}<span class="s-reglage__texte"><span class="s-reglage__titre">Mes données</span><span class="s-reglage__sous">Les voir, les télécharger</span></span>{I("droite", "icone-fleche")}</a>
    <a class="s-reglage" href="#">{I("aide")}<span class="s-reglage__texte"><span class="s-reglage__titre">Aide et contact</span></span>{I("droite", "icone-fleche")}</a>
  </div>

  <div class="s-carte s-reglages">
    <a class="s-reglage" href="#">{I("deconnexion")}<span class="s-reglage__texte"><span class="s-reglage__titre">Me déconnecter</span></span>{I("droite", "icone-fleche")}</a>
    <a class="s-reglage s-reglage--danger" href="#">{I("supprimer")}<span class="s-reglage__texte"><span class="s-reglage__titre">Supprimer mon compte</span><span class="s-reglage__sous">Le cercle garde ses souvenirs</span></span>{I("droite", "icone-fleche")}</a>
  </div>
</main>
""")

page("aidant-accueil.html", "Chez Robert", "famille", barre="foret", description="Aidant, accueil : ce qui reste à prendre, en premier", corps=f"""
<header class="s-tete s-tete--foret">
  <div class="s-tete__textes"><p class="t-surtitre">Semaine du 7 décembre</p><h1 class="s-tete__titre">Chez {P("robert")}</h1></div>
  {lecture_famille()}
</header>
<main class="ecran-corps">
  <h2 class="t-fort">Personne n'a encore pris (2)</h2>
  <article class="s-carte">
    <div class="s-tache__haut"><span class="s-statut s-statut--personne">{I("cercle-vide")}Personne</span><span class="t-note">Jeu. 10, 10 h</span></div>
    <h3 class="s-tache__titre">Pharmacie : renouveler l'ordonnance</h3>
    <button type="button" class="s-btn s-btn--engagement s-btn--plein">Je m'en occupe</button>
  </article>
  <article class="s-carte">
    <div class="s-tache__haut"><span class="s-statut s-statut--personne">{I("cercle-vide")}Personne</span><span class="t-note">Sam. 12, 9 h 30</span></div>
    <h3 class="s-tache__titre">Emmener {P("robert")} chez le coiffeur</h3>
    <button type="button" class="s-btn s-btn--secondaire s-btn--plein">Je m'en occupe</button>
  </article>
  <h2 class="t-fort">En attente (1)</h2>
  <article class="s-carte">
    <div class="s-tache__haut"><span class="s-statut s-statut--attente">{I("demi-cercle")}En attente</span><span class="t-note">Dim. 6, 12 h</span></div>
    <h3 class="s-tache__titre">Déjeuner chez {P("antoine")}</h3>
    <p class="t-doux">{P("robert")} n'a pas encore répondu.</p>
  </article>
  <h2 class="t-fort">Pris en charge</h2>
  <ul class="s-carte" role="list" style="gap:0;padding-block:var(--espace-2)">
    <li class="s-pris">{I("coche-pleine")}<span><b>Mardi</b>, courses, {P("antoine")}</span></li>
    <li class="s-pris">{I("coche-pleine")}<span><b>Mercredi</b>, appel du soir, {P("alyah")}</span></li>
    <li class="s-pris">{I("coche-pleine")}<span><b>Jeudi</b>, atelier jardin, {P("maxime")}</span></li>
  </ul>
  <a class="s-btn s-btn--secondaire s-btn--plein" href="aidant-depense.html">{I("euro")}J'ai payé pour Robert</a>
</main>
{nav(NAV_FAMILLE, "accueil")}
""")

# Mois de décembre 2026 : le 1er est un mardi
MANQUE = {10, 12, 19, 31}
PRIS = {1, 2, 3, 5, 6, 8, 9, 11, 13, 15, 16, 17, 20, 22, 23, 24, 25, 26, 27, 29, 30}
cases = ['<span aria-hidden="true"></span>']
for d in range(1, 32):
    cls = "s-jour"
    lab = f"{d} décembre"
    mark = ""
    if d == 5:
        cls += " s-jour--aujourdhui"; lab += ", aujourd'hui"
    if d == 10:
        cls += " s-jour--choisi"
    if d in MANQUE:
        mark = '<span class="s-jour__manque" aria-hidden="true">!</span>'; lab += ", il manque quelqu'un"
    elif d in PRIS:
        mark = '<span class="s-jour__marque" aria-hidden="true"></span>'; lab += ", tout est pris en charge"
    cur = ' aria-pressed="true"' if d == 10 else ' aria-pressed="false"'
    cases.append(f'<button type="button" class="{cls}" aria-label="{lab}"{cur}>{d}{mark}</button>')
grille = "\n      ".join(cases)
page("aidant-planning.html", "Planning", "famille", description="Aidant : le mois, et les jours où il manque quelqu'un", corps=f"""
<header class="s-tete">
  <div class="s-tete__textes"><p class="t-surtitre">Planning de Robert</p><h1 class="s-tete__titre">Décembre 2026</h1></div>
  {lecture_famille()}
</header>
<main class="ecran-corps">
  <div class="s-mois__entete">
    <a class="s-retour" href="#">{I("gauche")}Nov.</a>
    <a class="s-retour" href="#" style="padding:0 var(--espace-1) 0 var(--espace-3)">Janv.{I("droite")}</a>
  </div>
  <div class="s-mois__grille" role="group" aria-label="Décembre 2026">
      <span class="s-mois__jsem" aria-hidden="true">L</span><span class="s-mois__jsem" aria-hidden="true">M</span><span class="s-mois__jsem" aria-hidden="true">M</span><span class="s-mois__jsem" aria-hidden="true">J</span><span class="s-mois__jsem" aria-hidden="true">V</span><span class="s-mois__jsem" aria-hidden="true">S</span><span class="s-mois__jsem" aria-hidden="true">D</span>
      {grille}
  </div>
  <p class="s-legende"><span><span class="s-jour__marque" aria-hidden="true"></span>Tout est pris en charge</span><span><span class="s-jour__manque" aria-hidden="true" style="display:inline-block;text-align:center">!</span>Il manque quelqu'un</span></p>
  <section class="s-carte" aria-labelledby="t-jour">
    <h2 class="t-titre-2" id="t-jour">Jeudi 10 décembre</h2>
    <ul class="pile-2" role="list">
      <li class="s-pris"><span class="s-statut s-statut--personne" style="padding:2px;min-height:0">{I("cercle-vide")}<span class="sr-only">Personne</span></span><span><b>10 h</b>, Pharmacie, personne</span></li>
      <li class="s-pris">{I("coche-pleine")}<span><b>13 h 30</b>, Atelier jardin, {P("maxime")}</span></li>
      <li class="s-pris">{I("coche-pleine")}<span><b>18 h</b>, Appel, {P("alyah")}</span></li>
    </ul>
    <button type="button" class="s-btn s-btn--engagement s-btn--plein">Pharmacie : je m'en occupe</button>
  </section>
</main>
{nav(NAV_FAMILLE, "planning")}
""")

SEG_SORTIES = lambda actif: f"""<nav class="s-segments" aria-label="Activités">
    <a class="s-segment" href="aidant-activites.html"{' aria-current="page"' if actif == 'avenir' else ''}>À venir</a>
    <a class="s-segment" href="aidant-journal.html"{' aria-current="page"' if actif == 'nouvelles' else ''}>Journal</a>
  </nav>"""

page("aidant-activites.html", "Activités près de Robert", "famille", barre="foret", description="Aidant : on propose une activité, Robert choisit", corps=f"""
<header class="s-tete s-tete--foret">
  <div class="s-tete__textes"><p class="t-surtitre">Lyon 3e, cette semaine</p><h1 class="s-tete__titre">Activités près de {P("robert")}</h1></div>
  {lecture_famille()}
</header>
<main class="ecran-corps">
  {SEG_SORTIES("avenir")}
  <article class="s-carte s-carte--media">
    <img class="s-carte__photo" src="../img/activites/the-dansant.jpg" alt="Deux femmes dansent au bal du quartier">
    <div class="s-carte__corps">
      <h2 class="s-carte__titre">Thé dansant</h2>
      <ul class="pile-2" role="list">
        <li class="s-info">{I("calendrier")}<span>Dimanche 13 décembre, 15 h</span></li>
        <li class="s-info">{I("lieu")}<span>Salle des fêtes, à 600 m</span></li>
        <li class="s-info">{I("accessible")}<span>Plain-pied, chaises, gratuit</span></li>
      </ul>
      <p class="t-note" style="color:var(--c-encre-douce)">Proposé par le CCAS, contact : {P("terence")}</p>
      <button type="button" class="s-btn s-btn--principal s-btn--plein">Proposer à Robert</button>
    </div>
  </article>
  <article class="s-carte">
    <h2 class="s-carte__titre">Belote au club</h2>
    <p>Mardi 14 h, {P("pierre")} y va déjà.</p>
    <button type="button" class="s-btn s-btn--secondaire s-btn--plein">Proposer à Robert</button>
  </article>
</main>
{nav(NAV_FAMILLE, "activites")}
""")

def evt(icone, quoi, detail, source):
    """Une ligne du journal : ce qu'a vécu Robert, et qui l'a noté."""
    return (f'<li class="s-evt"><span class="s-evt__icone">{I(icone)}</span><span class="s-evt__textes">'
            f'<b>{quoi}</b><span>{detail}</span><span class="t-note">{source}</span></span></li>')


page("aidant-journal.html", "Journal de Robert", "famille", barre="foret", description="Aidant : tout ce qu'a vécu Robert, visites, appels, rendez-vous, courses et activités", corps=f"""
<header class="s-tete s-tete--foret">
  <div class="s-tete__textes"><p class="t-surtitre">Tout ce qu'il a vécu</p><h1 class="s-tete__titre">Journal de {P("robert")}</h1></div>
  {lecture_famille()}
</header>
<main class="ecran-corps">
  {SEG_SORTIES("nouvelles")}
  <a class="s-carte s-carte--sauge s-carte--lien" href="aidant-carnet.html">{I("journal")}<span style="flex:1"><b>Le carnet de novembre est prêt</b><br><span class="t-doux">Photos, nouvelles et messages du mois</span></span>{I("droite")}</a>
  <h2 class="s-journal-jour">Aujourd'hui, sam. 5</h2>
  <ul class="s-evts" role="list">
    {evt("telephone", "Appel avec Kate", "20 minutes, 10 h 15", "Noté par " + P("kate"))}
  </ul>
  <h2 class="s-journal-jour">Vendredi 4</h2>
  <ul class="s-evts" role="list">
    {evt("courses", "Courses livrées", "Supermarché du quartier, 38 €", "Noté par " + P("antoine"))}
    {evt("personne", "Visite de Pierre", "Le café de l'après-midi, 16 h", "Noté par " + P("pierre"))}
  </ul>
  <h2 class="s-journal-jour">Jeudi 3</h2>
  <article class="s-carte s-carte--media">
    <img class="s-carte__photo" src="../img/activites/atelier-jardin.jpg" alt="À l'atelier jardin, l'animatrice montre un geste à deux participantes">
    <div class="s-carte__corps s-presence">
      <span class="s-statut s-statut--ok">{I("coche-pleine")}Robert est venu</span>
      <h3 class="t-titre-2">Atelier jardin, 14 h</h3>
      <p class="t-note">Photo envoyée par le Jardin partagé du quartier</p>
      <p class="s-citation">« Il a planté les bulbes de tulipes avec Mme Roux. Très en forme ! »</p>
    </div>
  </article>
  <h2 class="s-journal-jour">Mercredi 2</h2>
  <ul class="s-evts" role="list">
    {evt("calendrier", "Rendez-vous chez le médecin traitant", "Accompagné par Antoine, ordonnance renouvelée", "Noté par " + P("antoine"))}
  </ul>
  <h2 class="s-journal-jour">Dimanche 29 novembre</h2>
  <article class="s-carte s-presence">
    <span class="s-statut s-statut--neutre">{I("cercle-vide")}Pas venu cette fois</span>
    <h3 class="t-titre-2">Thé dansant, 15 h</h3>
    <p class="t-note">Message de {P("terence")}, CCAS</p>
    <p>On lui garde une place dimanche prochain.</p>
  </article>
</main>
{nav(NAV_FAMILLE, "activites")}
""")

def msg(qui, corps, heure, moi=False, suite=False):
    """Un message du fil. `suite` : même auteur que le précédent, sans avatar ni nom répétés."""
    avatar = "" if moi else (f'<span class="s-msg__avatar" aria-hidden="true"></span>' if suite else
                             f'<img class="s-avatar s-msg__avatar" src="../img/portraits/{qui}.jpg" alt="">')
    tete = "" if suite else (f'<span class="s-bulle__tete"><span class="s-bulle__auteur">{"Moi" if moi else P(qui)}</span>'
                             f'<span class="s-bulle__heure">{heure}</span></span>')
    cls = "s-msg" + (" s-msg--moi" if moi else "") + (" s-msg--suite" if suite else "")
    return f'<li class="{cls}">{avatar}<div class="s-bulle">{tete}{corps}</div></li>'


def jour(texte):
    return f'<li class="s-fil__jour"><span>{texte}</span></li>'


page("aidant-cercle.html", "Le cercle de Robert", "famille", description="Aidant : le fil de tout le cercle, avec Robert, ses photos et le carnet du mois", corps=f"""
<header class="s-tete s-tete--colonne s-tete--compacte">
  <div class="s-tete__ligne">
    <div class="s-tete__textes"><h1 class="s-tete__titre">Le cercle de {P("robert")}</h1></div>
    {lecture_famille()}
  </div>
  <div class="s-segments s-segments--fin" role="group" aria-label="Choisir la conversation">
    <button type="button" class="s-segment" aria-pressed="true">Tout le cercle</button>
    <button type="button" class="s-segment" aria-pressed="false">Les enfants</button>
  </div>
</header>
<main class="ecran-corps s-fil-corps" data-fil>
  <p class="s-fil__info">{I("groupe", "icone--petite")}Robert lit cette conversation</p>
  <ol class="s-fil" role="list">
    {jour("Mardi 1er décembre")}
    <li class="s-fil__evenement" id="carnet">
      <a class="s-carnet" href="aidant-carnet.html">
        <span class="s-carnet__images" aria-hidden="true">
          <img src="../img/activites/atelier-jardin.jpg" alt=""><img src="../img/activites/the-dansant.jpg" alt=""><img src="../img/activites/belote.jpg" alt="">
        </span>
        <span class="s-carnet__texte"><span class="t-surtitre">Fin du mois</span>
          <b class="s-carnet__titre">Le carnet de novembre est prêt</b>
          <span class="t-note">6 activités, 14 visites, 23 messages et 9 photos de ce fil.</span></span>
        <span class="s-carnet__ouvrir">{I("journal")}Ouvrir le carnet</span>
      </a>
    </li>
    {jour("Jeudi 3 décembre")}
    {msg("maxime", '<span class="s-bulle__photos s-bulle__photos--1"><img src="../img/activites/atelier-jardin.jpg" alt="L’atelier jardin de jeudi"></span><span class="s-bulle__texte">Il a planté les tulipes, il était ravi.</span><span class="s-bulle__carnet">' + I("journal", "icone--petite") + 'Dans le carnet de décembre</span>', "16 h 20")}
    {jour("Aujourd'hui")}
    {msg("kate", '<span class="s-bulle__texte">Papa, tu as aimé le jardin ?</span>', "10 h 02")}
    {msg("robert", '<span class="s-vocal"><button type="button" class="s-vocal__lire" aria-label="Écouter le message vocal de Robert, 24 secondes">' + I("lire-plein") + '</button><span class="s-vocal__onde" aria-hidden="true"></span><b>0:24</b></span>', "10 h 15")}
    {msg("maxime", '<span class="s-bulle__texte">Je l\'emmène jeudi prochain aussi !</span>', "10 h 40")}
    {msg("antoine", '<span class="s-bulle__texte">Super. Je prends les courses mardi.</span>', "10 h 41", moi=True)}
    {msg("antoine", '<span class="s-bulle__photos s-bulle__photos--2"><img src="../img/activites/belote.jpg" alt="La belote du mardi au club"><img src="../img/activites/peche.jpg" alt="Robert à la pêche, l\'été dernier"></span><span class="s-bulle__texte">Deux photos pour le carnet.</span><span class="s-bulle__carnet">' + I("journal", "icone--petite") + 'Dans le carnet de décembre</span>', "10 h 42", moi=True, suite=True)}
  </ol>
</main>
<form class="ecran-pied s-saisie" onsubmit="return false">
  <div class="s-saisie__champ">
    <button type="button" class="s-saisie__outil">{I("photo")}Photo</button>
    <label class="sr-only" for="msg">Écrire au cercle</label>
    <input id="msg" type="text" placeholder="Écrire au cercle…" autocomplete="off">
  </div>
  <button type="button" class="s-saisie__rond s-saisie__dicter">{I("micro")}Dicter</button>
  <button type="submit" class="s-saisie__rond s-saisie__envoyer">{I("envoyer")}Envoyer</button>
</form>
{nav(NAV_FAMILLE, "cercle")}
""")


EQ = [("antoine", "Antoine", 14, 180, 1), ("kate", "Kate", 4, 140, 2), ("maxime", "Maxime", 6, 25, 3),
      ("alyah", "Alyah", 5, 20, 4), ("camille", "Camille", 7, 60, 5), ("pierre", "Pierre", 6, 0, 6),
      ("massi", "Massi", 8, 0, 7)]


def jauge(cle, unite, titre):
    parts = "".join(
        f'<span class="s-jauge__part" data-aidant="{k}" style="--part:{v[2] if cle == "h" else v[3]};--couleur:var(--c-aidant-{v[4]})"></span>'
        for v in EQ for k in [v[0]] if (v[2] if cle == "h" else v[3]) > 0)
    tot = sum(v[2] if cle == "h" else v[3] for v in EQ)
    lu = ", ".join(f"{v[1]} {v[2] if cle == 'h' else v[3]}{unite}" for v in EQ if (v[2] if cle == "h" else v[3]) > 0)
    return parts, tot, lu


ph, th, lh = jauge("h", " h", "Temps")
pe, te, le_ = jauge("e", " €", "Argent")
puces = '<button type="button" class="s-puce" data-equite="" aria-pressed="true">Tout le cercle</button>' + "".join(
    f'<button type="button" class="s-puce" data-equite="{k}" aria-pressed="false"><span class="s-puce__pastille" style="--pastille:var(--c-aidant-{c})" aria-hidden="true"></span><span class="s-puce__nom">{n}</span></button>'
    for k, n, h, e, c in EQ)
SEG_EQ = lambda actif: f"""<nav class="s-segments" aria-label="Période">
    <a class="s-segment" href="aidant-equite.html"{' aria-current="page"' if actif == 'mois' else ''}>Ce mois-ci</a>
    <a class="s-segment" href="aidant-equite-annee.html"{' aria-current="page"' if actif == 'an' else ''}>Sur 1 an</a>
  </nav>"""

page("aidant-equite.html", "Équité ce mois-ci", "famille", description="Aidant : deux jauges, une part par personne", corps=f"""
<header class="s-tete">
  <div class="s-tete__textes"><p class="t-surtitre">Équité, ce mois-ci</p><h1 class="s-tete__titre">Décembre, pour {P("robert")}</h1></div>
  {lecture_famille()}
</header>
<main class="ecran-corps" data-jauges>
  {SEG_EQ("mois")}
  <section class="s-carte" aria-labelledby="t-temps">
    <h2 class="rangee t-fort" id="t-temps" style="gap:var(--espace-2)">{I("horloge")}Temps donné</h2>
    <p class="s-chiffre" data-valeur="h" aria-live="polite">{th} h</p>
    <div class="s-jauge" data-jauge="h" role="img" aria-label="Temps donné : {lh}">{ph}</div>
    <p class="t-note" data-sous="h" style="color:var(--c-encre)">Les plus présents : Antoine 14 h, Massi 8 h, Camille 7 h.</p>
  </section>
  <section class="s-carte" aria-labelledby="t-argent">
    <h2 class="rangee t-fort" id="t-argent" style="gap:var(--espace-2)">{I("euro")}Argent avancé</h2>
    <p class="s-chiffre" data-valeur="e" aria-live="polite">{te} €</p>
    <div class="s-jauge" data-jauge="e" role="img" aria-label="Argent avancé : {le_}">{pe}</div>
    <p class="t-note" data-sous="e" style="color:var(--c-encre)">Les plus gros montants : Antoine 180 €, Kate 140 €, Camille 60 €.</p>
  </section>
  <div class="s-puces" role="group" aria-label="Voir la part d'une personne">{puces}</div>
</main>
{nav(NAV_FAMILLE, "equite")}
""")

H = [39, 39, 43, 43, 52, 66, 68, 57, 50, 53, 47, 50]
E = [346, 318, 370, 400, 445, 512, 600, 535, 408, 430, 434, 425]
MOIS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]


def barres(vals, unite, ident, titre):
    mx = max(vals)
    b = "".join(f'<span class="s-barres__b{" s-barres__b--courant" if i == 11 else ""}" style="--h:{round(v / mx * 100)}%"></span>' for i, v in enumerate(vals))
    l = "".join(f"<span>{m[0].upper()}</span>" for m in MOIS)
    rows = "".join(f"<tr><th scope=\"row\">{m}</th><td>{v}{unite}</td></tr>" for m, v in zip(MOIS, vals))
    pic = MOIS[vals.index(mx)]
    return f"""<section class="s-carte" aria-labelledby="{ident}">
    <h2 class="rangee t-fort" id="{ident}" style="gap:var(--espace-2)">{I("horloge" if unite == " h" else "euro")}{titre}</h2>
    <div aria-hidden="true"><div class="s-barres">{b}</div><div class="s-barres__mois">{l}</div></div>
    <table class="sr-only"><caption>{titre}, 2026</caption>{rows}</table>
    <p class="t-note" style="color:var(--c-encre)">Mois le plus {'chargé' if unite == ' h' else 'cher'} : {pic} ({mx}{unite}). Décembre est en noir.</p>
  </section>"""


page("aidant-equite-annee.html", "Équité sur 1 an", "famille", description="Aidant : temps et argent, mois par mois", corps=f"""
<header class="s-tete">
  <div class="s-tete__textes"><p class="t-surtitre">Équité, sur 1 an</p><h1 class="s-tete__titre">Tout le cercle</h1></div>
  {lecture_famille()}
</header>
<main class="ecran-corps">
  {SEG_EQ("an")}
  <p class="s-carte s-carte--sauge t-fort" style="text-align:center">En 2026 : {sum(H)} h et {sum(E):,} €</p>
  {barres(H, " h", "t-h", "Heures par mois")}
  {barres(E, " €", "t-e", "Euros par mois")}
</main>
{nav(NAV_FAMILLE, "equite")}
""".replace("5,223", "5 223"))

page("aidant-depense.html", "J'ai payé pour Robert", "famille", description="Aidant : saisir une dépense, gros clavier, quatre choix", corps=f"""
<header class="s-tete s-tete--colonne">
  <div class="s-tete__haut"><a class="s-retour" href="aidant-accueil.html">{I("gauche")}Retour</a>{lecture_famille()}</div>
  <h1 class="s-tete__titre">J'ai payé pour {P("robert")}</h1>
</header>
<main class="ecran-corps">
  <div class="s-champ">
    <label for="montant">Combien ?</label>
    <input id="montant" type="text" inputmode="decimal" value="35,00 €" autocomplete="off">
  </div>
  <div class="s-champ">
    <p class="s-champ__libelle" id="t-pourquoi">Pour quoi ?</p>
    <div class="s-choix" data-choix role="group" aria-labelledby="t-pourquoi">
      <button type="button" aria-pressed="true">{I("pharmacie")}Pharmacie</button>
      <button type="button" aria-pressed="false">{I("courses")}Courses</button>
      <button type="button" aria-pressed="false">{I("transport")}Transport</button>
      <button type="button" aria-pressed="false">{I("sortie")}Activité</button>
    </div>
  </div>
  <button type="button" class="s-btn s-btn--secondaire s-btn--plein">{I("photo")}Photographier le ticket</button>
  <p class="t-doux">Tout le cercle voit le montant. Robert aussi.</p>
</main>
<div class="ecran-pied">
  <button type="button" class="s-btn s-btn--principal s-btn--plein">{I("coche")}Enregistrer 35 €</button>
</div>
""")

page("aidant-carnet.html", "Le carnet de novembre", "famille", barre="foret", description="Aidant : le carnet du mois, PDF, impression ou papier par la poste", corps=f"""
<header class="s-tete s-tete--foret s-tete--colonne">
  <div class="s-tete__haut"><a class="s-retour" href="aidant-journal.html">{I("gauche")}Retour</a>{lecture_famille()}</div>
  <div class="s-tete__textes"><p class="t-surtitre">Fin du mois</p><h1 class="s-tete__titre">Le carnet de novembre</h1></div>
</header>
<main class="ecran-corps">
  <figure class="s-carte" aria-label="Aperçu du carnet">
    <div class="rangee rangee--entre"><p class="t-titre-2">Le novembre<br>de Robert</p><img src="{LOGO}simone-symbole-seul.svg" alt="" width="40" height="40"></div>
    <div class="s-journal__mosaique">
      <img src="../img/activites/atelier-jardin.jpg" alt="Atelier jardin">
      <div><img src="../img/activites/belote.jpg" alt="Partie de cartes au parc"><img src="../img/activites/peche.jpg" alt="Robert à la pêche, l’été dernier"></div>
    </div>
    <figcaption class="t-note" style="color:var(--c-encre)"><b>6 activités, 14 visites, 23 messages.</b> « Le jardin, c'était le meilleur moment du mois. » {P("robert")}</figcaption>
  </figure>
  <p class="t-doux">Les photos des activités, les nouvelles et les messages du mois, réunis. Robert et la famille relisent avant.</p>
  <button type="button" class="s-btn s-btn--principal s-btn--plein">{I("telecharger")}Télécharger le PDF</button>
  <button type="button" class="s-btn s-btn--secondaire s-btn--plein">{I("imprimer")}Imprimer</button>
  <a class="s-encart" href="aidant-formules.html"><span class="s-etiquette">Famille+</span><span>Le carnet imprimé chaque mois, chez Robert et tout son cercle</span></a>
</main>
{nav(NAV_FAMILLE, "activites")}
""")

page("aidant-formules.html", "Formules", "famille", description="Aidant : choisir sa formule, Simone ou Famille+", corps=f"""
<header class="s-tete s-tete--colonne">
  <div class="s-tete__haut"><a class="s-retour" href="aidant-carnet.html">{I("gauche")}Retour</a>{lecture_famille()}</div>
  <div class="s-tete__textes"><p class="t-surtitre">Abonnement pour Robert</p><h1 class="s-tete__titre">Choisir une formule</h1></div>
</header>
<main class="ecran-corps">
  <section class="s-carte" aria-labelledby="f-simone">
    <div class="rangee rangee--entre"><h2 class="t-titre-2" id="f-simone">Simone</h2><span class="s-statut s-statut--ok">{I("coche-pleine")}Ta formule</span></div>
    <p class="s-formule__prix">6,99 € <small>/ mois</small></p>
    <p class="t-note" style="color:var(--c-encre)">ou 69 € par an. Par aîné. 30 jours d'essai.</p>
    <ul class="s-coches" role="list">
      <li>{I("coche")}Membres illimités</li>
      <li>{I("coche")}Planning partagé, « Je m'en occupe »</li>
      <li>{I("coche")}Équité : temps et argent</li>
      <li>{I("coche")}Dictée et récap vocal pour Robert</li>
      <li>{I("coche")}Inscription aux activités</li>
    </ul>
    <p class="t-note" style="color:var(--c-encre)">Partagé à trois frères et sœurs : environ 2,30 € chacun.</p>
  </section>
  <section class="s-carte s-carte--jour" aria-labelledby="f-plus">
    <span class="s-etiquette">Le cœur de l'offre</span>
    <h2 class="t-titre-2" id="f-plus">Famille+</h2>
    <p class="s-formule__prix">11,99 € <small>/ mois</small></p>
    <p class="t-note" style="color:var(--c-encre)">ou 119 € par an. Tout Simone, et en plus :</p>
    <ul class="s-coches" role="list">
      <li>{I("coche")}Le carnet du mois imprimé, posté chez Robert et chez tout son cercle</li>
      <li>{I("coche")}Activités Made by Simone incluses</li>
      <li>{I("coche")}Plusieurs parents suivis</li>
      <li>{I("coche")}Photos gardées sans limite</li>
    </ul>
    <button type="button" class="s-btn s-btn--principal s-btn--plein">Passer à Famille+</button>
  </section>
  <p class="t-doux">Ta mairie participe ? Les habitants ont 30 % de réduction sur Simone.</p>
</main>
""")

print("Écrans construits :", len(list(SORTIE.glob("*.html"))))
