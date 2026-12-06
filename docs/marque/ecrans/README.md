# Simone : les écrans de l'app, design figé

Version 1 du 6 décembre 2026. Ce dossier sort des planches les vues de l'app, les retravaille avec le design system v4 (calé sur Material 3 pour Flutter) et le logo validé le 6 décembre, et les monte dans un vrai format de téléphone (390 × 844, iPhone 14 et suivants).

Ouvrir `index.html` dans un navigateur (par un petit serveur local, voir plus bas) : tous les écrans y sont, dans un cadre de téléphone, cliquables.

## Ce qu'il y a dedans

| Dossier | Contenu |
| --- | --- |
| `index.html` | La galerie : 20 vues des 18 écrans (deux écrans montrés avec un paramètre) et 3 variantes de thème, dans un cadre de téléphone, avec un sélecteur de thème. |
| `ecrans/` | Un fichier HTML par écran. Pages statiques, sans framework, lisibles telles quelles. |
| `styles/tokens.css` | Les tokens du design system, recopiés en variables CSS (le DS, `docs/marque/simone-design-system.md`, fait foi ; en cas d'écart, c'est ce fichier qui a tort) : couleurs (3 thèmes), typo, espacements, rayons, bordures, et les 3 tailles (famille, senior, grand texte). |
| `styles/composants.css` | Un bloc par composant, avec en tête le widget Flutter qui le porte. Aucune valeur en dur. |
| `scripts/simone.js` | Les comportements de la maquette : fiche « Qui est-ce ? », Écouter (synthèse vocale), jauges d'équité, choix. Sans dépendance. |
| `icones/icones.svg` | Les icônes Material Symbols arrondies (licence Apache 2.0), renommées en français, en sprite SVG, chacune en contour et en plein (`-plein`). |
| `outils/` | `construire.py` reconstruit `ecrans/`. |
| `apercu-ecrans-leger.jpg` | Un montage de tous les écrans, pour un coup d'oeil sans lancer la galerie. |
| `img/`, `fonts/` | Portraits et photos d'activités des planches, polices Garet et Atkinson Hyperlegible Next. Le logo n'est pas recopié ici : les écrans lisent `docs/marque/logo/`. |

## Les écrans

Robert, l'aîné (thème senior : texte 26 px, boutons de 84 px) :

