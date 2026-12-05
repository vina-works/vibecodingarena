# Landing page Simone

Page de présentation de Simone, en HTML et CSS statiques, sans build ni dépendance. Elle suit le design system de la marque : `docs/marque/simone-design-system.md`.

## Ce qu'elle contient

- Un hero avec le titre, la signature « L'appli de gestion des aînés » et les deux boutons App Store et Google Play. Les boutons ne mènent nulle part tant que l'appli n'est pas publiée : ils sont marqués « Bientôt » et `aria-disabled`.
- Le fonctionnement en quatre étapes, les trois cibles (aînés, familles, structures) et un appel final.
- Un bouton « Grand texte » (taille de base 32 px, cibles de 96 px), gardé d'une visite à l'autre.

## Voir la page en local

Ouvre `landing/index.html` dans un navigateur, ou sers le dossier : `npx serve landing`.

## Brancher les boutons des stores

Quand l'appli est publiée, remplace dans `index.html` chaque `<a class="store" role="link" aria-disabled="true" ...>` par un lien `href` vers la fiche du store, retire `role`, `aria-disabled` et la pastille « Bientôt ». Apple et Google imposent leurs badges officiels sur une page qui renvoie vers leur store : les télécharger à ce moment-là.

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
