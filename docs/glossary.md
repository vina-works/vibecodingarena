# Glossaire du domaine

Ce fichier fixe **un seul terme par notion**, dans le code comme dans le produit. Quand on cherche « tout ce qui touche à un profil », on cherche **un** mot, et on trouve tout. C'est la parade contre le code écrit deux fois sous deux noms.

Il décrit l'état du code **au 5 décembre 2026** : l'authentification, les profils et les rôles, plus le vocabulaire d'architecture du monorepo. Le produit lui-même (ce qu'on fait dans l'arène) n'a pas encore de notion nommée : voir « À trancher ». Le glossaire ne remplace ni `supabase/migrations/` ni `packages/shared`, qui restent la source des valeurs stockées : en cas d'écart, ils font foi et on corrige le glossaire.

## Comment l'utiliser

1. **Avant de nommer** une classe, une table, une colonne, un écran ou un libellé : chercher la notion ici. Si elle existe, reprendre son terme, sa forme de code et rien d'autre. Une ligne **à trancher** : garder la forme actuelle du code, sans introduire l'autre.
2. **Une notion nouvelle** entre dans ce fichier **dans la même PR** que le code qui la crée.
3. **Un doublon trouvé en route** (deux noms pour une notion) : ne pas le corriger au passage, une PR fait une tâche. L'ajouter à [Doublons à unifier](#doublons-à-unifier), avec son emplacement, et le signaler sur une issue.
4. **Un mot à deux sens** : l'ajouter à [Homonymes](#homonymes), avec le sens à utiliser dans chaque contexte.
5. Le terme retenu n'est **jamais inventé** : il vient de la base (`supabase/migrations/`), de `packages/shared` ou du code le plus utilisé. Quand rien ne tranche, la ligne est marquée **à trancher** : c'est un arbitrage produit (`AGENTS.md`, « Ce qui ne se code pas »), pas un choix d'agent.

### Lire les tables

| Colonne | Sens |
|---|---|
| **Terme** | Le mot du produit, de la documentation et des messages à l'utilisateur (français). |
| **Code** | L'identifiant tel qu'il existe aujourd'hui, côté Dart et côté SQL. Tout nouveau nom d'identifiant reste en anglais. |
| **Définition** | Ce que c'est, en une phrase, sans jargon. |
| **Ne pas dire** | Les variantes qui existent déjà ou qui circulent : à ne plus introduire. |

Les références `D-xx` renvoient à « Doublons à unifier », `HOM-xx` à « Homonymes » et `A-xx` à « À trancher ».

---

## Comptes et accès

