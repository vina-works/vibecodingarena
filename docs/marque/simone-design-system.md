# Simone · Design system

*L'assistance de gestion des aînés.* Export du design system (version 4, 5 décembre 2026, calée sur Material 3 pour Flutter). Source vivante : https://claude.ai/artifact/L5mFYYYCYyNjNcxTmJaCD5

## Simone

**Simone est le nom retenu** (décision d'Antoine, 5 décembre 2026). **L'assistance de gestion des aînés.** Une app qui organise la famille autour d'un proche âgé (planning, tâches, argent, temps) et qui le fait sortir de chez lui grâce aux activités des associations et des mairies.

Ce document est une **proposition de départ** (version 1, 5 décembre 2026) pour l'équipe Vibe Coding Arena II. Il s'appuie sur le doc de l'équipe et sur l'analyse couleurs du marché. Tout ce qui est marqué **(hypothèse)** est à tester avant d'être figé. Le nom n'est pas tranché : voir la section *Le nom*.

### La promesse en une ligne

> Famileo apporte des nouvelles à Mamie. Nous, on la fait sortir de chez elle, et toute la famille sait qui s'en occupe.

On parle **vie sociale et équité familiale** : les activités, l'argent, le temps, et la participation de l'aîné. On ne parle pas santé, soins ou dépendance : c'est le terrain de Famirelay et des services à domicile.

### Les trois cibles, un seul système

| Cible | Qui | Appareil | Ce que le système lui donne |
| --- | --- | --- | --- |
| **L'aîné** | Robert, 84 ans, veuf, à domicile à Lyon, encore assez autonome pour sortir (hypothèse) | Téléphone ou tablette, souvent prêté | Texte 26 px, boutons de 84 px, une question par écran, récap vocal |
| **La famille et les aidants** | Antoine, 52 ans, son fils et aidant principal ; Kate, sa fille, à Paris ; Alyah, Maxime, Camille, Pierre, Massi, Terence (hypothèses de rôles) | Téléphone, d'une main | Texte 20 px, cibles de 48 px, statuts lisibles sans la couleur |
| **Les structures** | Animatrice d'un club, agent du CCAS, EHPAD | Ordinateur ou tablette | Les mêmes composants en mode dense, thème clair |

Deux réglages traversent toutes les cibles : le **mode grand texte** (32 px, boutons de 96 px) et le **thème contraste élevé** (noir sur blanc cassé, AAA partout). Le **thème sombre** existe pour le confort du soir, pas pour faire joli.

### Le territoire en cinq décisions

1. **Le vert forêt, pas le bleu.** 7 marques sur 12 du marché sont en bleu « confiance » et 2 apps d'aidants en indigo. Le vert forêt (`foret`, #2F6B4F) dit le dehors, le jardin, la sortie : exactement ce qu'on vend.
2. **Le papier crème, pas le blanc.** Aucun concurrent français n'a de fond chaud. `papier` (#F6F1E7) donne une sensation de carnet familial plutôt que de dossier médical.
3. **La terracotta pour s'engager.** La couleur chaude sert un seul geste : « Je m'en occupe » (`action`, #A84B26). On évite l'orange vif (#E8590C des schémas actuels), qui est la couleur de l'aide à domicile.
4. **Un titre géométrique et noir.** Garet Heavy pour les titres et le logo : compacte, un a rond, une voix à part (le serif faisait « appli générée ») ; Atkinson Hyperlegible Next pour tout le reste, une police dessinée pour la basse vision (Braille Institute).
5. **De vraies personnes qui font des choses.** Photos de gens dehors, qui rient, dansent, jouent aux cartes. Jamais de main ridée sur une canne, de lit médicalisé ou de pilulier.

Le risque identifié par l'analyse : le crème et la serif sont aussi le code des apps « famille » internationales vues sur Pinterest. C'est **le vert forêt en couleur dominante** et le symbole du cercle qui nous rendent reconnaissables. Le crème seul ne suffit pas.

### Le logo : le cercle dans le nom

Un cercle en trois arcs de même longueur (forêt, sauge, terracotta) autour d'un point, coupés droit. Le point, c'est l'aîné, au centre. Les arcs, ce sont ceux qui l'entourent, à parts égales : l'équité est dans le logo. Depuis le 6 décembre 2026, ce cercle **remplace le o de Simone**. Version principale **A6** (nom et point `foret-profond`, arcs en couleur) sur fond clair ; **monochrome papier** sur `foret-profond` pour le thème sombre. Fichiers et règles d'utilisation : [`logo/`](logo/) et [`logo/regles-logo-et-icone.md`](logo/regles-logo-et-icone.md). **(À vérifier : licence Garet pour un usage en logo, dépôt INPI.)**

### Couleurs : règles d'usage

- **60 / 30 / 10.** `papier` et `carte` occupent l'écran, `foret` et `sauge-fond` structurent, `action` ne sert qu'à l'appel à agir. Un seul bouton `action` par écran.
- **`terracotta` et `sauge` ne portent jamais de texte courant.** Elles servent au logo, aux jauges et aux grands chiffres (24 px et plus).
- **Une couleur ne dit jamais rien seule.** Chaque statut a une forme (cercle vide, demi-cercle, coche) et un mot. Les trois statuts diffèrent aussi en clarté, pas seulement en teinte.
- **Pas de texte sur photo** sans un aplat plein dessous.
- Tous les couples texte / fond sont vérifiés dans les trois thèmes : voir la section *Accessibilité*.

### Typographie

| Rôle | Famille | Pourquoi |
| --- | --- | --- |
| Titres | **Garet** Heavy et Book (Type Forward Foundry, Dafont, 100 % gratuit) | Géométrique, compacte, très noire ; choisie par Antoine le 5 décembre 2026 après un test contre Alte Haas Grotesk et Mont |
| Texte et interface | **Atkinson Hyperlegible Next** (Google Fonts, licence OFL) | Lettres faciles à distinguer (I, l, 1 ; O, 0 ; b, d), pensée pour la basse vision |

Les tailles partent de 20 px côté famille et de 26 px côté senior, et suivent le réglage de taille du téléphone (unités `rem`). Pas d'italique pour insister, pas de texte en capitales, pas de gris clair « élégant ».

### Formes et espaces

Bords francs (v2, calés sur Material 3 en v4) : rayon de 12 px pour les boutons et cartes (M3 medium), 16 px pour les feuilles et grandes cartes (M3 large), **aucune ombre**, des cartes tenues par une bordure encre de 3 px. Cibles tactiles de 56 px minimum côté famille (`cible-famille`), 84 px côté senior (`cible-senior`), 96 px en grand texte. L'objectif : un objet solide et lisible, qui ne ressemble pas à une appli générée.

### Iconographie et photo

- Icônes au trait 2 px, coins arrondis, toujours accompagnées d'un mot. **(hypothèse : jeu d'icônes Lucide ou Phosphor, à choisir.)**
- Photos : lumière naturelle, extérieur ou lieux de vie, personnes en action et en groupe, plusieurs générations. Les six photos de départ sont dans **Assets › Photos**, avec leurs auteurs dans la section *Hypothèses et crédits*.

### Composants de départ

**Bouton**, **Statut**, **Carte tâche**, **Carte activité**, **Proposition senior**, **Jauge d’équité** (une couleur par aidant), **Fiche « Qui est-ce ? »**, **Calendrier**, **Symbole**, et deux planches : **Déclinaisons** (les trois cibles côte à côte) et **Ambiance** (les photos). Ce sont des maquettes HTML : pas encore de composants React.


### Deux règles d'interface (v2)

- **Les prénoms sont des liens.** Chaque prénom est souligné (3 px) et ouvre la fiche « Qui est-ce ? » : photo ajoutée par la famille, lien (« votre petit-fils »), une phrase de contexte, bouton Appeler. On ne suppose jamais que l'aîné se souvient de qui on parle.
- **Tout s'écoute.** Chaque écran a un bouton Écouter (lecture vocale) ; côté senior, il est en toutes lettres.

Planches visuelles : https://claude.ai/artifact/CWnpsT5y87ogojLxW4zgx1

### Material 3 et Flutter

L'app est codée en **Flutter**, donc le système **reprend Material 3** (décision d'Antoine, 5 décembre 2026) : les widgets existent déjà, on ne les redessine pas, on les **thématise**. Chaque token Simone est rangé dans un rôle M3 (`primary`, `surface`, `outline`…), chaque style de texte dans l'échelle M3 (`displaySmall` à `bodySmall`), et chaque composant Simone renvoie au widget Flutter qui le porte.

