# Design system Simone

Ce dossier rassemble la référence visuelle et ergonomique commune aux trois interfaces (`apps/mobile`, `apps/aine` et `apps/web`). Consulte ces deux documents avant d'écrire ou de modifier un écran afin que toute l'équipe code l'interface de la même manière.

## Contenu du dossier

- [`simone-design-system.md`](simone-design-system.md) : tokens (couleurs, typographie, espacements, rayons, bordures), règles d'accessibilité WCAG 2.2, `ColorScheme` et `ThemeData` Material 3 prêts pour Flutter, et correspondance des composants Simone avec les widgets Flutter.
- [`simone-planches.pdf`](simone-planches.pdf) : les 20 planches visuelles de référence (identité, palette, typographie, parcours aîné, parcours aidants, calendrier, jauge d'équité, vie sociale et espace partenaires).

## Règles clés pour coder l'UI dans Flutter

1. **Thématise Material 3 au lieu de redessiner les widgets.** Configure le `ThemeData` avec les rôles `ColorScheme` définis dans `simone-design-system.md` et désactive la couleur dynamique (`DynamicColorBuilder`).
2. **Applique les trois thèmes de taille et les trois thèmes de couleur.**
   - Tailles : `famille` (cibles 56 px, corps 20 px), `senior` (cibles 84 px, corps 26 px) et `grand` (cibles 96 px, corps 32 px).
   - Couleurs : clair, sombre et contraste élevé.
3. **Respecte la règle 60 / 30 / 10.**
   - Fonds `papier` (`#F6F1E7`) et `carte` (`#FFFCF6`), cartes tenues par une bordure `encre` de 3 px sans aucune ombre (`elevation: 0`).
   - Structure et boutons principaux en `foret` (`#2F6B4F`) et `foret-profond` (`#24543E`), aplats doux en `sauge-fond` (`#DCE7D6`).
   - Un seul bouton d'engagement `action` terracotta (`#A84B26`, « Je m'en occupe ») par écran.
4. **Protège la lisibilité et le contraste.** N'utilise jamais `terracotta` ni `sauge` pour du texte courant. Un statut combine toujours une forme, un mot et une couleur, jamais la couleur seule.
5. **Respecte les polices.** Utilise `Garet` (Heavy 800 et Book 400) pour les titres, et `Atkinson Hyperlegible Next` pour le texte et l'interface.
6. **Soigne l'accessibilité et le ton éditorial.**
   - Souligne chaque prénom (3 px) pour ouvrir la fiche « Qui est-ce ? ».
   - Place un bouton « Écouter » sur chaque écran important.
   - Emploie le vouvoiement côté aîné et le tutoiement côté famille, en suivant les tableaux « Dire / Éviter » de `simone-design-system.md` et le vocabulaire de [`../glossary.md`](../glossary.md).