| Terme | Code | Définition | Ne pas dire |
|---|---|---|---|
| **Compte** | `auth.users` (géré par Supabase Auth) | Ce qui permet de se connecter : une adresse e-mail et un mot de passe. Le code applicatif ne lit ni n'écrit cette table. | `user` pour la ligne de cette table (HOM-02) |
| **Profil** | `Profile`, `profiles`, `profile_id` | Les données de l'application attachées à un compte : e-mail, pseudo, rôle. Une ligne par compte, créée automatiquement à l'inscription. | `account`, `utilisateur` (HOM-03) ; seule exception, la colonne `care_recipients.account_id` (voir **Compte Aîné lié**) |
| **Pseudo** | `displayName` (Dart), `display_name` (SQL) ; libellé « Pseudo » à l'écran | Le nom affiché du profil, facultatif, de 1 à 60 caractères. | `username`, `nom`, `name` (D-01) |
| **E-mail** | `email` | L'adresse du compte, aussi copiée dans le profil. | `mail`, `courriel` |
| **Rôle** | `AppRole`, `public.app_role`, `profiles.role` | Ce que le profil a le droit de faire : `user`, `client`, `moderator` ou `admin`. Un seul rôle par profil, `user` par défaut. | `type`, `niveau` |
| **Permission** | `Permission`, `permissionsByRole`, `can(role, permission)` | Un droit précis (`viewOwnProfile`, `editOwnProfile`, `viewAllProfiles`, `changeRoles`). Elles sont listées par rôle, sans hiérarchie : un rôle plus haut n'hérite de rien. | `droit` dans le code (réservé à l'oral), `scope` |
| **Administrateur** | `AppRole.admin`, `'admin'` | Le seul rôle qui peut changer le rôle d'un autre profil, jamais le sien. | `superuser`, `root` |
| **Modérateur** | `AppRole.moderator`, `'moderator'` | Peut lire tous les profils, rien de plus pour l'instant (A-03). | `mod` |
| **Changement de rôle** | `set_user_role(target, new_role)`, `Permission.changeRoles` | L'unique chemin pour modifier un rôle : une fonction SQL réservée aux administrateurs. La colonne `role` n'est jamais modifiable directement. | `update role`, `promote` dans un texte client |
| **Inscription** | `signUp`, `makeSignUp` ; option `showSignUp` d'`AuthGate` | Créer un compte, ce qui crée aussi son profil. Un e-mail de confirmation peut être exigé. Une app peut masquer le lien « S'inscrire » (`showSignUp: false`, app Aîné). | `register`, `signup` en un mot dans un identifiant |
| **Connexion** | `signIn`, `makeSignIn` | Ouvrir une session avec e-mail et mot de passe. | `login` dans un nouvel identifiant (la page existante s'appelle `LoginPage`) |
| **Déconnexion** | `signOut`, `makeSignOut` | Fermer la session. | `logout` |
| **Session** | `Session` (Supabase), `AuthGate` | La connexion en cours d'un appareil. Elle décide de l'écran affiché : connexion, nouveau mot de passe ou accueil. | aucun |
| **Mot de passe oublié** | `requestPasswordReset`, `makeRequestPasswordReset` | La demande d'un e-mail de récupération. Elle répond « envoyé » même si l'adresse est inconnue, pour ne pas révéler quels comptes existent. | `reset password` à l'écran |
| **Récupération** | `passwordRecoveryStarted`, `AuthController.recovering` | L'état où l'utilisateur est arrivé par le lien reçu par e-mail et doit choisir un nouveau mot de passe. | aucun |
| **Nouveau mot de passe** | `updatePassword`, `makeUpdatePassword`, `NewPasswordPage` | L'étape finale de la récupération : un mot de passe d'au moins 8 caractères, saisi deux fois. | aucun |
| **Accueil** | `HomePage` | L'écran affiché une fois connecté. | `dashboard` tant que ce n'en est pas un |

## Architecture du code

| Terme | Code | Définition | Ne pas dire |
|---|---|---|---|
| **App** | `apps/<nom>` ; première app : `apps/mobile` (`vca_mobile`) | Un front end Flutter. Elle ne contient que le démarrage (`main.dart`), le câblage (`app.dart`) et ce qui lui est propre. Trois sont prévues : une web et deux mobiles. | `frontend`, `client` (HOM-01) |
| **App Aîné** | `apps/aine` (`vca_aine`) ; titre à l'écran « Mon espace » | La deuxième app mobile, celle de la personne aidée : texte agrandi, fort contraste, gros boutons. Connexion par e-mail et mot de passe, comme l'app mobile, mais sans lien « S'inscrire » (`AuthGate(showSignUp: false)`) : c'est la famille qui crée le compte. L'accueil salue la personne aidée liée au compte par son nom. | aucun |
| **Package** | `packages/<nom>`, nom Dart `vca_<nom>`, `resolution: workspace` | Un module Dart du monorepo, partagé par les apps. | `module`, `lib` |
| **Feature** | `packages/<nom>` (aujourd'hui `auth`) | Une fonctionnalité métier complète, avec ses trois couches, dans un package. | `module`, `fonctionnalité` dans un nom de dossier |
| **Noyau partagé** | `packages/shared` (`vca_shared`) | Le Dart pur commun : `Result`, `AppError`, rôles et permissions, `Env`, **Clé de comparaison**. Il ne connaît aucune feature. | `core`, `common`, `utils` |
| **API publique** | `lib/vca_<nom>.dart` | Le seul fichier d'un package qu'on a le droit d'importer. Jamais `src/`. | `index.dart` (ancien nom) |
| **Couche** | `domain`, `data`, `presentation` | Une des trois parties d'une feature. Sens des dépendances : presentation vers domain, data vers domain. | `layer` dans un identifiant |
| **Entité** | `Profile` | Un objet métier en Dart pur, dans `domain/entities/`. | `model`, `dto` |
| **Contrat de repository** | `AuthRepository` | L'interface que `data/` doit implémenter, dans `domain/repositories/`. | `service`, `api` |
| **Repository** | `SupabaseAuthRepository` | L'implémentation d'un contrat, dans `data/`. Elle seule parle à Supabase. | `datasource`, `client` (HOM-01) |
| **Use case** | `makeSignIn`, `makeSignUp`… | Une fonction `makeXxx({repository})` qui retourne une fonction ; un fichier par use case. C'est la seule chose que la presentation appelle. | `service`, `interactor`, `action` |
| **Composition** | `composition.dart`, `composeAuth`, `AuthUseCases` | Le câblage : le seul fichier qui connaît les use cases et la data. | `injection`, `di`, `container` |
| **Contrôleur** | `AuthController` | Un `ChangeNotifier` qui tient l'état d'un écran et appelle les use cases. | `bloc`, `viewmodel`, `provider` |
| **Résultat** | `Result<T>`, `Ok`, `Err` | Le retour de tout use case : une valeur ou une erreur attendue. On ne lève pas d'exception pour la validation, l'auth ou la base. | `Either`, `try/catch` pour un cas attendu |
| **Erreur attendue** | `AppError`, `AppErrorCode` (`validation`, `unauthenticated`, `forbidden`, `notFound`, `conflict`, `unexpected`) | Une erreur affichable, avec un message en français pour l'utilisateur. | `Exception`, `Failure` |
| **Environnement** | `Env` (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SITE_URL`) | La configuration injectée au build par `--dart-define`, jamais écrite dans le dépôt. | `config`, `.env` pour le front |
| **Scénario d'acceptation** | `apps/<app>/acceptance/` | Un test écrit et validé par un humain, qui décrit ce que l'utilisateur voit et fait. Une PR de ticket ne le modifie pas. | `e2e`, `test d'intégration` |
| **Clé de comparaison** | `comparisonKey` ; sans retirer les séparateurs, `normalizeForSearch` (`packages/shared`, `text_key.dart`) | La forme sous laquelle deux saisies se comparent : minuscules, sans accents, espaces, tirets ni apostrophes (droite ' et typographique ’). « Saint-Étienne » et « saint etienne » ont la même clé. Sert aux **Suggestions d'activité** et aux doublons de **Centre d'intérêt** (#147). `normalizeForSearch` (minuscules sans accents, séparateurs gardés) sert à la recherche par mot des activités et au tri des membres du cercle. | `slug`, `normalize` seul |
| **Test d'architecture** | `apps/mobile/test/architecture_test.dart` | Le test qui refuse toute dépendance interdite, avec un message qui dit quoi faire. | `lint d'imports` |

## Backend et déploiement

| Terme | Code | Définition | Ne pas dire |
|---|---|---|---|
| **Backend** | `supabase/` | La base Postgres, l'authentification et l'API, hébergés par nous. Rien chez Supabase Cloud. | `serveur`, `API` seul |
| **Migration** | `supabase/migrations/<horodatage>_<nom>.sql` | Un fichier SQL qui change le schéma ou la sécurité. Une migration appliquée ne se modifie jamais : on en écrit une nouvelle. | `patch`, `script SQL` |
| **RLS** | `enable row level security`, `policy` | La sécurité par ligne dans Postgres. C'est la dernière barrière : le front masque, la base refuse. | `permissions` côté base, `ACL` |
| **Test de sécurité** | `supabase/tests/database/*.test.sql` (pgTAP) | Un test qui vérifie ce que la base accepte ou refuse, lancé par `npx supabase test db`. | aucun |
| **Clé publishable** | `SUPABASE_PUBLISHABLE_KEY`, `publishableKey` | La clé publique, qui a sa place dans l'app. | `anon key` dans un nouveau texte (nom hérité de l'ancienne clé `ANON_KEY`) |
| **Clé secrète** | `service_role`, `sb_secret_...` | La clé qui contourne la RLS. Jamais dans le dépôt, jamais dans une app. | aucun |
| **Pile locale** | `npx supabase start`, ports 544xx | La copie du backend sur la machine du développeur. Boîte mail de test : Mailpit (54424). | `emulateur`, `mock` |
| **Pile tenkko** | `~/vibecodingarena/supabase` sur le serveur `tenkko` | Le backend auto-hébergé en ligne, derrière Caddy. | `prod` (aucun autre environnement n'existe encore) |
| **Domaine unique** | `vca.tenkko.fr` | Un seul nom pour l'app et l'API Supabase. Caddy route `/auth/v1`, `/rest/v1`… vers la passerelle et le reste vers l'app. | `api.`, `app.` comme sous-domaines |
| **Passerelle** | Envoy, `127.0.0.1:8000` | Le point d'entrée de l'API Supabase sur le serveur. Seul Caddy y accède. | `gateway`, `kong` (ancienne pile) |
| **Serveur tenkko** | alias SSH `tenkko` | Le serveur Scaleway qui héberge Supabase, l'image de l'app et Caddy. | `VPS` |

## Planning

| Terme | Code | Définition | Ne pas dire |
|---|---|---|---|
| **Indication de statut** | `TaskStatusIndication`, `Task.statusIndication` ; pastille `TaskStatusBadge` | Ce que le planning montre du statut d'une tâche : rouge « Personne » (`a_faire` sans responsable), jaune « En attente », vert « Pris en charge », neutre « À faire » (`a_faire` avec responsable) ou « Fait ». Toujours une couleur et un libellé. Calculée, jamais stockée. | `urgence`, `couleur` pour la notion |
| **Prise en charge** | `TakeTask`, `makeTakeTask`, `TaskRepository.takeTask` ; bouton « Je m'en occupe » | Un membre se désigne responsable d'une tâche sans responsable (`assigned_to`) ; elle passe en `pris_en_charge`. | `assigner`, `réserver` |
| **Ajout d'une tâche** | `CreateTask`, `makeCreateTask`, `TaskRepository.createTask`, `CreateTaskPage` ; bouton « Ajouter une tâche » | Un membre du cercle ajoute une tâche au planning de la personne aidée : titre, type, échéance, note, et montant pour une dépense. Elle naît en `a_faire`, sans responsable. | `insérer`, `nouvelle tâche` dans un identifiant |
| **Marquer faite** | `CompleteTask`, `makeCompleteTask`, `TaskRepository.completeTask` ; bouton « Fait » | Un membre passe une tâche en `fait`, avec une note facultative qui remplace la note de la tâche. Pour une dépense, il choisit aussi le **Payeur** parmi ceux que la base accepte, lui-même par défaut s'il en fait partie. Une tâche sans responsable (`assigned_to`) le reçoit dans la même écriture : celui qui la marque faite. Une tâche qui a déjà un responsable le garde, même posé juste avant par un autre membre. | `terminer`, `clore`, `valider` |
| **Payeur** | `Task.paidBy`, `Task.payerName`, `tasks.paid_by` ; `Payer`, `ListPayers`, `makeListPayers`, `TaskRepository.listPayers` ; champ « Qui a payé ? », ligne « Payeur » du détail | Le membre du cercle qui a réglé une dépense, choisi quand elle est marquée faite. La base refuse un payeur hors du cercle (trigger `tasks_guard_paid_by`) : un membre qui a accepté son invitation, ou le créateur de la personne aidée. Seule une dépense a un payeur (contrainte `tasks_paid_by_expense_only`) : une dépense payée ne change pas de type sans retirer son payeur. Distinct du responsable (`assigned_to`) : on peut s'occuper d'une course et laisser un autre la payer. | `payé par`, `payer` (anglais) dans un texte, `acheteur` |
| **Compteur d'équité** | `EquityCounter`, `EquityShare`, `GetEquityCounter`, `makeGetEquityCounter`, `CanSeeEquityCounter`, `makeCanSeeEquityCounter`, `TaskRepository.isPrincipal` ; vue « Équité » du planning | Qui fait quoi, qui paie quoi dans le cercle d'une personne aidée : pour chaque membre qui a accepté son invitation, le nombre de tâches `fait` dont il est le responsable (`assigned_to`) et la somme des dépenses `fait` dont il est le **Payeur**. Un membre sans tâche ni dépense apparaît à zéro. Calculé, jamais stocké. Seul l'aidant principal (rôle `principal`, invitation acceptée) le voit : c'est un choix d'affichage, tout membre lit déjà ces tâches. Le planning vérifie ce rôle seul (`CanSeeEquityCounter`) pour afficher la vue, et ne calcule le compteur qu'à son ouverture. | `score`, `classement`, `balance` |
| **Dictée** | `packages/dictation` (`vca_dictation`), `Dictation`, `DictateAndExtract`, `makeDictateAndExtract` | Un message vocal de l'aidant, transcrit sur le téléphone : l'audio ne le quitte jamais. Seul le texte part à l'extraction. | `mémo vocal`, `voice`, `enregistrement` pour la notion |
| **Transcription** | `Transcriber` | Le passage de l'audio d'une dictée au texte, en français, sur l'appareil. | `speech-to-text`, `reconnaissance vocale` dans un identifiant |
| **Enregistreur** | `AudioRecorder` | Le micro du téléphone, ouvert le temps d'une dictée. Il range l'audio sur l'appareil pour la transcription. | `micro` dans un identifiant |
| **Extraction** | `ItemExtractor`, Edge Function `extract-items` | Le passage du texte d'une dictée aux propositions. Elle n'écrit rien en base. | `analyse`, `parsing` pour la notion |
| **Proposition** | `Proposals`, `ProposedTask`, `ProposedTaskType`, `ProposedExpense` | Une tâche ou une dépense tirée d'une dictée, pas encore enregistrée : l'aidant la vérifie avant l'ajout (FAM-10). Une tâche proposée garde les types et champs d'une tâche ; une dépense proposée a un titre, un montant et une date facultative. | `suggestion`, `brouillon`, `draft` |
| **Ajout des propositions** | `AddProposals`, `makeAddProposals`, `ProposalsAdding`, `TaskAdder` ; bouton « Enregistrer » | L'aidant a corrigé ou retiré des propositions, puis les ajoute au planning : une tâche par proposition retenue, la dépense devenant une tâche `depense` avec son montant. Tout est vérifié avant la première écriture ; si une partie échoue, l'écran dit lesquelles restent à enregistrer. `TaskAdder` passe par l'ajout d'une tâche (`CreateTask`). | `valider`, `importer`, `sauvegarder` dans un identifiant |

## Homonymes

| Réf. | Mot | Sens à employer |
|---|---|---|
| HOM-01 | **client** | Quatre sens dans le dépôt. (1) Le rôle `client` (`AppRole.client`) : un profil de type client. (2) `SupabaseClient`, l'objet du SDK qui parle à l'API : toujours préciser « client Supabase ». (3) Le front end d'un utilisateur : dire « app ». (4) Le « client » d'un produit : pas encore défini (A-02). Pas de variable `client` seule hors du SDK. |
| HOM-02 | **user** | Le rôle `user` (`AppRole.user`, `'user'`) est le rôle par défaut d'un profil. `auth.users` est la table des comptes de Supabase. Dans un texte pour l'utilisateur, dire « toi » (tutoiement) ou « compte », jamais « user ». |
| HOM-03 | **compte / profil** | Le **compte** (`auth.users`) sert à se connecter ; le **profil** (`profiles`) porte les données de l'application et le rôle. Le code applicatif ne manipule que le profil. |
| HOM-04 | **App** | `App` (le widget racine), `AppRole`, `AppError` : le préfixe veut dire « de l'application entière ». `apps/<nom>` désigne un front end. Dire « app » seul pour un front end, « application » pour l'ensemble du produit. |
| HOM-05 | **session** | La session d'authentification Supabase (connexion d'un appareil). Ne pas l'employer pour une session de travail d'un agent ou d'un terminal : préciser. |
| HOM-06 | **staff** | Deux sens. (1) Le personnel d'une structure : les comptes rattachés par `organization_staff` (`is_staff_of_activity`). (2) Dans `profiles_select_staff`, les rôles `admin` et `moderator`. Dans un texte, dire « personnel de la structure » ou « modération », jamais « staff » seul. |
| HOM-07 | **enregistrement** | Deux sens sur l'écran « Ajout par dictée ». (1) L'audio que capte l'enregistreur (`AudioRecorder`, « Enregistrement en cours »). (2) Le bouton « Enregistrer », qui fait l'ajout des propositions (`AddProposals`). Pour le second, le nom de la notion est « ajout des propositions », jamais « enregistrement » ; le verbe « enregistrer » reste pour le bouton et ses messages (« Restent à enregistrer »). |
| HOM-08 | **suggestion / proposer** | Sur l'écran Activités, une **Suggestion d'activité** est une activité mise en avant selon le profil du proche ; « Proposer à mon proche » crée une **Inscription** `proposee`. Sur l'écran « Ajout par dictée », une **Proposition** est une tâche tirée d'une dictée. Ne jamais appeler une suggestion « proposée », ni une proposition de dictée « suggestion ». |
| HOM-09 | **import** | Deux sens. (1) **Import de la base d'activités** : le chargement serveur d'un fichier source, par un superutilisateur, avec `external_id`. (2) L'**import CSV de programmes** : l'écran « Importer un programme (CSV) » du personnel d'une structure, qui crée des activités une à une par l'app (`ImportCsvActivitiesDialog`) et ne pose aucun champ d'import. Dire le terme complet. |

## À trancher

Un arbitrage produit, pas un choix d'agent. En attendant, garder la forme actuelle et ne pas introduire l'autre.

| Réf. | Question | Aujourd'hui |
|---|---|---|
| A-01 | **Le vocabulaire du produit** : le dépôt ne nomme encore aucune notion de l'arène (défi, partie, joueur, classement…). Quels termes, au singulier, et lesquels sont des tables ? | Aucune notion produit dans le code. Ne rien inventer : demander, puis ajouter la ligne dans la PR qui crée la notion. |
| A-02 | **Le sens de « client »** : le rôle existe (`client`) mais il a les mêmes permissions qu'`user`. Qui est-ce dans le produit ? | Rôle conservé, sans permission propre. |
| A-03 | **Le périmètre du modérateur** : il lit tous les profils. Que peut-il modifier ou masquer ? | Lecture seule des profils. |

## Doublons à unifier

Une notion écrite sous deux noms dans le code, à unifier dans une PR à part.

| Réf. | Notion | Formes | Où | Cible |
|---|---|---|---|---|
| D-01 | Pseudo | `displayName` (Dart) et `display_name` (SQL) | `packages/auth`, `profiles` | Pas un vrai doublon : la casse suit la langue. À ne pas « corriger ». Le mot du produit reste « pseudo ». |
| D-02 | Nom de la personne | `profiles.full_name` et `profiles.display_name` (pseudo) | `profiles`, `packages/circle` (`CircleMember.fullName`, `displayName`) | Décision de Terence : les écrans montrent le pseudo (`display_name`). `full_name` reste en base, à unifier dans une PR à part. |

| D-03 | Type d'une tâche | `TaskType` et `ProposedTaskType` | `packages/tasks`, `packages/dictation` | Mêmes valeurs que `tasks.type`. La copie vient de ce que `vca_tasks` n'exportait pas `TaskType`. Il l'exporte depuis FAM-10 : reste à unifier, dans une PR à part. |
| D-05 | Invitation au cercle | la ligne en attente de `circle_members` (`joined_at` vide) et `circle_invitations` | `circle_members`, `circle_invitations` | Tranché dans #158 : on invite seulement par lien. L'ancien chemin est fermé, plus personne ne crée de ligne en attente ni ne remplit son `joined_at` par l'API, et `is_in_circle` ne la compte plus. Seules les lignes en attente d'avant #158 subsistent : le cercle et l'invité les voient comme « Invité » jusqu'à leur retrait, ou jusqu'à ce que `accept_circle_invitation` les remplace quand l'invité rejoint par le lien. |
| D-06 | Faire partie du cercle | `is_in_circle` et `is_joined_in_circle` | `circle_members`, `circle_invitations` | Même prédicat depuis #158 : le créateur de la personne aidée, ou un membre qui a accepté. Garder `is_in_circle`, à unifier dans #191. |

*Aucun autre doublon repéré au 6 décembre 2026.*

## Entraide et activités (domaine)

| Terme | Code | Définition | Ne pas dire |
|---|---|---|---|
| **Structure** | `Organization`, `organizations`, `organization_id` | Une organisation partenaire : `association`, `ccas`, `ehpad` ou `mairie`, ou, quand elle vient d'un **Import de la base d'activités**, `office_tourisme`, `collectivite`, `lieu_culturel`, `mediatheque` ou `autre`. `create_organization` n'accepte que les quatre premiers types : un compte ne se déclare pas office de tourisme. Un compte y est rattaché par `organization_staff` (voir **Rattachement**). | `org`, `entité`, `partenaire` dans le code |
| **Rattachement** | `organization_staff`, `my_organization_id()` | Le lien entre un compte et sa structure : une ligne de `organization_staff` (`profile_id`, `organization_id`), une structure au plus par compte. Posé uniquement par `create_organization`, qui crée la structure et y rattache son créateur. Chacun lit le sien, par `my_organization_id()` ou sa propre ligne. Table de la feature structures, pas de `profiles` (règle 8). | `profiles.organization_id` (supprimée, #85) |
| **Personne aidée** | `CareRecipient`, `care_recipients`, `care_recipient_id` | Le proche âgé au centre du cercle familial. | `senior`, `patient`, `bénéficiaire` dans le code |
| **Compte Aîné lié** | `care_recipients.account_id`, `my_care_recipient_id()` ; côté Dart `GetLinkedCareRecipient`, `makeGetLinkedCareRecipient`, `CareRecipientRepository.linkedCareRecipient` | Le compte avec lequel la personne aidée se connecte à l'app Aîné. La famille le crée pour elle ; seule l'Edge Function `create-elder-account` (#96, à venir), avec la clé service, remplit `account_id`, jamais l'API. Un compte au plus par personne aidée. La clé étrangère passe par `profiles.id`, égal à l'id du compte (HOM-03) : `account_id` est le nom fixé par le ticket #95. Le compte lié lit sa propre fiche, sans être membre du cercle. | `profile_id`, `elder_id`, `user_id` pour cette colonne |
| **Ville du proche** | `care_recipients.city`, `CareRecipient.city` ; côté Dart `UpdateCareRecipientCity`, `makeUpdateCareRecipientCity`, `CareRecipientCitySection` ; libellé « Ville de ton proche » | La ville où vit la personne aidée, en texte libre de 2 à 100 caractères, facultative. Saisie à la création de la personne aidée, modifiée ou effacée ensuite par le cercle (`is_in_circle`), jamais par le compte Aîné lié ni par la structure. Sert aux **Suggestions d'activité**. Ce n'est ni une adresse ni une position. | `town`, `localisation`, `adresse` ; `location`, réservé au lieu d'une **Activité** (`activities.location`) |
| **Centre d'intérêt** | `care_recipients.interests` (`text[]`), `care_recipient_interests_valid`, `CareRecipient.interests` ; côté Dart `SuggestionCriteria.interests`, `UpdateCareRecipientInterests`, `makeUpdateCareRecipientInterests`, `addCareRecipientInterest`, `CareRecipientInterestsSection`, `CareRecipientInterestsField` ; libellés « Centre d'intérêt à ajouter », « Les centres d'intérêt de ... » | Un goût de la personne aidée (« Musique », « Jeux »...), en texte libre, sans liste fermée. Saisi en étiquettes à la création de la personne aidée, modifié ensuite par le cercle (`is_in_circle`), comme la **Ville du proche** (#140). Chacun fait 1 à 60 caractères, sans espaces autour ; 20 au plus ; pas de doublon, comparé par la **Clé de comparaison** (sans casse, accents, espaces, tirets ni apostrophes), comme le thème dans les **Suggestions d'activité**. La base refuse aussi un élément vide, de plus de 60 caractères ou entouré d'espaces, et plus de 20 éléments (contrainte `care_recipients_interests_check`, #145) ; le doublon n'est vérifié que par l'app. | `hobby`, `passion`, `tag` |
| **Suggestion d'activité** | `suggestActivities`, `SuggestionCriteria`, `LoadSuggestionCriteria`, `makeLoadSuggestionCriteria`, `SuggestionCriteriaRepository` ; section « Suggestions pour ton proche » de l'écran Activités | Une activité à venir mise en avant pour la personne aidée choisie (#28). Parmi les activités à venir que le membre voit déjà, elle est suggérée si son thème (`activities.theme`) est égal à un **Centre d'intérêt**, ou si la **Ville du proche** apparaît dans son lieu (`activities.location`) ou dans l'adresse de sa structure (`organizations.address`). Les deux comparaisons ignorent la casse, les accents, les espaces, les tirets et les apostrophes (droite ' et typographique ’) : « Saint-Étienne » trouve « saint etienne », « L'Isle-Adam » trouve « L Isle Adam » (#136). Celles qui remplissent les deux critères passent en premier, puis par date. Sans intérêt ni ville, pas de section : une phrase invite à renseigner la ville ou les centres d'intérêt (#147). Calculée dans l'app, sans table. Ce n'est ni une **Proposition** (dictée) ni une **Inscription** `proposee` (HOM-08). | `recommandation`, `proposition` |
| **Cercle familial** | `CircleMember`, `circle_members` | Les proches liés à une personne aidée, avec le rôle `principal` ou `membre`. | `groupe`, `famille` dans un identifiant |
| **Invitation au cercle** | `CircleInvitation`, `circle_invitations` ; fonctions `create_circle_invitation`, `revoke_circle_invitation`, `is_joined_in_circle` | Une adresse e-mail invitée à rejoindre le cercle d'une personne aidée (#13). Seul l'aidant principal (le créateur de la personne aidée, ou un `principal` qui a accepté) l'envoie et la révoque. Elle vaut 7 jours. Tout le cercle qui a accepté la lit. Inviter de nouveau la même adresse révoque la précédente. Plafonds : 20 en attente par cercle, 10 créées par compte et par heure. Son e-mail part du serveur, une seule fois, par l'Edge Function `send-circle-invitation`, qui remplit `email_sent_at`. | `invite`, `parrainage` |
| **Lien d'invitation** | `https://vca.tenkko.fr/invitation?token=...` | L'URL qui porte le **Jeton d'invitation**, la même que dans le QR code. Elle vaut pour quiconque l'ouvre. | `lien magique`, `code` |
| **Jeton d'invitation** | `token` (rendu une seule fois par `create_circle_invitation`), `circle_invitations.token_hash` | 32 octets aléatoires en base64url, 43 caractères. Jamais stocké en clair : la base garde son empreinte sha256, que personne ne lit par l'API. | `code`, `mot de passe` |
| **Rejoindre le cercle** | `AcceptCircleInvitation`, `accept_circle_invitation` ; bouton « Rejoindre le cercle » | Accepter une **Invitation au cercle** depuis le **Lien d'invitation**. L'invité entre avec le rôle `membre` ; son éventuelle ligne en attente de `circle_members` est remplacée, même si elle portait `principal`. Le **Jeton d'invitation** se consomme une seule fois : un autre compte reçoit ensuite « déjà utilisé ». Qui fait déjà partie du cercle reçoit « déjà membre » sans consommer le jeton. | `accepter` dans un libellé, `s'inscrire` |
| **Invité** | statut « Invité » | Le statut d'une **Invitation au cercle** en attente : ni acceptée, ni révoquée, ni expirée. C'est le statut d'une invitation, pas d'une personne : la ligne en attente de `circle_members` est l'autre forme, voir D-05. | `en attente` comme libellé |
| **Création du compte Aîné** | `CreateElderAccount`, `makeCreateElderAccount`, `ElderAccountRepository`, `ElderAccountPage`, Edge Function `create-elder-account` ; bouton « Créer son compte Aîné » | L'aidant principal du cercle crée, depuis l'app Famille, le compte avec lequel la personne aidée se connecte à l'app Aîné : son propre e-mail et un mot de passe, qu'il lui transmet ensuite. Le compte créé est le **Compte Aîné lié** (#95). | `compte senior`, `compte patient` |
| **Numéro SOS** | `circle_members.phone_shared_with_elder`, `my_sos_contact()` | Le nom et le téléphone de l'aidant principal, que le bouton SOS de l'app Aîné appelle. Rendu au seul compte Aîné lié, et seulement si l'aidant a choisi de partager son numéro dans ce cercle (décoché par défaut, coché par lui seul). Le numéro d'un simple membre n'est jamais rendu. | `numéro d'urgence`, `contact d'urgence`, `emergency` |
| **Bouton SOS** | `SosButton`, `SosContact`, `GetSosContact`, `fetchSosContact`, `CallPlatform`, `MethodChannelCallPlatform`, `PlaceSosCall`, `makePlaceSosCall`, `SosCallOutcome` ; libellé « Appeler », canal Android `works.vina.vibecodingarena.aine/call` | Le grand bouton rouge de l'accueil de l'app Aîné, toujours visible. Un appui appelle le **Numéro SOS** : appel direct si l'autorisation Android `CALL_PHONE` est accordée ou l'est à l'instant, clavier d'appel prérempli sinon. Aucune confirmation à lire. Sans numéro partagé, le bouton reste visible, désactivé, et une phrase invite à demander à sa famille. L'app décide, le canal Android exécute. | `bouton d'urgence`, `appel d'urgence`, `emergency` |
| **Tâche** | `Task`, `tasks`, `task_id` | Une action du planning partagé (`rdv`, `course`, `depense`, `accompagnement`), avec un statut (`a_faire`, `en_attente`, `pris_en_charge`, `fait`). | `todo`, `event` |
| **Activité** | `Activity`, `activities`, `activity_id` | Une animation publiée par une structure, avec horaire (`starts_at`, `ends_at`), lieu, places (`capacity`), thème et photos (`photos`). Les places (`capacity`) sont facultatives : vides, elles veulent dire « non communiqué » ; zéro est refusé. | `atelier`, `événement` dans le code |
| **Import de la base d'activités** | `external_id`, `price_type`, `price_eur`, `latitude`, `longitude`, `registration_url`, `source_url` | Le chargement, par un superutilisateur (`tool/import_activities`), d'activités et de structures venues d'un fichier source (agendas des mairies, offices de tourisme, médiathèques). Chaque ligne garde son **identifiant externe** (`external_id`, unique, par exemple `MAIRIE-01004`), ce qui permet de relancer l'import sans doublon. Le tarif (`price_type` : `gratuit`, `payant`, `a_preciser`, et `price_eur`), la position (`latitude`, `longitude`), le lien d'inscription et le lien de la source ne s'écrivent que par l'import, jamais par l'app ni par le personnel d'une structure. À ne pas confondre avec l'**import CSV de programmes** (HOM-09). Le thème importé est libellé en français (« Repas et convivialité »), jamais en code. | `scraping`, `feed`, `sync` |
| **Inscription** | `Registration`, `registrations` | La participation d'une personne aidée à une activité : proposée (`proposee`), acceptée (`acceptee`, liée à une tâche `accompagnement`) ou refusée (`refusee`). | `participation`, `booking` |
| **Résident** | `care_recipients.ehpad_id`, `is_my_resident` | Une personne aidée hébergée par un EHPAD. Une structure n'inscrit à ses activités et ne suit dans son journal que ses résidents ; la famille, elle, inscrit son proche à toute activité. | `pensionnaire` |
| **Journal EHPAD** | `JournalEntry`, `journal_entries` | Une nouvelle publiée par un EHPAD pour informer le cercle familial d'un résident. | `news`, `post` |
| **Carnet du mois** | `monthly_recaps`, bucket `monthly-recaps`, `period_month`, `storage_path`, `summary_stats`, `generated_at`, job `generate-monthly-recaps` | Le PDF souvenir mensuel généré pour une **Personne aidée** à partir des données partagées du mois, enregistré dans le bucket privé `monthly-recaps` et indexé dans `monthly_recaps` (un par couple personne aidée et mois `YYYY-MM`). Lisible par le **Cercle familial**, le **Compte Aîné lié** et l'EHPAD du **Résident**, jamais écrit directement par l'API client. | `rapport`, `bilan`, `newsletter` |
| **Aperçu de l'invitation** | `InvitationPreview`, `InvitationStatus`, `PreviewCircleInvitation`, `circle_invitation_preview` ; `AcceptInvitationOutcome` pour le résultat de **Rejoindre le cercle** | Ce que montre un **Lien d'invitation** avant de rejoindre le cercle : son statut (valable, expiré, déjà utilisé, annulé, déjà membre, inconnu), et les noms de la personne aidée et de qui invite, seulement si le lien est valable ou si la personne est déjà membre. Ne consomme pas l'invitation. | `prévisualisation`, `preview` dans un texte |
| **Lecture de document (OCR)** | `packages/ocr` (`vca_ocr`), `OcrImageInput`, `OcrResult`, `ExtractTextFromImage`, `OcrController`, `OcrScanDialog`, `OcrActivityDraft`, `parseActivityFromOcrText` ; bouton « Importer une affiche (OCR) » | Extraction optique de texte depuis une photo ou affiche d'activité via la passerelle OCR (`POST /ocr`) pour pré-remplir le formulaire de publication d'une **Activité** sans rien enregistrer avant confirmation de l'organisateur (#181, WEB-08). | `scan IA`, `vision`, `ocrisation` |
