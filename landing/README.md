# Landing page Simone

Page de présentation de Simone, en HTML et CSS statiques, sans build ni dépendance. Elle suit le design system de la marque : `docs/marque/simone-design-system.md`.

## Ce qu'elle contient

- Un hero avec le titre, la signature « L'appli de gestion des aînés » et les deux boutons App Store et Google Play. Les boutons ne mènent nulle part tant que l'appli n'est pas publiée : ils sont marqués « Bientôt » et `aria-disabled`.
- Le fonctionnement en quatre étapes, les trois cibles (aînés, familles, structures) et un appel final.
- Un bouton « Grand texte » (taille de base 32 px, cibles de 96 px), gardé d'une visite à l'autre.

## Voir la page en local

Ouvre `landing/index.html` dans un navigateur, ou sers le dossier : `npx serve landing`.

## Brancher les boutons des stores

Les badges sont les badges officiels en français (`img/badge-app-store-fr.png`, `img/badge-google-play-fr.png`), sans retouche, conformément aux règles d'Apple et de Google. Quand l'appli est publiée, remplace dans `index.html` chaque `<a class="badge" role="link" aria-disabled="true" ...>` par un lien `href` vers la fiche du store, retire `role`, `aria-disabled` et la note sous les badges.

La photo du hero (`img/hero-gouter.jpg`, Unsplash, 2400 px) et les portraits du cercle (`img/cercle/`) sont ceux du pitch deck.

Logo : logotype A6 (`img/logo-clair.svg`) sur fond clair, monochrome papier (`img/logo-sombre.svg`) sur fond forêt, selon `docs/marque` et les règles d'usage du logo. Jamais l'icône à côté du logotype. Deux thèmes : clair et sombre (fond forêt profond, textes papier), choisis selon le système puis par le bouton lune de l'en-tête.

Reste à fournir avant la mise en ligne : une adresse de contact pour les structures, les pages mentions légales et confidentialité, l'adresse de la landing sur tenkko.

## Mise en ligne sur tenkko

Aujourd'hui `https://vca.tenkko.fr/` sert l'app Flutter (`apps/mobile`, voir `docs/deploiement.md`). La landing n'y est pas encore. Le choix de l'adresse est à trancher avant la mise en ligne.

Fichiers à servir : tout le dossier `landing/`, tel quel. Dans un bloc Caddy, avec un dossier copié sur le serveur :

```
root * /opt/vibecodingarena/landing
file_server
```

Les fichiers de `/opt` appartiennent à root : la copie et le rechargement de Caddy demandent `sudo`, comme pour l'app.

## Crédits

Photos Unsplash (licence Unsplash) : Sergiu Vălenaș, Kylli Kittus, alexandr Kornienko. Polices : Garet (Type Forward, gratuite), Atkinson Hyperlegible Next (OFL), en sous-ensemble latin.
