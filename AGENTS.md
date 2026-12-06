# Consignes pour les agents

Ce fichier s'adresse à tout agent de code (et à tout humain) qui travaille sur ce dépôt. Claude Code le charge via `CLAUDE.md`. Il résume les règles du dépôt, puis fixe où vont les PR et comment une PR devient fusionnable. Sur git et les PR, c'est ce fichier-ci qui fait foi ; pour le reste, les documents de référence ci-dessous.

Monorepo Flutter + Supabase auto-hébergé. Clean architecture, feature-first, sur le modèle de vina-works/saas-starter. Trois front ends à terme : une app Flutter web et deux apps Flutter mobile. Ils partagent les mêmes features (`packages/`) et le même backend (`supabase/`). Aujourd'hui seule la première app mobile existe (`apps/mobile`) ; l'app web est prise en charge par quelqu'un d'autre.

## Documents de référence

1. Ce fichier : les règles, la structure, les commandes.
2. `docs/glossary.md` : le vocabulaire du domaine, un seul terme par notion (voir « Vocabulaire du domaine »). Tout agent peut le compléter ; ses règles changent avec une PR relue.
3. `docs/deploiement.md` : Supabase auto-hébergé et image Docker sur tenkko.
4. `.claude/skills/` : `nouvelle-feature`, `migration-sql`, `recette`. Les lire avant de s'y prendre autrement.

Un ticket est fini quand tous ses critères d'acceptation sont vérifiables. Un critère non tenu se déclare ; il ne se tait pas.

## Commandes

- `flutter pub get` : dépendances de tout le workspace (à lancer à la racine)
- `dart run tool/check.dart` : analyse, tests des packages et des apps, scénarios d'acceptance. À lancer avant de conclure une tâche.
- `cd apps/mobile && flutter test acceptance` : les scénarios d'une app seule
- `npx supabase test db` : tests pgTAP de la sécurité (RLS) dans `supabase/tests/database/`, sur la pile locale
- `cd apps/mobile && flutter run -d chrome --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...` : lance l'app
- Sans les deux `--dart-define`, l'app affiche un écran « Configuration manquante ».

## Structure

```
apps/                  les front ends (un dossier = une app Flutter)
  mobile/              première app mobile : lib/main.dart, lib/app.dart, acceptance/, test/
packages/              le code partagé
  shared/              noyau en Dart pur : result, errors, access (rôles et permissions), env
  auth/                une feature = un package (voir l'anatomie ci-dessous)
supabase/              le backend : migrations (schéma et RLS), tests pgTAP, modèles d'e-mail
docs/                  glossary.md, deploiement.md
tool/check.dart        vérification complète du monorepo
pubspec.yaml           racine du workspace pub : liste les apps et les packages
```

- Une app ne contient que le démarrage (`main.dart`), le câblage (`app.dart`) et ce qui lui est propre. La logique métier vit dans les packages.
- `acceptance/` est un dossier par app : `apps/<app>/acceptance/`, écrit par un humain, protégé par CODEOWNERS. Une PR de ticket n'y touche jamais.
- `supabase/migrations/` est la source de vérité du schéma et de la sécurité (RLS).
- Ajouter une app : `apps/<nom>/` avec `resolution: workspace` dans son pubspec, à lister dans `workspace:` à la racine.

## Anatomie d'une feature

Une feature est un package Dart : `packages/<nom>` (nom Dart `vca_<nom>`).

```
packages/<nom>/
  pubspec.yaml
  lib/
    vca_<nom>.dart            API publique : ce que les apps et les autres features ont le droit d'importer
    src/
      domain/
        entities/             entités et règles métier (Dart pur)
        repositories/         contrats : interfaces que la data doit implémenter
        usecases/             un fichier = un use case : makeXxx(repository: ...) => fonction qui retourne un Result
      data/
        repositories/         implémentations des contrats (Supabase...)
      presentation/           widgets, contrôleurs
      composition.dart        câblage : seul fichier qui connaît use cases ET data
  test/
```

## Règles d'architecture (vérifiées par `apps/mobile/test/architecture_test.dart`)

Dépendances : `presentation -> domain <- data`. Le domain ne connaît personne.