1. `robert-journee.html` : Ma journée. La date en grand, les moments du jour, Écouter ma journée.
2. `robert-activite.html` : Une activité pour vous. Une question, deux réponses, pas de menu.
3. `robert-activite.html?fiche=maxime` : la fiche « Qui est-ce ? » ouverte sur un prénom.
4. `robert-appeler.html` : Appeler. Un gros bouton vers l'aidant principal (Antoine), puis les autres proches du cercle « s'il ne répond pas » (choix d'Antoine, 6 décembre). Le prénom ouvre la fiche.
5. `robert-semaine.html` : Ma semaine, en liste, aujourd'hui encadré.
6. `robert-messages.html` : Kate vous a écrit. Écouter, répondre en parlant, envoyer une photo.
7. `robert-jour-grand.html` : mode grand texte et contraste élevé, un jour par écran.

Les aidants (thème famille : texte 20 px, cibles de 56 px) :

8. `aidant-pour-qui.html` : Pour qui, aujourd'hui ? Le choix du parent avant le tableau de bord. La roue Compte, en haut à droite, ouvre `aidant-compte.html`.
8 bis. `aidant-compte.html` : Mon compte. Profil et photo, proches et invitation, alertes (interrupteurs avec Oui ou Non écrit), taille du texte et couleurs, formule, mot de passe, données, aide, déconnexion, suppression.
9. `aidant-accueil.html` : Chez Robert. Ce qui reste à prendre, en attente, c'est pris.
10. `aidant-planning.html` : le mois, un point quand tout est pris, « ! » quand il manque quelqu'un.
11. `aidant-activites.html` : activités à venir près de Robert. On propose, Robert choisit.
12. `aidant-depense.html` : J'ai payé pour Robert.
13. `aidant-equite.html` : Équité ce mois-ci, deux jauges. `?aidant=kate` montre la part d'une personne.
14. `aidant-equite-annee.html` : Équité sur 1 an.

Vie sociale :

15. `aidant-journal.html` : Journal de Robert. Toute son activité, jour par jour : appels, visites, courses, rendez-vous et activités (choix d'Antoine, 6 décembre). Les activités envoient la photo et disent s'il est venu.
16. `aidant-cercle.html` : Le cercle de Robert, le fil « Tout le cercle » où Robert est invité. Saisie en pilule : Photo dans le champ, bouton rond Dicter qui devient Envoyer dès qu'on écrit (`?texte=...` pour le voir), posée 8 px au-dessus du dôme. Bulles compactes (texte 18 px, auteur et heure sur une ligne), photos dans les messages, qui rejoignent le carnet du mois, et carte « Le carnet de novembre est prêt » posée dans le fil à chaque fin de mois. `?defiler=carnet` ouvre le fil sur cette carte.
17. `aidant-carnet.html` : le carnet du mois, PDF ou impression.
18. `aidant-formules.html` : Simone ou Famille+.

Chaque écran accepte `?theme=clair|sombre|contraste`. `?cadre=1` ajoute la barre d'état du téléphone (galerie seulement).

## Ce qui a été tranché en passant des planches à l'app

Ces choix sont des propositions : à valider par Antoine avant de coder.

- **Vocabulaire du code** (choix d'Antoine, 6 décembre) : Planning, Activités, Journal et Carnet du mois, comme dans `docs/glossary.md`. Les planches disaient Agenda, Sorties, Nouvelles et Journal du mois.
- **Icônes Material Symbols arrondies** (choix d'Antoine, 6 décembre) : déjà dans l'esprit de Material 3, version pleine pour l'onglet choisi. Dans Flutter : `Icons.xxx_rounded`, ou le package des Material Symbols pour les icônes absentes de `Icons`.
- **Menu des aidants à 5 entrées** (choix d'Antoine, 6 décembre, l'app doit s'aligner) : Accueil, Planning, Cercle, Activités, Équité. Cercle est au centre, avec le symbole Simone en grand (60 px) sur un dôme qui dépasse de 36 px au-dessus de la barre. Le dôme et le trait de la barre forment un seul contour, reliés par deux congés arrondis (tracé dans `dome_svg`). Choisi, rien ne passe derrière le symbole (pas de halo, choix d'Antoine) : seul le libellé passe en vert et en gras. Au toucher, le symbole fait un tour (450 ms) avant le changement d'écran, sauf si le téléphone demande de réduire les animations. En Flutter, NavigationBar ne sait pas faire de dôme : il faut une barre maison (CustomPainter), qui garde la sémantique d'une barre de navigation. Les planches en avaient deux versions à 4 entrées (avec Sorties, ou avec Nouvelles et Cercle). Le Journal (toute l'activité de Robert, dont les photos et la présence envoyées par les activités) passe dans Activités (onglets « À venir » et « Journal ») : c'est la même activité, avant et après. Le carnet du mois s'ouvre depuis le Journal.
- **Menu de Robert à 4 entrées** : Journée, Activités, Messages, Appeler (la planche Vie sociale avait ajouté Messages ; le DS en disait 3). Pour tenir sur 390 px, les libellés du menu sont en 20 px gras au lieu de 26 px. Le reste de l'interface senior reste à 26 px.
- **Un seul bouton « Je m'en occupe » plein par écran** (règle du DS) : sur l'accueil, la tâche la plus proche l'a en terracotta, les suivantes en bouton secondaire.
- **Le récit est remis d'aplomb** : on est le samedi 5 décembre. L'atelier jardin du jeudi 10 est pris par Maxime partout ; les tâches sans personne sont la pharmacie (jeudi 10) et le coiffeur (samedi 12). Le Journal parle d'activités passées (jeudi 3, dimanche 29 novembre), et le carnet est celui de novembre.
- **Retour en toutes lettres** (« ‹ Retour », « ‹ Nov. ») : le DS interdit l'icône seule. Seule exception, permise par le DS : le bouton lecture rond des aidants, avec son `aria-label`.
- **Rayons 12 et 16 px** (M3 medium et large) au lieu des 14 px des planches, comme le veut le DS v4.
- **Menu du bas M3** : indicateur en pilule `foret-profond` autour de l'icône, libellé toujours visible, au lieu de la case pleine des planches.
- **Le prénom-lien est en `foret-profond`** (7,7:1 sur papier, AAA) plutôt qu'en `foret` (5,6:1, AA seulement).
- **Pas de nom Bertrand** dans l'app : l'oncle renommé Manu n'apparaît que dans la vidéo. Le cercle de l'app reste celui des planches (Antoine, Kate, Maxime, Alyah, Camille, Pierre, Massi, et Terence au CCAS).

## Accessibilité

Ratios WCAG recalculés sur les tokens (clair / sombre / contraste élevé) :

| Couple | Clair | Sombre | Contraste |
| --- | --- | --- | --- |
| Texte `encre` sur `papier` | 13,1 | 12,9 | 20,6 |
| Prénom `foret-profond` sur `papier` | 7,7 | 8,9 | 9,9 |
| Prénom sur `sauge-fond` | 6,8 | 6,6 | 9,0 |
| Texte secondaire `encre-douce` sur `carte` | 7,0 | 6,6 | 13,4 |
| Bouton principal | 8,7 | 9,3 | 10,1 |
| Bouton « Je m'en occupe » | 5,7 | 7,8 | 7,8 |
| Statuts Personne / En attente / Pris | 6,1 / 6,3 / 7,3 | 7,5 / 8,2 / 7,4 | 10,3 / 10,2 / 10,1 |
| Bordure de champ `trait-fort` | 4,1 | 3,7 | 20,6 |

Tout le texte passe AA dans les trois thèmes, et AAA pour le texte courant de l'interface senior. Deux couleurs d'aidant (`aidant-3` sauge et `aidant-6` ocre) sont sous 3:1 sur la carte en thème clair : dans la jauge, elles sont séparées par un filet, la valeur est toujours écrite en heures ou en euros, et la jauge a un texte pour les lecteurs d'écran. La couleur n'est jamais le seul repère.

Aussi dans les maquettes : `lang="fr"`, titres et zones balisés (`header`, `main`, `nav`), `aria-current` dans les menus, `aria-pressed` sur les choix, statuts en forme + mot + couleur, texte alternatif qui décrit l'action, fiche en `<dialog>` modale (focus piégé, Échap pour fermer), tailles en `rem` qui suivent le réglage du téléphone, focus visible de 3 px, `prefers-reduced-motion` respecté, espaces insécables avant `? ! : ;`.

## Passer à Flutter

Les maquettes ne sont pas du code à embarquer : c'est la référence visuelle et la nomenclature. Côté Flutter, on thématise Material 3 (DS, page « Flutter et Material 3 ») :

1. Le thème est dans `packages/dsm` (`vca_dsm`, #272) : `buildSimoneTheme(mode:, taille:)` pour les 3 modes et les tailles famille (56 / 20), senior (84 / 26), grand (96 / 32) et partenaire, avec `SimoneCouleurs` en extension. Les couleurs y sont reprises du DS.
2. Les polices de `fonts/` restent à ajouter au package (Garet Heavy en poids 800, Garet Book en 400, Atkinson Hyperlegible Next variable), une fois la licence de Garet tranchée.

| Classe CSS | Widget Flutter |
| --- | --- |
| `.ecran`, `.ecran-corps`, `.ecran-pied` | `Scaffold`, `ListView`, `bottomNavigationBar` ou `persistentFooterButtons` |
| `.s-tete`, `.s-tete--foret` | `AppBar` sur mesure (ou `SliverAppBar`), fond `primary` |
| `.s-btn--principal` | `FilledButton` |
| `.s-btn--engagement` | `FilledButton` en `tertiary`, un seul par écran |
| `.s-btn--secondaire` | `OutlinedButton`, bordure `outline` 3 px |
| `.s-ecouter` | `OutlinedButton.icon`, `StadiumBorder`, `flutter_tts` |
| `.s-lecture` | `IconButton.outlined` avec `tooltip` et `Semantics(label: 'Écouter cet écran')` |
| `.s-retour` | `TextButton.icon` « Retour » |
| `.s-prenom` | `TextButton` souligné, ou `TextSpan` + `TapGestureRecognizer`, ouvre la fiche |
| `.s-feuille` (fiche « Qui est-ce ? ») | `showModalBottomSheet`, rayon 16 en haut, poignée visible |
| `.s-carte` | `Card.outlined`, bordure `onSurface` 3 px, élévation 0 |
| `.s-statut` | `Chip` non interactif, icône de forme en `avatar` |
| `.s-nav` | `NavigationBar` M3, 80 px famille, 96 px senior |
| `.s-segments` | `SegmentedButton` |
| `.s-puce` | `FilterChip` avec pastille de couleur en `avatar` |
| `.s-choix` | `ChoiceChip` (ou `SegmentedButton` sur 2 lignes) |
| `.s-champ` | `TextField`, `OutlineInputBorder` 3 px |
| `.s-jauge` | Sur mesure : `Row` d'`Expanded(flex: part)`, `Semantics` |
| `.s-mois` | Sur mesure : `GridView` 7 colonnes, ou `table_calendar` |
| `.s-barres` | Sur mesure (`CustomPaint`) ou `fl_chart` |
| `.s-fil`, `.s-bulle` | Sur mesure : `ListView` de bulles |
| `.s-avatar` | `CircleAvatar` |

## Lancer en local

Les icônes sont dans un sprite SVG externe, que les navigateurs refusent d'ouvrir en `file://`, et les écrans lisent le logo dans `docs/marque/logo/`. Depuis `docs/marque` (et non depuis ce dossier) :

```
python3 -m http.server 8000
```

puis ouvrir http://localhost:8000/ecrans/.

## Ce qui reste à faire

- Valider les choix ci-dessus (menus, récit, Retour).
- Écrans non dessinés : réglages (thème, grand texte), ajout d'un proche, inscription, « Pas cette fois » vu par la famille, fils privés, onboarding de Robert.
- Les photos sont celles des planches (Unsplash, licence gratuite) : à remplacer par de vraies photos avant toute diffusion publique.
- Tarifs des formules : hypothèses de l'équipe, à tester.
- Tester avec VoiceOver et TalkBack.