Ce que Simone change à Material 3, volontairement :
- **Formes** : rayon 12 px au lieu de la pilule pour les boutons, 16 px au lieu de 28 pour les feuilles. Des bords francs.
- **Cartes** : `Card.outlined` avec une bordure `encre` de 3 px, aucune élévation, aucune ombre.
- **Tailles** : trois `ThemeData` (famille 56 px, senior 84 px, grand texte 96 px), au lieu des 40 dp des boutons M3.
- **Couleur dynamique** (Material You) désactivée : les couleurs viennent des tokens, pas du fond d'écran du téléphone.
- **Navigation** : `NavigationBar` M3, indicateur en `foret-profond` et libellé toujours visible.

Voir la carte **Material3** et la page *Flutter et Material 3* (le `ThemeData` prêt à copier).

## Le nom

**Simone est retenu** (décision d'Antoine, 5 décembre 2026). Disponibilité INPI, stores et noms de domaine : **à vérifier**.

### Pourquoi Simone

Un prénom se retient et se dit à voix haute : « Je l'ai mis dans Simone », « C'est dans Simone ». Il rend l'app chaleureuse et vient du pitch : *« Simone n'est pas un dossier, elle choisit. »*

### La règle qui répond au doute

Le doute d'Antoine : un prénom ajoute une troisième personne entre le parent et ses enfants. La réponse est une règle d'usage, pas un autre nom.

- **Simone ne parle jamais à la place de la famille.** Aucun message n'est signé Simone. C'est Antoine qui propose, Kate qui a payé, Maxime qui accompagne.
- **Simone est le lieu, pas une personne.** On dit « dans Simone », jamais « Simone vous propose ».
- **Jamais comme prénom d'exemple** dans l'interface ni dans les maquettes : l'aîné s'appelle Robert, Papa, Maman.

### Signature

*L'assistance de gestion des aînés.* Point à surveiller **(hypothèse)** : « gestion » contredit un peu « n'est pas un dossier ». Variante possible si le jury tique : *« L'appli de la famille autour de nos aînés. »*

### Pistes écartées

Tablée, Entre nous, Tour à tour : gardées en réserve si la vérification INPI bloque Simone.

## Voix et éléments de langage

On parle comme un membre de la famille qui a pris les choses en main, pas comme un service ni comme un médecin. Phrases courtes, un verbe d'action, des prénoms plutôt que des rôles.

### Quatre piliers

| Pilier | Ce qu'on dit | Exemples d'interface |
| --- | --- | --- |
| **Les activités** | On sort, on voit du monde, on a de quoi raconter | « Atelier chant jeudi à 14 h, au centre social. Il reste 4 places. » · « Papa a fait l'atelier chant mardi. Voici la photo. » |
| **L'argent** | Qui a avancé quoi, sans gêne | « Alyah a payé la pharmacie : 35 €. » · « Ce mois-ci, la famille a dépensé 212 € pour Robert. » |
| **Le temps** | Qui donne du temps, et quand | « Lundi Kate appelle, mercredi Alyah. » · « Ce mois-ci : Antoine 9 h, Kate 3 h, Alyah 4 h. » |
| **La participation de l'aîné** | L'aîné choisit, on propose | « Antoine vous propose l'atelier chant. Vous venez ? » · « Robert a dit oui. » |

### Le tutoiement **(hypothèse)**

Côté aîné : **vous**, toujours. Côté famille : **tu**, comme dans un groupe familial. À tester : certaines familles se vouvoient avec leurs parents.

### Dire, éviter

| Dire | Éviter | Pourquoi |
| --- | --- | --- |
| Kate s'occupe des courses | Tâche assignée à Kate | Des personnes, pas un logiciel de gestion |
| Personne n'a encore pris jeudi | Alerte : tâche non assignée | On signale un vide, on n'accuse personne |
| Ce mois-ci, Antoine a donné 9 h | Kate est en retard | Le compteur montre, il ne juge pas |
| Robert a dit oui | Inscription validée | L'aîné est sujet de la phrase |
| Je m'en occupe | Accepter la tâche | Un engagement personnel, à la première personne |
| Perte d'autonomie, fragilité | Dépendant, déficient, sénile | Vocabulaire du doc et des institutions |
| Aîné, proche, parent | Senior, vieux, bénéficiaire, mamie | « Mamie » appartient à la famille, pas à l'interface |

### Ce qu'on ne fait jamais

- Culpabiliser : pas de « Vous n'avez pas appelé depuis 9 jours ». Côté famille, on écrit « Personne n'a vu Robert depuis 9 jours. Qui passe cette semaine ? »
- Parler santé : pas de constantes, de médicaments ni de diagnostic dans les messages.
- Infantiliser : pas de diminutifs, pas d'exclamations en série, pas d'émojis dans l'interface senior.

## Accessibilité

L'accessibilité passe avant la modernité. Objectif : **WCAG 2.2 niveau AA partout, AAA pour le texte de l'interface senior et en contraste élevé.**

### Contrastes vérifiés

Ratios calculés avec la formule WCAG sur les valeurs exactes des tokens, le 5 décembre 2026. Texte : AA à 4,5, AAA à 7. Contrôles, icônes, focus et texte de 24 px et plus : 3 suffit (« OK »).

| Usage | Couple de tokens | Clair | Sombre | Contraste élevé |
| --- | --- | --- | --- | --- |
| Texte courant | `encre` sur `papier` | 13,1 AAA | 12,9 AAA | 20,6 AAA |
| Texte sur carte | `encre` sur `carte` | 14,4 AAA | 11,3 AAA | 21,0 AAA |
| Texte secondaire | `encre-douce` sur `papier` | 6,4 AA | 7,6 AAA | 13,2 AAA |
| Texte secondaire sur aplat sauge | `encre-douce` sur `sauge-fond` | 5,6 AA | 5,7 AA | 12,0 AAA |
| Lien, titre de section | `foret` sur `papier` | 5,6 AA | 8,9 AAA | 9,9 AAA |
| Bouton principal | `sur-foret` sur `foret-profond` | 8,7 AAA | 9,3 AAA | 10,1 AAA |
| Bouton « Je m'en occupe » | `sur-action` sur `action` | 5,7 AA | 7,8 AAA | 7,8 AAA |
| Texte d'action sur carte | `action` sur `carte` | 5,5 AA | 6,8 AA | 7,8 AAA |
| Pastille Personne | `statut-personne` sur `statut-personne-fond` | 6,1 AA | 7,5 AAA | 10,3 AAA |
| Pastille En attente | `statut-attente` sur `statut-attente-fond` | 6,3 AA | 8,2 AAA | 10,2 AAA |
| Pastille Pris en charge | `statut-ok` sur `statut-ok-fond` | 7,3 AAA | 7,4 AAA | 10,1 AAA |
| Bordure de champ (contrôle) | `trait-fort` sur `papier` | 4,1 OK | 3,7 OK | 20,6 OK |
| Grand chiffre ou logo (24 px +) | `terracotta` sur `papier` | 3,5 OK | 6,1 OK | 7,6 OK |
| Anneau de focus | `focus` sur `papier` | 13,1 OK | 10,3 OK | 20,6 OK |

Deux couleurs de marque ne passent **pas** pour du texte courant en thème clair, et c'est voulu : `terracotta` (3,5) et `sauge` (1,7 sur papier). Elles sont réservées au logo, aux jauges et aux très grands chiffres.

### Règles par cible

**L'aîné**
- Texte 26 px minimum (`senior-corps`), boutons de 84 px de haut pleine largeur (`cible-senior`), écart de 12 px entre deux boutons. Un mot sous chaque icône, menu à trois entrées toujours visible.
- Une question par écran, deux réponses au plus, écrites en entier (« Oui, je viens » / « Pas cette fois »).
- Pas de geste caché : pas de balayage, d'appui long ni de double tap. Pas de délai qui ferme l'écran.
- Tout ce qui est écrit peut être écouté (récap vocal), et tout ce qui est dit est aussi écrit.
- Pas d'animation qui bouge seule ; `prefers-reduced-motion` respecté partout.

**La famille et les aidants**
- Texte 20 px (`corps`), cibles de 56 px, actions principales en bas de l'écran (pouce).
- Statut toujours en trois signes : forme, mot, couleur.
- Chiffres d'équité affichés en heures et en euros, pas seulement en barres.

**Grand texte et contraste élevé**
- Le mode grand texte passe à 32 px et à des boutons de 96 px pleine largeur, une colonne, un jour par écran.
- Le thème contraste élevé met toutes les bordures à 2 px noires, retire les ombres et les textes sur aplat coloré.
- Les deux s'activent depuis les réglages de l'app et suivent ceux du téléphone (`prefers-contrast`, taille de texte du système).

### Pour tout le monde

- Focus clavier visible : anneau `focus` de 3 px, décalé de 2 px.
- La page reste utilisable zoomée à 200 % et en largeur 320 px.
- Chaque photo a un texte alternatif qui décrit l'action (« Deux femmes dansent au bal du quartier »).
- Formulaires : libellé visible au-dessus du champ, jamais seulement un texte d'exemple dans le champ.
- Test avec un lecteur d'écran (VoiceOver, TalkBack) avant la démo. **(hypothèse : non fait à ce stade.)**


### Mémoire qui flanche

- Chaque prénom est un lien souligné (3 px, décalé de 5 px) qui ouvre la fiche « Qui est-ce ? » : photo, lien de parenté en mots, une phrase de contexte, Appeler, Écouter, Fermer.
- On rappelle le contexte à chaque fois : « Maxime vous accompagne », jamais « il vous accompagne ».

### Tout à l'oral

- Un bouton Écouter sur chaque écran et chaque bloc qui compte. Côté senior il porte le mot « Écouter » ; côté famille, une icône lecture avec `aria-label`.
- Le texte lu est le texte affiché, dans le même ordre.

## Flutter et Material 3

L'app est en **Flutter**. Simone part donc de **Material 3** (activé par défaut depuis Flutter 3.16) et ne fait que le thématiser. Les rôles de couleur `surfaceContainer…` datent de Flutter 3.22, `CardThemeData` et `DialogThemeData` de Flutter 3.27 : vise **Flutter 3.27 ou plus** **(à vérifier par l'équipe dev sur la version installée)**.

