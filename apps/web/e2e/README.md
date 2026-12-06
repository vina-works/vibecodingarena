# Recette automatique de l'app web (Playwright)

Ces scénarios parcourent l'espace partenaire (`apps/web`) dans un vrai navigateur, sur la pile Supabase locale. Ils complètent les tests Flutter de `apps/web/test/` sans les remplacer.

Ils ne font pas partie de `dart run tool/check.dart` : ils demandent Docker, un build Flutter web et Node.

## Lancer

```
npx supabase start          # à la racine du dépôt
cd apps/web/e2e
npm ci
npx playwright install chromium
npm run build:web           # build Flutter web, viser la pile locale
npm test                    # 30 scénarios, environ 2 minutes
npm run report              # rapport HTML du dernier lancement
```

L'app est servie sur `http://127.0.0.1:3210` par `support/serve.mjs`. Le port se change avec `E2E_PORT`.

Les captures d'écran de la recette vont dans `screenshots/`. Un scénario en échec garde sa trace dans `test-results/` (`npx playwright show-trace ...`).

## Données

`support/seed.ts` crée à chaque lancement des comptes, deux structures (une association et un EHPAD), deux proches et trois activités (à venir, passée, à supprimer), avec un suffixe unique. Tout passe par l'API publique, avec la clé publishable et le jeton de chaque compte : la RLS s'applique, comme dans l'app. La suite ne vide jamais la base, qu'un autre agent peut utiliser en même temps.

La pile locale seulement : la suite ne vise jamais `partenaire.tenkko.fr`.

## Piloter Flutter web

Flutter dessine dans un canvas. `support/flutter.ts` active son arbre d'accessibilité, qui pose de vrais éléments dans le DOM (champs, boutons, onglets). On cherche donc les éléments par leur rôle et leur libellé, comme un lecteur d'écran. Un élément introuvable par son rôle est souvent un défaut d'accessibilité de l'app.

- Saisie : `type()` active le champ puis tape au clavier. Flutter ignore un simple `fill()`.
- Valeur d'un champ prérempli : `expectValue()`. Flutter ne recopie la valeur que dans un champ actif.
- Texte : `text()` cherche aussi dans les libellés, car Flutter fusionne les textes d'une carte.
- Fichier à choisir : `page.waitForEvent('filechooser')`, Flutter crée l'input à la volée.
- Heure : `pickTime()` passe le sélecteur en saisie au clavier. Il est en anglais et au format 12 h (AM/PM).
- Affichage étroit : `expectButtonsInsideViewport()` vérifie la position de chaque bouton. La page Flutter ne défile jamais en largeur, un contrôle de défilement ne prouverait rien.

## Mot de passe oublié

La pile locale n'accepte que le port 3000 comme adresse de retour (`supabase/config.jsonc`). `support/mailpit.ts` lit l'e-mail dans Mailpit, suit le lien, puis remplace l'origine par celle de la suite en gardant le code.

## Couverture

| Fichier | Parcours |
|---|---|
| `01-auth` | connexion, erreurs, clavier seul, inscription, mot de passe oublié, déconnexion |
| `02-structure` | inscrire et modifier sa structure, équipe |
| `03-activites` | tableau de bord, filtres, publier, modifier, pointage, photos, annuler, supprimer, import CSV |
| `04-journal` | onglet réservé aux EHPAD, état vide, publication |
| `05-notifications` | liste, badge, rappel simulé, état vide |
| `06-interface` | thèmes, actualisation, affichage à 1280, 900 et 375 px (page, publication, inscrits) |
| `07-droits` | refus de la base (RLS) pour les comptes sans droit |
