# Landing page Simone

Page de présentation de Simone, en HTML et CSS statiques, sans build ni dépendance. Elle suit le design system de la marque : `docs/marque/simone-design-system.md`.

## Ce qu'elle contient

- Un hero sur une grande photo, avec le titre et les deux badges App Store et Google Play. Tant que l'appli n'est pas publiée, les badges ouvrent la démo de l'appli Famille (`https://famille.tenkko.fr`) et leur texte alternatif le dit. Le bouton « Ouvrir l'appli Aîné » mène à la démo Aîné et « Ouvrir l'espace partenaire » à la démo partenaire.
- Le cercle de Robert, repris du pitch deck, le fonctionnement en trois étapes, l'équité entre aidants, les offres et une FAQ.
- Deux thèmes, clair et sombre, choisis selon le système puis par le bouton lune de l'en-tête.

## Voir la page en local

Ouvre `landing/index.html` dans un navigateur, ou sers le dossier : `npx serve landing`.

## Brancher les boutons des stores

Les badges sont les badges officiels en français (`img/badge-app-store-fr.png`, `img/badge-google-play-fr.png`), sans retouche, conformément aux règles d'Apple et de Google. Quand l'appli est publiée, remplace dans `index.html` le `href` des deux badges (aujourd'hui `https://famille.tenkko.fr`, aux deux endroits où ils apparaissent) par la fiche du store, et ajuste leur texte alternatif, qui parle aujourd'hui de la démo.

La photo du hero (`img/hero-gouter.jpg`, Unsplash, 2400 px) et les portraits du cercle (`img/cercle/`) sont ceux du pitch deck.

Logo : logotype A6 (`img/logo-clair.svg`) sur fond clair, monochrome papier (`img/logo-sombre.svg`) sur fond forêt, selon `docs/marque` et les règles d'usage du logo. Jamais l'icône à côté du logotype. Deux thèmes : clair et sombre (fond forêt profond, textes papier), choisis selon le système puis par le bouton lune de l'en-tête.

Reste à fournir avant la mise en ligne : une adresse de contact pour les structures, la page mentions légales, la page confidentialité (elle doit dire que le formulaire de contact passe par Google Forms, un service tiers qui collecte des données personnelles), l'adresse de la landing sur tenkko.

## Mise en ligne sur tenkko

La landing est servie sur `https://simone.tenkko.fr/` par le conteneur `vca-landing`, qui sert le dossier `landing/` tel quel. Les commandes sont dans `docs/deploiement.md`, section 3 bis. Le bloc Caddy est dans `deploy/Caddyfile`.

## Crédits

Photos Unsplash (licence Unsplash), reprises du pitch deck : hero (photo-1791318554903), portrait de Robert par Tom Morbey, autres portraits du cercle et photos des sections. Provenance de chaque portrait à confirmer avant la mise en ligne. Polices : Garet (Type Forward, gratuite), Atkinson Hyperlegible Next (OFL), en sous-ensemble latin.