### Les règles

1. **On ne redessine pas un widget M3 qui existe.** On le règle dans le thème. Sur mesure seulement pour la jauge d'équité, la grille du mois et les bulles du chat.
2. **Trois thèmes de taille**, pas un : famille (cibles 56 px, texte 20), senior (84 px, 26), grand texte (96 px, 32). Chacun existe en clair, sombre et contraste élevé.
3. **Pas de couleur dynamique** (`DynamicColorBuilder`) : la marque ne change pas avec le fond d'écran.
4. **On respecte la taille de texte du téléphone** (`MediaQuery.textScalerOf`) : nos tailles sont un minimum, jamais un plafond.
5. **Polices embarquées** dans `assets/fonts/` (Garet n'est pas sur Google Fonts) : Garet Heavy (poids 800), Garet Book (400), Atkinson Hyperlegible Next (variable).

### Les couleurs (thème clair)

```dart
const simoneClair = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF24543E),            // foret-profond
  onPrimary: Color(0xFFFFFFFF),          // sur-foret
  primaryContainer: Color(0xFFDCE7D6),   // sauge-fond
  onPrimaryContainer: Color(0xFF24543E),
  secondary: Color(0xFF2F6B4F),          // foret
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFF24543E), // indicateur de la NavigationBar
  onSecondaryContainer: Color(0xFFFFFFFF),
  tertiary: Color(0xFFA84B26),           // action : « Je m'en occupe »
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFFBEFD6),  // statut-attente-fond
  onTertiaryContainer: Color(0xFF7A4E00),
  error: Color(0xFF9A2F22),              // statut-personne
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFF9E3DE),
  onErrorContainer: Color(0xFF9A2F22),
  surface: Color(0xFFF6F1E7),            // papier
  onSurface: Color(0xFF1F2A2E),          // encre
  onSurfaceVariant: Color(0xFF4F5A55),   // encre-douce
  surfaceContainerLowest: Color(0xFFFFFCF6), // carte
  surfaceContainerLow: Color(0xFFFFFCF6),
  surfaceContainer: Color(0xFFF6F1E7),
  surfaceContainerHigh: Color(0xFFDCE7D6),
  surfaceContainerHighest: Color(0xFFDCE7D6),
  outline: Color(0xFF7C7466),            // trait-fort
  outlineVariant: Color(0xFFD8CFBE),     // trait
  inverseSurface: Color(0xFF1F2A2E),
  onInverseSurface: Color(0xFFF6F1E7),
  inversePrimary: Color(0xFFA8C3A0),     // sauge
  surfaceTint: Color(0xFF2F6B4F),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);
```

Les thèmes **sombre** et **contraste élevé** reprennent la même table avec les valeurs `sombre` et `contraste` de chaque token (voir *Couleurs*). Les couleurs des aidants (`aidant-1` à `aidant-7`) et des statuts vont dans une `ThemeExtension<SimoneCouleurs>`, car M3 n'a pas de rôle pour elles.

### Le thème

```dart
class SimoneTaille {
  const SimoneTaille(this.cible, this.corps, this.titre, this.nav);
  final double cible, corps, titre, nav;
  static const famille = SimoneTaille(56, 20, 32, 80);
  static const senior  = SimoneTaille(84, 26, 40, 96);
  static const grand   = SimoneTaille(96, 32, 40, 112);
}

ThemeData simoneTheme(ColorScheme cs, SimoneTaille t) {
  const r12 = BorderRadius.all(Radius.circular(12)); // rayon-m, M3 medium
  const r16 = Radius.circular(16);                   // rayon-l, M3 large
  TextStyle garet(double s, double h) =>
      TextStyle(fontFamily: 'Garet', fontWeight: FontWeight.w800, fontSize: s, height: h / s);
  TextStyle atk(double s, double h, [FontWeight w = FontWeight.w400]) =>
      TextStyle(fontFamily: 'Atkinson Hyperlegible Next', fontWeight: w, fontSize: s, height: h / s);

  final text = TextTheme(
    displaySmall: garet(44, 48),                 // titre-affiche
    headlineLarge: garet(t.titre, t.titre + 6),  // senior-titre
    headlineMedium: garet(32, 38),               // titre-1
    titleLarge: garet(24, 30),                   // titre-2
    titleMedium: atk(t.corps, t.corps * 1.4, FontWeight.w700), // corps-fort
    bodyLarge: atk(t.corps, t.corps * 1.4),      // corps, senior-corps, grand-corps
    labelLarge: atk(t.corps == 20 ? 16 : t.corps, t.corps * 1.3, FontWeight.w700), // libellé, boutons
    bodySmall: atk(14, 20),                      // note
  ).apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);

  final big = Size.fromHeight(t.cible);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: cs.surface,
    fontFamily: 'Atkinson Hyperlegible Next',
    textTheme: text,
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: big, shape: const RoundedRectangleBorder(borderRadius: r12),
      textStyle: text.labelLarge)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      minimumSize: big, foregroundColor: cs.onSurface,
      side: BorderSide(color: cs.outline, width: 3),
      shape: const RoundedRectangleBorder(borderRadius: r12),
      textStyle: text.labelLarge)),
    cardTheme: CardThemeData(
      elevation: 0, margin: EdgeInsets.zero, color: cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: r12,
        side: BorderSide(color: cs.onSurface, width: 3))),
    chipTheme: ChipThemeData(
      labelStyle: text.labelLarge, side: BorderSide(color: cs.onSurface, width: 2),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
      selectedColor: cs.primaryContainer),
    navigationBarTheme: NavigationBarThemeData(
      height: t.nav, backgroundColor: cs.surfaceContainerLowest,
      indicatorColor: cs.secondaryContainer, indicatorShape: const StadiumBorder(),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStatePropertyAll(text.labelLarge),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 28,
        color: s.contains(WidgetState.selected) ? cs.onSecondaryContainer : cs.onSurface))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: cs.surfaceContainerLowest,
      enabledBorder: OutlineInputBorder(borderRadius: const BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(color: cs.outline, width: 3)),
      focusedBorder: OutlineInputBorder(borderRadius: const BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(color: cs.onSurface, width: 4))),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: r16))),
    dialogTheme: const DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(r16))),
  );
}
```

Bouton d'engagement (un seul par écran) :

```dart
FilledButton(
  style: FilledButton.styleFrom(
    backgroundColor: Theme.of(context).colorScheme.tertiary,
    foregroundColor: Theme.of(context).colorScheme.onTertiary),
  onPressed: prendreEnCharge,
  child: const Text("Je m'en occupe"),
)
```

### Correspondance des composants

| Simone | Flutter | Ce qu'on règle |
| --- | --- | --- |
| Bouton principal | `FilledButton` | rayon 12, hauteur du thème |
| Bouton « Je m'en occupe » | `FilledButton` + `tertiary` | un seul par écran |
| Bouton secondaire | `OutlinedButton` | bordure `outline` 3 px |
| Écouter | `OutlinedButton.icon` | forme `StadiumBorder`, icône lecture |
| Carte tâche / activité | `Card.outlined` + `ListTile` | bordure encre 3 px, élévation 0 |
| Statut | `Chip` | forme + mot + couleur, jamais la couleur seule |
| Prénoms (jauge) | `FilterChip` | pastille de couleur en `avatar` |
| Ce mois-ci / Sur 1 an | `SegmentedButton` | — |
| Fiche « Qui est-ce ? » | `showModalBottomSheet` | rayon 16 en haut, poignée |
| Menu du bas | `NavigationBar` | 80 px famille, 96 px senior, libellés visibles |
| Montant, message | `TextField` | `OutlineInputBorder` 3 px |
| Jauge, grille du mois, chat | sur mesure | voir les composants |

Sources : [Migrate to Material 3](https://docs.flutter.dev/release/breaking-changes/material-3-migration), [New ColorScheme roles](https://docs.flutter.dev/release/breaking-changes/new-color-scheme-roles), [ColorScheme](https://api.flutter.dev/flutter/material/ColorScheme-class.html).

## Hypothèses et crédits

### Ce qui reste à tester

1. **Le nom** : Simone est retenu. Disponibilité INPI, stores et domaines non vérifiée.
2. **Le vert forêt fait-il « dehors » et pas « bio » ou « pharmacie » ?** À tester sur 5 aînés et 5 aidants avec trois écrans.
3. **La lisibilité réelle** des tailles proposées (26 px senior, 20 px famille) sur un téléphone d'entrée de gamme, en plein jour.
4. **Tu ou vous côté famille.**
5. **Le symbole** du cercle à parts égales : idée de départ, à faire dessiner.
6. **La signature** : « gestion » face à la promesse « elle choisit ».
7. **Les polices** : intégrées au système en sous-ensemble latin (français couvert). Pour l'app finale, prévoir les fichiers complets.

### Sources

- Doc d'équipe « L'aîné · Vibe Coding Arena II » (Aly, Massi, Tez, Antoine) : cibles, parcours, positionnement, vocabulaire.
- Analyse « Territoire d'expression du marché : couleurs et codes visuels » (5 décembre 2026) : palettes de 12 marques, tableau Pinterest de 30 écrans.

### Crédits photo

Toutes les photos viennent d'**Unsplash**, sous la licence Unsplash (utilisation gratuite, y compris commerciale, sans obligation de crédit ; on crédite quand même). Photos gratuites seulement, aucune photo Unsplash+.

| Fichier | Photo | Auteur |
| --- | --- | --- |
| grand-mere-fleurs.jpg | Une grand-mère montre un escargot à sa petite-fille, en forêt | Sergiu Vălenaș · unsplash.com/photos/7VPdLfzLwg8 |
| mere-fille-bisou.jpg | Une mère embrasse sa fille sur le front | hillary peralta · unsplash.com/photos/dtgSAJVSqv8 |
| mere-fille-plage.jpg | Mère et fille joue contre joue au bord de la mer | George Dagerotip · unsplash.com/photos/WasZuKQNtlo |
| cartes-au-parc.jpg | Partie de cartes entre amis dans un parc | alexandr Kornienko · unsplash.com/photos/I4tkbfjj6Ak |
| bal-en-plein-air.jpg | Deux femmes dansent au bal du quartier | Kylli Kittus · unsplash.com/photos/xPLrOgLO_uU |
| atelier-animatrice.jpg | Une animatrice échange avec deux aînées | Age Cymru · unsplash.com/photos/iMTRPLdReVo |

Photos recadrées pour le système (largeur 1 100 px environ).

## Tokens

### Couleurs

| Token | Clair | Sombre | Contraste élevé | Usage |
|---|---|---|---|---|
| `papier` | `#F6F1E7` | `#1A2321` | `#FFFDF7` | Fond de page. Le papier crème chaud est le premier signe de la marque : aucun concurrent français ne l'utilise. M3 : surface. |
| `carte` | `#FFFCF6` | `#232E2B` | `#FFFFFF` | Fond des cartes et feuilles. Toujours avec une bordure {trait}, car il est trop proche du papier pour se détacher seul (1,1:1). M3 : surfaceContainerLowest et surfaceContainerLow. |
| `sauge-fond` | `#DCE7D6` | `#2A3A33` | `#EEF4EA` | Grands aplats doux : bandeau d'activité, zone « aujourd'hui », fond de section. M3 : primaryContainer et surfaceContainerHigh. |
| `encre` | `#1F2A2E` | `#EDE6D8` | `#000000` | Texte courant et titres. 13:1 sur papier, 18:1 en contraste élevé. M3 : onSurface, inverseSurface. |
| `encre-douce` | `#4F5A55` | `#A9B5AE` | `#2A3030` | Texte secondaire (dates, lieux, notes). Jamais sous 14 px. M3 : onSurfaceVariant. |
| `trait` | `#D8CFBE` | `#3A4844` | `#000000` | Séparateurs et bordures décoratives des cartes. M3 : outlineVariant. |
| `trait-fort` | `#7C7466` | `#6F7D77` | `#000000` | Bordure des champs, cases et boutons secondaires (3:1 minimum demandé par WCAG pour les contrôles). M3 : outline. |
| `foret` | `#2F6B4F` | `#9CCBB1` | `#1B4A35` | Couleur de marque. Liens, icônes actives, titres de section, logo. M3 : secondary, surfaceTint. |
| `foret-profond` | `#24543E` | `#9CCBB1` | `#1B4A35` | Fond du bouton principal (Valider, Oui, Ajouter). M3 : primary et secondaryContainer (indicateur de la barre de navigation). |
| `sur-foret` | `#FFFFFF` | `#13201B` | `#FFFFFF` | Texte et icônes posés sur {foret-profond}. M3 : onPrimary et onSecondaryContainer. |
| `sauge` | `#A8C3A0` | `#5E7D5A` | `#A8C3A0` | Couleur de marque décorative : logo, illustrations, jauges. Jamais pour du texte. M3 : inversePrimary. |
| `terracotta` | `#C8643B` | `#E08A62` | `#8A3A1A` | Couleur de marque chaude : logo, illustrations, grands chiffres de 24 px et plus. Trop clair pour du texte courant en thème clair (3,8:1). |
| `action` | `#A84B26` | `#E9A584` | `#8A3A1A` | Fond du bouton d'engagement « Je m'en occupe » et des appels à agir. Un seul par écran. M3 : tertiary (bouton « Je m'en occupe »). |
| `sur-action` | `#FFFFFF` | `#1A2321` | `#FFFFFF` | Texte posé sur {action}. M3 : onTertiary. |
| `focus` | `#1F2A2E` | `#F2C977` | `#000000` | Anneau de focus clavier, 3 px, décalé de 2 px. |
| `statut-personne` | `#9A2F22` | `#F4A79B` | `#7A1F15` | Texte et icône du statut « Personne ne s'en occupe ». Toujours avec le cercle vide et le mot. M3 : error. |
| `statut-personne-fond` | `#F9E3DE` | `#3A2421` | `#FFFFFF` | Fond de la pastille « Personne ». M3 : errorContainer. |
| `statut-attente` | `#7A4E00` | `#F2C977` | `#5C3A00` | Texte et icône du statut « En attente de réponse ». Toujours avec le demi-cercle et le mot. |
| `statut-attente-fond` | `#FBEFD6` | `#3A3120` | `#FFFFFF` | Fond de la pastille « En attente ». |
| `statut-ok` | `#24543E` | `#9CCBB1` | `#1B4A35` | Texte et icône du statut « Pris en charge ». Toujours avec la coche et le mot. |
| `statut-ok-fond` | `#E3EEDD` | `#213329` | `#FFFFFF` | Fond de la pastille « Pris en charge ». |
| `aidant-1` | `#24543E` | `#9CCBB1` | `#24543E` | Couleur d'un aidant dans les jauges d'équité, rappelée par une pastille sur son prénom. Attribuée dans l'ordre d'arrivée dans le cercle. Jamais pour du texte, toujours avec le prénom écrit à côté. |
| `aidant-2` | `#A84B26` | `#E08A62` | `#A84B26` | Couleur d'un aidant dans les jauges d'équité, rappelée par une pastille sur son prénom. Attribuée dans l'ordre d'arrivée dans le cercle. Jamais pour du texte, toujours avec le prénom écrit à côté. |
| `aidant-3` | `#A8C3A0` | `#5E7D5A` | `#A8C3A0` | Couleur d'un aidant dans les jauges d'équité, rappelée par une pastille sur son prénom. Attribuée dans l'ordre d'arrivée dans le cercle. Jamais pour du texte, toujours avec le prénom écrit à côté. |
| `aidant-4` | `#6B4E2E` | `#C9A57E` | `#6B4E2E` | Couleur d'un aidant dans les jauges d'équité, rappelée par une pastille sur son prénom. Attribuée dans l'ordre d'arrivée dans le cercle. Jamais pour du texte, toujours avec le prénom écrit à côté. |
| `aidant-5` | `#3C5A73` | `#8FB0CC` | `#3C5A73` | Couleur d'un aidant dans les jauges d'équité, rappelée par une pastille sur son prénom. Attribuée dans l'ordre d'arrivée dans le cercle. Jamais pour du texte, toujours avec le prénom écrit à côté. |
| `aidant-6` | `#D9A441` | `#E6BC6A` | `#D9A441` | Couleur d'un aidant dans les jauges d'équité, rappelée par une pastille sur son prénom. Attribuée dans l'ordre d'arrivée dans le cercle. Jamais pour du texte, toujours avec le prénom écrit à côté. |
| `aidant-7` | `#7C7466` | `#B8AF9F` | `#7C7466` | Couleur d'un aidant dans les jauges d'équité, rappelée par une pastille sur son prénom. Attribuée dans l'ordre d'arrivée dans le cercle. Jamais pour du texte, toujours avec le prénom écrit à côté. |

### Typographie

- **titre** : `Garet, "Atkinson Hyperlegible Next", Verdana, sans-serif`
- **texte** : `"Atkinson Hyperlegible Next", "Atkinson Hyperlegible", Verdana, system-ui, sans-serif`

**Titres** (famille `titre`)

| Style | Taille / interligne | Graisse | Usage |
|---|---|---|---|
| `titre-affiche` | 44px / 48px | 600 | Écran d'accueil, ouverture d'une section. Une fois par écran. M3 : displaySmall. |
| `titre-1` | 32px / 38px | 600 | Titre d'écran côté famille. M3 : headlineMedium. |
| `titre-2` | 24px / 30px | 600 | Titre de carte et de bloc. M3 : titleLarge. |

**Famille et aidants** (famille `texte`)

| Style | Taille / interligne | Graisse | Usage |
|---|---|---|---|
| `corps` | 20px / 28px | 400 | Texte courant côté famille. 20 px : la moitié des aidants a plus de 55 ans, et on lit d'une main. M3 : bodyLarge. |
| `corps-fort` | 20px / 28px | 700 | Mise en avant dans un texte. Pas d'italique pour insister. M3 : titleMedium. |
| `libelle` | 16px / 20px | 700 | Boutons, onglets, pastilles de statut. M3 : labelLarge. |
| `note` | 14px / 20px | 400 | Taille plancher. Métadonnées seulement, jamais une consigne. M3 : bodySmall. |

**Senior** (famille `texte`)

| Style | Taille / interligne | Graisse | Usage |
|---|---|---|---|
| `senior-titre` | 40px / 46px | 600 | Une seule phrase d'accueil par écran. M3 : headlineLarge (thème senior). |
| `senior-corps` | 26px / 34px | 400 | Tout le texte de l'interface senior. M3 : bodyLarge (thème senior). |
| `senior-bouton` | 26px / 34px | 700 | Boutons de 84 px de haut minimum, un verbe et la réponse. M3 : labelLarge (thème senior). |

**Grand texte** (famille `texte`)

| Style | Taille / interligne | Graisse | Usage |
|---|---|---|---|
| `grand-corps` | 32px / 44px | 400 | Mode grand texte : basse vision, tablette posée loin. M3 : bodyLarge (thème grand texte). |
| `grand-bouton` | 32px / 44px | 700 | Boutons de 96 px de haut, pleine largeur. M3 : labelLarge (thème grand texte). |

### Espacements

| Token | Valeur | Usage |
|---|---|---|
| `espace-1` | `4px` | Écart icône / texte. |
| `espace-2` | `8px` | Écart entre éléments d'un même groupe. |
| `espace-3` | `12px` | Marge interne des pastilles. |
| `espace-4` | `16px` | Marge interne des cartes côté famille, marge d'écran mobile. |
| `espace-6` | `24px` | Marge interne des cartes senior, écart entre cartes. |
| `espace-8` | `32px` | Écart entre sections. |
| `espace-12` | `48px` | Respiration autour d'un titre-affiche. |
| `cible-famille` | `56px` | Hauteur minimale de toute cible tactile côté famille (WCAG 2.5.8 demande 24 px ; on vise plus du double). M3 demande 48 dp minimum : on garde 56. |
| `cible-senior` | `84px` | Hauteur minimale des boutons de l'interface senior, pleine largeur. |
| `cible-grand` | `96px` | Hauteur des boutons en mode grand texte. |

### Rayons

| Token | Valeur | Usage |
|---|---|---|
| `rayon-s` | `8px` | Champs, petites pastilles. M3 : shape small (8 dp). |
| `rayon-m` | `12px` | Boutons, cartes, chips. M3 : shape medium (12 dp). Passé de 14 à 12 px pour tomber sur l'échelle Material 3. |
| `rayon-l` | `16px` | Grandes cartes senior, feuilles du bas, dialogues. M3 : shape large (16 dp) ; on remplace le 28 dp des feuilles M3 pour garder des bords francs. |
| `rayon-pilule` | `999px` | Pastilles de statut, avatars, indicateur de la barre de navigation, bouton Écouter. M3 : shape full. |

### Bordures

| Token | Valeur | Usage |
|---|---|---|
| `bordure` | `3px` | Cartes, boutons secondaires, champs : bordure encre de 3 px (v2). |
| `bordure-forte` | `4px` | Élément du jour, sélection, et bordures en contraste élevé. |

### Ombres

Aucune ombre (v2) : les cartes tiennent par une bordure encre de 3 px.

## Composants

### Material 3 (Flutter)

Simone reprend **Material 3** parce que l'app est en **Flutter** : les widgets existent, on les thématise au lieu de les redessiner. Cette carte montre le rangement des tokens dans les rôles M3 et le widget qui porte chaque composant.

| Composant Simone | Widget Flutter (Material 3) |
| --- | --- |
| Bouton principal / engagement / secondaire | `FilledButton` / `FilledButton` en `tertiary` / `OutlinedButton` |
| Bouton Écouter | `OutlinedButton.icon`, forme `StadiumBorder` |
| CarteTache, CarteActivite | `Card.outlined` + `ListTile` |
| Statut | `Chip` non interactif |
| Prénoms de la jauge | `FilterChip` |
| Ce mois-ci / Sur 1 an | `SegmentedButton` |
| Fiche « Qui est-ce ? » | `showModalBottomSheet` |
| Menu du bas | `NavigationBar` (80 px famille, 96 px senior) |
| Champ montant | `TextField` + `OutlineInputBorder` |
| Jauge d'équité, calendrier mensuel, bulles du chat | Sur mesure (pas d'équivalent M3) |

- On garde de M3 : les rôles de couleur, l'échelle typo, les états (survol, focus, appui), l'accessibilité native (`Semantics`, taille de texte du système).
- On change : rayons 12 / 16 px, bordures 3 px, aucune élévation, cibles de 56 / 84 / 96 px, couleur dynamique désactivée.
- Le `ThemeData` complet est dans la page *Flutter et Material 3*.

### Bouton

Trois boutons : principal (`foret-profond`), engagement (`action`, un seul par écran) et secondaire (bordure `trait-fort` de 3 px).

- Le libellé est un verbe à la première personne ou la réponse elle-même : « Je m'en occupe », « Oui, je viens ».
- Hauteur minimale : `cible-famille` (56 px), `cible-senior` (84 px), `cible-grand` (96 px).
- Côté senior, deux boutons au plus, empilés si l'écran fait moins de 400 px de large, séparés de 16 px.
- Focus : anneau `focus` de 3 px décalé de 2 px.
- Jamais d'icône seule sans mot.

**Flutter (Material 3)** : principal = `FilledButton` ; engagement = `FilledButton` aux couleurs `tertiary` ; secondaire = `OutlinedButton` (bordure `outline`, 3 px). La forme pilule par défaut de M3 est remplacée par `RoundedRectangleBorder` de 12 px, et la hauteur minimale par `cible-famille`, `cible-senior` ou `cible-grand` (thèmes distincts).

### Statut

La pastille de statut remplace le code 🔴 🟡 🟢 du doc par trois signes à la fois : une forme, un mot et une couleur.

- **Personne** : cercle vide, `statut-personne` sur `statut-personne-fond`.
- **En attente** : demi-cercle, `statut-attente` sur `statut-attente-fond`.
- **Pris en charge** : coche pleine, `statut-ok` sur `statut-ok-fond`.

Les formes suffisent à distinguer les statuts en noir et blanc, et pour les personnes daltoniennes (rouge et vert diffèrent aussi en clarté). Le mot est lu par les lecteurs d'écran ; les icônes sont `aria-hidden`.

**Flutter (Material 3)** : `Chip` non interactif (avatar = l'icône de forme, `labelLarge`), couleurs des tokens `statut-*` passées en `backgroundColor` et `labelStyle`. Le statut « Personne » prend les rôles `error` / `errorContainer`.

### Carte tâche

Carte d'une tâche du planning : statut, date, titre en Garet, qui s'en occupe, et une seule action.

- Sans responsable : bouton `action` « Je m'en occupe ». Avec responsable : avatar + phrase « Kate l'accompagne » et bouton secondaire.
- La date reste en haut à droite, en `note` (14 px), jamais seule porteuse d'information.
- Après l'engagement, un merci nominatif remplace le bouton (« C'est noté, merci Alyah »).
- Le consommateur fournit : titre, date, statut, responsable éventuel.

**Flutter (Material 3)** : `Card.outlined` (bordure `encre` 3 px, rayon 12) avec un `ListTile` ; le statut est un `Chip` non cliquable ; l'action est un `FilledButton` `tertiary` pleine largeur.

### Carte activité

Carte d'une activité publiée par une association, un club ou le CCAS. Photo en haut (aucun texte posé dessus), thème et lieu, titre, date, prix, places restantes.

- Le bouton principal **propose** l'activité à l'aîné ; il n'inscrit pas. Règle du doc : on propose, l'aîné accepte.
- Le nombre de places est écrit en mots et en chiffres, jamais en jauge seule.
- Données d'exemple : activité et lieu fictifs.

**Flutter (Material 3)** : `Card.outlined` + image `ClipRRect` en haut ; « Proposer à Robert » = `FilledButton`. Les places restantes sont un `Text`, pas un `LinearProgressIndicator` seul.

### Proposition senior

L'écran type de l'aîné : un bonjour, le récap vocal, une seule question et deux réponses.

- Texte `senior-corps` (26 px), titre `senior-titre` (40 px), boutons `cible-senior` (84 px) en pleine largeur.
- La question dit qui propose et qui accompagne : l'aîné sait à quoi il s'engage.
- « Pas cette fois » n'est jamais culpabilisant : la famille reçoit « Robert préfère une autre fois », sans relance automatique.
- Pas de barre d'onglets, pas de menu, pas de geste caché.

**Flutter (Material 3)** : `Scaffold` sans `NavigationBar`, `Card` pour la proposition, deux boutons pleine largeur (`FilledButton`, `OutlinedButton`) dans le thème senior (84 px, 26 px). « Écouter » = `OutlinedButton.icon` de forme `StadiumBorder`.

### Jauge d'équité

L'espace Équité s'ouvre sur deux jauges : le temps donné et l'argent avancé ce mois-ci. Chaque jauge est découpée en parts, une par aidant, chacune dans sa couleur (`aidant-1` à `aidant-7`).

- La couleur d'un aidant est rappelée par une pastille sur son prénom : la rangée de prénoms sert de légende.
- Toucher un prénom : sa part garde sa couleur, les autres passent en `sauge-fond`. On repère la part sans avoir besoin de distinguer les couleurs.
- La valeur est toujours écrite en heures ou en euros, et la jauge a un texte pour les lecteurs d'écran : la couleur n'est qu'un repère.
- Pas de classement, pas de rouge, pas de « en retard ». Un aidant qui ne donne que du temps n'apparaît pas dans la jauge argent, et la phrase le dit sans jugement.
- Une vue « sur 1 an » reprend les mêmes chiffres mois par mois (voir les planches).
- Données d'exemple : chiffres fictifs.

**Flutter (Material 3)** : la jauge est sur mesure (`Row` de `Expanded` colorés, `Semantics` pour la phrase lue). Les prénoms sont des `FilterChip` ; « Ce mois-ci / Sur 1 an » est un `SegmentedButton`.

### Fiche « Qui est-ce ? »

Pour une mémoire qui flanche : chaque prénom de l'appli est un lien souligné (3 px, décalé de 5 px) qui ouvre la fiche « Qui est-ce ? ».

- La fiche montre la photo que la famille a choisie, le prénom, le lien avec l'aîné (« votre petit-fils, le fils d'Antoine »), une phrase de description et deux actions : Appeler, Fermer.
- Tout est écoutable : le bouton Écouter lit la fiche à voix haute.
- Le lien de parenté est toujours écrit du point de vue de l'aîné (« votre fille »), jamais « Kate (aidante) ».
- Boutons de 84 px (`cible-senior`), texte 24 à 26 px.
- Photos d'exemple : Unsplash, licence gratuite (groupe d'assets « Aidants »).

