# Icônes d'applis Simone

Une icône par appli. Le cercle validé ne change pas : seul le fond distingue l'appli. Chaque fond est autorisé par `../regles-logo-et-icone.md` (section 6).

| Appli | Dossier | Icône | Fond |
|---|---|---|---|
| Famille | `apps/mobile` | Couleurs sur papier (icône officielle) | papier #F6F1E7 |
| Aîné | `apps/aine` | Papier sur forêt profond (contraste 7,7:1) | forêt profond #24543E |
| Partenaires | `apps/web` | Papier sur encre (contraste 13:1) | encre #1F2A2E |

Planche de comparaison : `simone-icones-apps-planche.pdf` (écran d'accueil clair et sombre, 16 à 180 px, découpes iOS, Android et web).

## Contenu

- `svg/` : les sources vectorielles, en calques nommés (`symbole` avec `arc-foret`, `arc-sauge`, `arc-terracotta`, `point-aine`, et `fond`). Cinq fichiers par appli :
  - `icone` : plein cadre, cercle à 78 % du carré ;
  - `favicon` : cercle à 88 %, pour 16 et 32 px ;
  - `maskable` : cercle à 62 %, zone sûre des icônes web ;
  - `adaptive-premier-plan` et `adaptive-monochrome` : cercle à 52 % d'un carré de 108 dp, sans fond, pour l'icône adaptive Android.
- `stores/` : `ios-1024` pour l'App Store (sans transparence) et `play-512` pour le Play Store.
- `sources/` : les scripts qui génèrent tout le reste.

Les PNG des apps (iOS, macOS, Android, web) sont déjà en place dans `apps/mobile`, `apps/aine` et `apps/web`.

## Régénérer

Il faut Python 3 avec `fonttools`, `skia-pathops`, `cairosvg` et `Pillow`, et la police Garet Heavy (`Garet-Heavy.woff2`) dans `sources/polices/` ou dans le dossier indiqué par `SIMONE_POLICES`. La licence de Garet ne permet peut-être pas de la publier ici : elle n'est donc pas dans le dépôt.

```
cd docs/marque/logo/icones-apps/sources
python3 icones_apps.py      # SVG et PNG de toutes les tailles dans sortie/
python3 icones_planche.py   # en plus : la planche HTML
```

`logo.py` construit le cercle validé (secteurs, rayons 31 à 44 sur 100, point de rayon 11, écart 8°) ; `v4.py` l'appelle avec les proportions officielles. Pour changer une échelle ou un fond, modifier `SC` ou `APPS` dans `icones_apps.py`.
