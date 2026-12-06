# Recette Playwright de l'app mobile

Ce script parcourt toute l'app mobile dans Chrome, comme le ferait une personne, contre le Supabase de `config/e2e.json`. Il prend une capture à chaque étape et écrit un bilan.

C'est un outil de recette, pas une suite de tests : il ne tourne ni dans `tool/check.dart` ni en CI, et il touche le réseau. La suite e2e durable du dépôt est dans `apps/mobile/integration_test/`.

## Ce qu'il vérifie

36 étapes, avec deux comptes de test : l'aidant principal (A) et un membre du cercle (B).

- Connexion : écran, e-mail invalide, mauvais mot de passe, mot de passe oublié, inscription (validation seulement), connexion réussie.
- Cercle : choix du proche, ville, centres d'intérêt, validation du compte Aîné (jamais envoyé).
- Planning : ajout d'une dépense et d'un rendez-vous, montant invalide.
- Tâches : détail, « Je m'en occupe », « Fait », dépense payée par B, vues Dépenses et Équité.
- Dictée (indisponible dans le navigateur), activités, journal, déconnexion.
- Compte B : pas de compte Aîné, pas d'onglet Équité.

Chaque étape finit en `OK`, `KO` (défaut) ou `NV` (non vérifiable, par exemple faute d'activités sur le serveur).

## Prérequis

- Node 18 ou plus récent, et Chrome installé.
- `config/e2e.json` rempli (voir `config/e2e.example.json`). Ce fichier est ignoré par git : n'y mets jamais la clé secrète.
- Sur le serveur : les comptes A et B, B rattaché au cercle du proche `E2E_CARE_RECIPIENT`, et un second proche vide `E2E_EMPTY_CARE_RECIPIENT`, dont A est l'aidant principal.

## Lancer

```bash
# 1. Construire l'app web et la servir sur le port 3000
cd apps/mobile
flutter build web --dart-define-from-file=../../config/e2e.json
cd build/web && python -m http.server 3000 --bind 127.0.0.1

# 2. Dans un autre terminal
cd apps/mobile/playwright
npm ci
npm run recette            # captures dans shots/, bilan dans results.json
npm run planches           # planches légendées dans planches/
```

`APP_URL` change l'adresse de l'app (par défaut `http://127.0.0.1:3000/`). Un autre fichier de configuration se passe en argument : `node recette.js ../../../config/autre.json`.

## Données

Le script crée des tâches dont le titre commence par `e2e-<date>-`. Il les supprime au début et à la fin, et remet la ville et les centres d'intérêt des deux proches à leur état de départ (Lille, musique et jardinage pour le premier ; rien pour le second). Tout passe par l'API avec la session du compte A, donc sous la RLS.

Deux parcours lancés en même temps sur le même serveur se gênent : l'un efface les tâches de l'autre.

## Parcours avec écriture (`ecriture.js`)

Ce second script écrit pour de vrai, sans rien remettre en état : inscription, confirmation de l'adresse, création d'un cercle, invitation de B, compte Aîné, numéro SOS, puis B rejoint le cercle par le lien d'invitation. Il crée à chaque passage un compte aidant, un proche et un compte Aîné, que seule la clé secrète peut supprimer. Ne le lance que sur une pile de recette, et pas à chaque livraison.

- Les adresses créées sont des alias de la boîte du compte A : `<nom>+vca-nouveau-<date>@<domaine>` et `<nom>+vca-aine-<date>@<domaine>`. La boîte doit accepter l'adressage « + ».
- Les identifiants créés sont dans `ecriture-etat.json` (ignoré par git).
- Il tourne en deux phases, parce que la confirmation de l'adresse passe par un e-mail :

```bash
cd apps/mobile/playwright
APP_URL=https://famille.tenkko.fr/ node ecriture.js ../../../config/e2e.json inscription
# Ouvre l'e-mail de confirmation reçu par le nouveau compte et copie son lien.
APP_URL=https://famille.tenkko.fr/ node ecriture.js ../../../config/e2e.json suite "<lien de confirmation>"
```

Captures dans `shots-ecriture/`, bilan dans `results-ecriture.json`.

## Pièges de Flutter web

Ils expliquent les détours du script.

- L'arbre d'accessibilité ne s'active qu'après un clic sur `flt-semantics-placeholder`.
- Un champ ne reçoit la saisie qu'après avoir eu le focus : `fill()` vérifie la valeur et recommence.
- Le canvas intercepte les clics : `tap()` fait défiler jusqu'à l'élément puis clique à ses coordonnées, au-dessus de la barre de navigation du bas.
- Les listes ne construisent que les éléments visibles : il faut faire défiler pour trouver un élément.
- Quand une étape est `KO`, l'arbre d'accessibilité de l'écran est enregistré à côté de la capture (`.aria.txt`), pour comprendre ce que le script voyait.