**Flutter (Material 3)** : `showModalBottomSheet` (rayon `rayon-l` 16 px en haut au lieu des 28 dp M3, poignée visible), avec `CircleAvatar` photo, `FilledButton.icon` « Appeler » et `OutlinedButton` « Fermer ».

### Calendrier

Deux vues du même agenda.

- **Côté aîné : la semaine en liste.** Un jour par carte, ce qui se passe en 24 px, l'heure en grand à droite, le prénom souligné (il ouvre la fiche « Qui est-ce ? »). Pas de grille : une liste se lit à voix haute et se suit du doigt.
- **Côté famille : le mois en grille.** Un point `foret` quand quelqu'un passe ; un rond `action` avec « ! » quand personne n'est prévu, pour voir les trous d'un coup d'œil. Aujourd'hui est encadré en `bordure-forte`.
- Le « ! » double la couleur : on ne compte jamais sur la couleur seule.
- Une version grand texte (32 px, boutons de 96 px, contraste élevé) existe sur les planches.

**Flutter (Material 3)** : côté aîné, `ListView` de `Card.outlined`. Côté famille, M3 n'a pas de grille mensuelle avec marqueurs (`CalendarDatePicker` n'en affiche pas) : grille sur mesure en `GridView`, ou paquet `table_calendar` **(hypothèse à valider par l'équipe dev)**.

### Symbole (logo et icône)

Le logo de Simone : le cercle validé remplace le o du nom. Version principale A6 sur fond clair, version monochrome papier sur forêt profond ; l'icône est le cercle seul (rayons 31 à 44 sur 100, coupes droites dans l'axe du centre, écart 8°, point de rayon 11). Le mot est dessiné à partir de Garet Heavy (angles arrondis, point du i aligné sur le haut du S, fût du i en demi-cercle) : ne jamais le retaper avec la police. Zone de protection : le diamètre du point du i. Taille minimale : 24 px de haut, sinon l'icône seule (16 px minimum). Jamais l'icône à côté du logotype. Règles complètes : [`logo/regles-logo-et-icone.md`](logo/regles-logo-et-icone.md).

### Déclinaisons

Planche de déclinaison : le même moment (l'atelier chant de jeudi) vu par l'aîné, par la famille, et en mode grand texte avec le thème contraste élevé.

Elle montre ce qui change d'une cible à l'autre (taille, densité, nombre d'actions) et ce qui ne change pas (couleurs, formes, voix).

### Ambiance

Planche d'ambiance photo. Ce qu'on montre : des personnes en action, dehors ou dans des lieux de vie, plusieurs générations, de la lumière naturelle. Ce qu'on ne montre pas : soins, lits, cannes, mains ridées en gros plan, regards perdus à la fenêtre.

Toutes les photos sont gratuites sur Unsplash (licence Unsplash) ; auteurs et liens dans la section *Hypothèses et crédits*.

## Photos

Photos d'exemple Unsplash, licence gratuite : 7 photos d'ambiance (dont la pêche) et les portraits des aidants (Antoine, Kate, Maxime, Alyah, Massi, Pierre, Camille, Terence). Elles sont dans les assets du design system en ligne.