1. domain n'importe ni Flutter, ni Supabase, ni data, ni presentation. Les use cases dépendent d'une INTERFACE de repository.
2. data implémente les repositories du domain ; pas de Flutter UI, pas de presentation.
3. presentation ne parle qu'aux use cases via `composition.dart`, jamais à data ni à Supabase.
4. Entre packages et depuis les apps : uniquement `package:vca_<nom>/vca_<nom>.dart`, jamais `package:vca_<nom>/src/...`.
5. `packages/shared` reste en Dart pur et ne connaît aucune feature.
6. Les erreurs attendues se retournent en `Result<T>` avec un `AppError`, on ne lève pas d'exception pour la validation, l'auth ou la base.
7. Toute autorisation est aussi vérifiée côté base (RLS). Le front n'est jamais la seule barrière.
8. Une table appartient à une seule feature. Une clé étrangère vers une autre feature passe par le nom de la table, jamais par un import. Première exception : toute feature peut lire le nom d'une personne (`display_name`, `full_name`) dans `profiles`, la table de `auth`, par une jointure. Elle n'y lit rien d'autre et n'y écrit jamais. Seconde exception, actée par Terence (#111) : `my_sos_contact()` lit aussi `phone`, pour le seul aidant principal qui a choisi de partager son numéro avec le compte Aîné. Troisième exception, actée par Terence (#264) : toute feature peut aussi lire `profiles.photo_path`, le chemin de la photo de profil, par une jointure ; l'accès au fichier reste réglé par les politiques du bucket `profile-photos`. Une donnée métier d'une autre feature va dans une table de cette feature (exemple : le rattachement à une structure, hors de `profiles`).

Si votre code fait échouer ces tests, c'est votre code qui a tort : corrigez la structure, ne contournez pas la règle.

## Ajouter une feature

1. Créer `packages/<nom>/` (pubspec avec `resolution: workspace`, ajout dans `workspace:` du pubspec racine) avec `lib/src/{domain,data,presentation}`, `composition.dart` et `lib/vca_<nom>.dart`.
2. Écrire l'entité, le contrat de repository et le use case + son test avec un faux repository (voir `packages/auth/test/auth_usecases_test.dart`) AVANT la data.
3. Si besoin de données : migration SQL avec RLS activée dans `supabase/migrations/`.
4. Déclarer le package dans le pubspec de chaque app concernée et le brancher dans son `app.dart`.
5. Ajouter les notions nouvelles à `docs/glossary.md`, dans la même PR.

## Rôles

`user`, `client`, `moderator`, `admin` (`packages/shared/lib/src/access`). Permissions explicites par rôle, pas de hiérarchie. Le rôle vit dans `public.profiles.role`, modifiable uniquement via la fonction SQL `set_user_role` (admin). Ajouter un rôle : enum SQL (nouvelle migration) + `AppRole` + `permissionsByRole`.

## Langue et style

- Texte visible, docstrings, commentaires, messages à l'utilisateur : en français, tutoiement, sans jargon.
- Exception, actée par Terence : un texte que lit un aîné (l'app Aîné, et tout écran d'un package qu'elle affiche) se dit à « vous ». Les aidants, les structures et le reste du produit restent au tutoiement. Docstrings et commentaires restent au tutoiement.
- Identifiants en anglais.
- Une erreur montrée à l'utilisateur est une phrase (`AppError.message`), jamais une trace.
- Un commentaire explique un *pourquoi*, il ne répète pas le code.
- Pour tout texte en français (docs, README, interface) : aucun emoji, aucun point médian, aucun tiret cadratin. Phrases courtes, concrètes, à la voix active.
- Aucun secret, aucune clé, aucune donnée réelle dans le dépôt, les fixtures ou les logs. Seule la clé publishable Supabase passe par `--dart-define`. Jamais la clé secrète (service role).
- Un `UPDATE` ou un `DELETE` sans `WHERE` est refusé par l'API Supabase mais pas par une migration : toujours écrire un `WHERE`.

## Vocabulaire du domaine

`docs/glossary.md` fixe **un seul terme par notion** : un profil, un rôle, une session... s'appellent partout pareil, dans le code, les tables, les écrans, les tests, les textes du produit et les PR. C'est ce qui permet de retrouver tout ce qui touche à une notion, et d'éviter le code écrit deux fois sous deux noms.

- **Avant de nommer** une classe, une table, une colonne, un écran ou un libellé, chercher la notion dans le glossaire et reprendre son terme et sa forme de code. Ne pas inventer un synonyme.
- **Une notion nouvelle** s'ajoute au glossaire dans la même PR que le code qui la crée.
- **Un mot à deux sens** (client, user, session...) : la section « Homonymes » dit lequel employer ; en cas de doute, préciser (`client Supabase`, `rôle client`).
- **Un doublon repéré** (deux noms pour une notion) : ne pas le corriger au passage, une PR fait une tâche. L'ajouter à « Doublons à unifier » du glossaire et le signaler sur une issue.
- Une ligne marquée **à trancher** est un arbitrage produit : ne pas l'inventer (« Ce qui ne se code pas »). En attendant, garder la forme actuelle du code et ne pas introduire l'autre. C'est le cas du vocabulaire de l'arène elle-même (A-01) : aucune notion produit n'est encore nommée.

## Commits

```
type(scope): description
```

- `type` : `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `chore`, `ci`, `build`, `style`, `revert` ; `(scope)` facultatif ; `!` après le scope pour un changement cassant.
- `scope` : le package ou la zone touchée (`auth`, `shared`, `mobile`, `db`, `docker`, `docs`, `factory`...).
- Numéro d'issue **conseillé** en tête de description, jamais inventé : `fix(auth): #42 ajoute un message clair`.
- Première ligne : **72 caractères au plus**. Le titre d'une PR devient le commit squash suivi de « (#n) » : la limite compte ce suffixe. Les PR de la factory (`factory/*`) restent à 55 caractères.
- Le corps explique le pourquoi quand il n'est pas évident. Jamais `--no-verify`.
- `/commit` (`.claude/commands/commit.md`) applique ces règles.

## Tests

```bash
npx supabase start                    # pile locale (Docker), pour tout ce qui touche la base
flutter pub get
dart run tool/check.dart              # tout : analyse, packages, apps, acceptance
cd packages/auth && flutter test      # un package
cd packages/shared && dart test       # le noyau (Dart pur)
npx supabase test db                  # sécurité de la base (pgTAP)
cd supabase/functions && deno test    # Edge Functions (Deno)
```

Les tests ne touchent jamais le réseau : des faux repositories (voir `packages/auth/test/auth_usecases_test.dart`) et un faux backend en mémoire pour les scénarios. Les tests doivent passer en local avant tout push. Un test n'est jamais désactivé ni ignoré pour obtenir une CI verte.

### Tests d'abord

Tout changement de comportement commence par un test qui échoue.

1. Écrire le test qui décrit le comportement attendu : use case, écran, data, politique RLS ou bug à corriger. Il va dans `test/` du package ou de l'app, ou dans `supabase/tests/`, jamais dans `acceptance/`.
2. Le lancer et le voir échouer pour la bonne raison (pas une erreur de compilation ou d'import).
3. Écrire le code le plus simple qui le fait passer, puis nettoyer, tests verts.

- Un bug se corrige d'abord par un test qui le reproduit.
- Une règle de sécurité de la base s'écrit d'abord en test pgTAP qui échoue.
- Exceptions : texte, style, renommage, documentation, et configuration sans effet sur le comportement. Rien d'observable ne change, aucun test nouveau n'est exigé. Un seuil, une option ou une règle qui change ce que fait le code n'en fait pas partie.
- La PR le prouve dans « Preuves » : le test, et comment on l'a vu échouer.
- La CI (job `tests` de `guard.yml`) refuse une PR qui change `lib/` d'un package ou d'une app sans toucher son `test/`, ou une migration sans toucher `supabase/tests/`. Pour une exception, seul un humain pose le label `sans-test` ; un agent ne le pose jamais, il demande en **need human answer**.

## Ce qui ne se code pas

Créer un compte, fournir une clé, configurer un SMTP, ouvrir un DNS, trancher un arbitrage produit ou juridique : ne l'inventez pas. Écrivez-le sur l'issue en **need human answer** (ou **need human action**), en mentionnant la personne, et attendez la réponse.

## Branches et PR

| Branche | Rôle |
|---|---|
| `main` | Branche par défaut. **Toutes les PR la visent.** Aucun push direct, aucun force-push. |
| `<type>/<sujet>` | Une branche par PR, partie de la tête de `main` (`fix/android-internet`, `refactor/monorepo`...). |

- Avant d'ouvrir une PR : `git fetch origin main` et partir de sa tête. Un conflit se règle en fusionnant `main` dans la branche de la PR, jamais par un force-push.
- La PR se fusionne en **squash**. Une branche supprimée à la fusion n'est pas réutilisée.
- **Une PR empilée sur une autre** (branche B partie de A) n'est admise que si B ne peut pas s'écrire sans A. Elle se déclare dans les deux PR. Avant de fusionner A, passer la base de B sur `main` (`gh pr edit <B> --base main`), sinon B est fusionnée dans la branche de A et n'arrive jamais dans `main`.
- Une PR est ouverte en brouillon si elle n'est pas prête, et ne passe « Ready for review » qu'en fin de cycle.
- Les règles de protection de `main` (PR obligatoire, CI verte, avis du propriétaire pour les chemins de `CODEOWNERS`) se mettent en place avec la CI de la factory : en attendant, la discipline ci-dessus tient lieu de règle.
- Un agent ne fusionne pas de lui-même. Il passe la PR en « Ready for review » et s'arrête, sauf demande explicite de Terence (`terence-trivium`).
- Une PR qui touche une migration, l'authentification ou la RLS, `.github/`, `acceptance/`, les consignes des agents (`AGENTS.md`, `CLAUDE.md`, `.claude/`), une montée majeure de dépendance ou une suppression de données (risque `high`) ne se fusionne qu'avec l'accord explicite de Terence.
- Une PR de ticket ne modifie jamais `acceptance/`, `.github/` ni `CODEOWNERS` : si c'est nécessaire, **need human answer**.

## Préparer un lot d'agents

Le temps se perd dans les attentes et les allers-retours, pas dans l'écriture du code. Ces règles s'appliquent avant de lancer des agents, et à qui orchestre le lot.

- **Trancher avant de lancer.** Une passe sur les tickets du lot lève leurs arbitrages prévisibles (motif d'une migration, règle métier, nom d'une notion) avant le premier agent. Un point qui revient à un humain se pose sur l'issue en **need human answer**, et le ticket attend la réponse ; il ne part pas pour s'arrêter en plein milieu.
- **Découper d'abord les gros tickets.** Un ticket qui ne tient pas en une PR de 300 lignes au plus passe d'abord par un planificateur (agent `Plan` ou humain) : le plan liste les PR, les fichiers de chacune et leur ordre s'il en faut un. Le plan est validé avant qu'un agent ne code. Un renommage massif (déplacement de fichiers) est une PR à part, sans autre changement.
- **Des PR côte à côte, pas empilées.** Chaque PR du plan part de `main` et touche des fichiers disjoints des autres : elles tournent en parallèle et fusionnent dans n'importe quel ordre.
- **3 à 4 agents à la fois**, choisis sur des zones de fichiers disjointes. Deux tickets qui touchent les mêmes fichiers ne partent pas ensemble.
- **Une seule main fusionne**, dès qu'une PR est prête (fin de cycle, CI verte, sans conflit), sans attendre les autres PR du lot. L'agent d'une PR mène le cycle jusqu'au bout, la passe en « Ready for review » et s'arrête : c'est l'orchestrateur, ou Terence, qui fusionne.
- **Une app = une zone.** Les apps de `apps/` sont tenues par des personnes différentes : ne modifier que l'app de son ticket. Un changement de `packages/` ou de `supabase/` touche toutes les apps : le dire dans la PR.

## Cycle de revue adverse

Toute PR de travail vers `main` passe par des tours de revue adverse et de correctifs jusqu'à être propre ; l'agent qui l'ouvre le fait d'office, sans attendre qu'on le lui demande. Le prompt ci-dessous décrit le cycle et se colle tel quel dans une session.

```text
Mène la PR <numéro> jusqu'à un état propre, par cycles de revue adverse puis correctifs.
Un bloquant reste un bloquant : aucun plafond de tours ne le laisse passer. Ce qui
raccourcit le cycle, c'est la grille ci-dessous.

Bloquant (tag **issue**), et seulement :
- un bug sur une entrée réaliste, ou une régression ;
- un critère d'acceptation du ticket non tenu ;
- une faille exploitable, une perte ou une fuite de données ;
- une violation des règles d'architecture de ce fichier ;
- un test qui ne prouve rien (il passerait sans le code qu'il prétend vérifier) ;
- la CI rouge.

Non bloquant (**suggestion**, **nitpick**, ou un ticket à part) : style, nommage mineur,
robustesse face à des entrées pathologiques déjà bornées, performance hors cas réaliste,
cas limites au-delà des critères d'acceptation, tests ajoutés « pour être sûr »,
refactorisations. Une suggestion ou un nitpick ne relance jamais un tour : il s'applique
seulement s'il ne change pas le comportement du code (texte, nommage, test ajouté) ;
sinon, il part en ticket.

Un défaut antérieur à la PR (présent sur `main` avant elle, que la PR ne crée ni
n'aggrave) n'est pas un constat de la revue : ouvre un ticket à part, cite-le dans le
corps de la revue, et passe.

Trop de tours est le signe qu'il faut découper : si le 3e tour trouve encore un
bloquant, isole la partie qui accroche dans sa propre petite PR plutôt que d'enchaîner
les tours. Après un découpage, chacune des deux PR repart à zéro tour. Si la partie ne
s'isole pas, publie un commentaire **need human answer** qui résume ce qui reste, et
arrête-toi.

À chaque tour :

1. Revue. Revois le diff de la PR sur sa tête courante, en adversaire : cherche ce qui
   casse (bugs, cas limites, sécurité, tests qui ne prouvent rien, écarts aux règles de
   ce fichier, dont un nom qui s'écarte de `docs/glossary.md`), pas ce qui plaît. Ne
   remonte pas un point déjà tranché dans un tour précédent.
2. Publication inline. Publie les constats sur la PR, en français, dans une seule revue
   (event COMMENT), un commentaire par constat sur la ligne concernée. Un constat qui
   vise une ligne hors du diff : ancre-le sur la ligne du diff la plus proche en citant
   `fichier:ligne`, sinon mets-le dans le corps de la revue (GitHub rejette toute la
   revue si un commentaire vise une ligne hors du diff). Avec `gh` :
   `gh api repos/{owner}/{repo}/pulls/<n>/reviews` avec `event=COMMENT` et la liste
   `comments` (path, line, body). Chaque commentaire commence par UN tag parmi **issue**,
   **suggestion**, **nitpick**, **chore**, **question**, **thought**. Le corps de la
   revue commence par « Revue adverse, tour N : X fils, dont Y bloquants » et nomme le
   plus grave.
3. Correctifs. Corrige chaque **issue** et **chore**, et les **suggestion** justes qui ne
   changent pas le comportement du code. Une **question** reçoit une réponse ; elle
   n'appelle un correctif que si la réponse en révèle un. Chaque correctif testable a
   son test, vérifié en échec sur le code d'avant. Avant de pousser, lance
   `dart run tool/check.dart` ; si une migration change, `npx supabase db reset` puis
   `npx supabase test db`, sur la pile locale, jamais sur la pile tenkko.
4. Réponses, sur chaque fil de ce tour :
   - corrigé : `**thought**: corrigé dans <sha> : <ce qui change>`, puis résous le fil ;
   - question sans changement : `**thought**: <la réponse>`, puis résous le fil ;
   - constat qui ne tient pas : `**thought**: <pourquoi on garde>`, puis résous le fil.
     Un humain peut le rouvrir ;
   - décision qui revient à un humain (produit, coût, sécurité, réglage du dépôt) :
     `**need human answer**` ou `**need human action**`, en mentionnant la personne. Le
     fil reste ouvert.
5. Tour suivant, sur la nouvelle tête, seulement si ce tour a trouvé une **issue**, ou un
   **chore** ou une **question** dont le correctif change le comportement du code.

Fin du cycle : un tour ne trouve aucune **issue** ; les **question** et **chore** du tour
ont leur réponse ou leur correctif ; `dart run tool/check.dart` est vert sur la tête ; la
PR n'a aucun conflit avec `main`. Publie alors une dernière revue « Revue adverse, tour N :
rien de bloquant » et passe la PR en « Ready for review ». Ne fusionne pas (voir
« Branches et PR »). Si un fil attend un humain, publie un seul commentaire de PR
**need human action** ou **need human answer** qui liste ce qui manque et qui doit le faire.
```

## Rappels

- Les commentaires GitHub sont en français, taggés, et portent le pied de page d'attribution.
- Les PR suivent `.github/PULL_REQUEST_TEMPLATE.md`, y compris les « Zones chaudes » en risque `medium` et `high`.
- Les tickets suivent `.github/ISSUE_TEMPLATE/ticket.yml`.
- `.claude/settings.json` interdit la lecture des `.env` et le `git push --force`. Ne cherchez pas à les contourner.
