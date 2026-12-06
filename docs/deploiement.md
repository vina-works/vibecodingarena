# Déploiement sur tenkko (Supabase auto-hébergé + app web)

Tout tourne sur le serveur Scaleway `tenkko` (alias SSH `tenkko`), derrière Caddy. Rien n'est hébergé chez Supabase Cloud.

## État

- Pile Supabase installée dans `~/vibecodingarena/supabase` sur tenkko, démarrée, tous les conteneurs sains. Passerelle sur `127.0.0.1:8000`, pooler Postgres sur `127.0.0.1:5432` et `6543`. Aucun port n'est ouvert sur Internet.
- Trois apps, trois noms, une image Docker chacune :

| App | Dossier | Domaine | Conteneur | Port local |
|---|---|---|---|---|
| Famille | `apps/mobile` | `famille.tenkko.fr` | `vca-famille` | `127.0.0.1:8084` |
| Aîné | `apps/aine` | `aine.tenkko.fr` | `vca-aine` | `127.0.0.1:8085` |
| Espace partenaire | `apps/web` | `partenaire.tenkko.fr` | `vca-partenaire` | `127.0.0.1:8086` |

- Chaque domaine sert son app et l'API Supabase sur les mêmes chemins (même origine, pas de CORS). L'API reste la même pile : `famille.tenkko.fr/auth/v1`, `aine.tenkko.fr/auth/v1` et `partenaire.tenkko.fr/auth/v1` parlent à la même base. `famille.tenkko.fr` est le nom de référence de la pile (`SITE_URL`, `API_EXTERNAL_URL`, liens des e-mails).
- `vca.tenkko.fr` est supprimé. `simone.tenkko.fr` sert la landing page (`landing/`, statique) depuis le conteneur `vca-landing`, sur `127.0.0.1:8087` (section 3 bis).
- Reste à faire : SMTP.

## Mettre à jour en une commande

`tool/deploy-tenkko.ps1` fait les étapes décrites plus bas, pour la partie que tu choisis. Il déploie une révision de git (par défaut `origin/main`), jamais ton dossier de travail : ce qui n'est pas commité ne part pas.

```powershell
.\tool\deploy-tenkko.ps1                              # menu : tu choisis quoi mettre à jour
.\tool\deploy-tenkko.ps1 -Cible famille              # une app
.\tool\deploy-tenkko.ps1 -Cible aine,partenaire      # plusieurs
.\tool\deploy-tenkko.ps1 -Cible tout                 # migrations, fonctions, les trois apps, landing
.\tool\deploy-tenkko.ps1 -Cible migrations -DryRun   # montre sans rien modifier (les lectures sur le serveur ont lieu)
```

| Cible | Ce qui se passe |
|---|---|
| `famille`, `aine`, `partenaire` | Construit l'image sur le serveur, relance le conteneur, attend qu'il soit sain. S'il ne l'est pas, le script relance l'ancienne image, qui reste en `:latest` ; `:previous` sert au retour à la main après un déploiement réussi. |
| `landing` | Copie `landing/` et rétablit les droits de lecture (section 3 bis). Une page retirée du dépôt reste sur le serveur : la supprimer à la main. |
| `fonctions` | Copie les Edge Functions, sans les tests, puis recrée le service `functions` (sans cela il garde l'ancien code). Les fonctions Stripe n'y vont qu'avec `-AvecStripe`, une fois les clés `STRIPE_*` posées sur le serveur. |
| `migrations` | Liste celles que la base n'a pas encore, demande confirmation (`-Oui` pour s'en passer, refusé si l'une est plus ancienne que la dernière appliquée), sauvegarde la base dans `~/backups`, puis applique chaque migration et son inscription dans une même transaction (une migration qui contient elle-même `begin` ou `commit` sort de ce cadre : aucune ne le fait aujourd'hui). S'arrête à la première erreur. Refusée si la révision n'est pas dans `origin/main`. |

Quand tu en cites plusieurs, l'ordre est toujours : migrations, fonctions, apps, landing. Les autres options : `-Ref` (une autre révision que `origin/main`) et `-Serveur` (un autre alias SSH). Le script vérifie ensuite les adresses publiques (`/healthz`, landing, fonctions). Une migration `risk:high` se déploie après la fusion de sa PR et l'accord de Terence, comme le reste.

## Prérequis sur le serveur

L'utilisateur `terence` doit pouvoir lancer Docker (groupe `docker`, déjà fait). Les ports 8080 à 8083 de 127.0.0.1 sont pris par d'autres services : ne pas les réutiliser. Vérifier `ss -tlnp` avant d'en choisir un nouveau. Les trois apps prennent `127.0.0.1:8084`, `8085` et `8086`.

## 1. Supabase auto-hébergé

Installation (déjà faite, à refaire sur un autre serveur) :

```
ssh tenkko
mkdir -p ~/vibecodingarena && cd ~/vibecodingarena
git clone --depth 1 --filter=blob:none --sparse https://github.com/supabase/supabase supabase-src
(cd supabase-src && git sparse-checkout set docker)
cp supabase-src/docker/setup.sh . && sh setup.sh -y --skip-deps --project-dir supabase
```

Le script génère les secrets dans `supabase/.env`. Pour les relire : `sh run.sh secrets`. Les ranger dans Vaultwarden, ne jamais les coller dans un ticket, une PR ou un chat.

Docker contourne le pare-feu : dans `docker-compose.yml`, préfixer chaque port publié par `127.0.0.1:` (passerelle `api-gw`, et `supavisor` pour 5432 et 6543). Vérifier ensuite avec `ss -tlnp` que seuls 22, 80 et 443 écoutent hors de 127.0.0.1.

```
cd ~/vibecodingarena/supabase
sh run.sh start      # docker compose up -d --wait
sh run.sh status
```

Régler dans `.env` puis `sh run.sh recreate` :

- `SUPABASE_PUBLIC_URL` = `https://famille.tenkko.fr` et `API_EXTERNAL_URL` = `https://famille.tenkko.fr/auth/v1`
- `SITE_URL` = `https://famille.tenkko.fr` : les liens d'invitation et le retour de Stripe vont vers l'app Famille
- `ADDITIONAL_REDIRECT_URLS` = `https://famille.tenkko.fr,https://aine.tenkko.fr,https://partenaire.tenkko.fr` : l'adresse des trois apps, sinon le lien de récupération du mot de passe est refusé
- `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_ADMIN_EMAIL`, `SMTP_SENDER_NAME` : un vrai SMTP. Sans lui, l'inscription (confirmation) et la récupération du mot de passe ne peuvent pas envoyer d'e-mail
- Modèles français de `supabase/templates/` : `GOTRUE_MAILER_TEMPLATES_RECOVERY` et `GOTRUE_MAILER_TEMPLATES_CONFIRMATION` (adresse où le conteneur `auth` peut lire les fichiers), avec les sujets `GOTRUE_MAILER_SUBJECTS_*`

## 2. Appliquer les migrations

Le port Postgres n'est pas exposé : on passe par le conteneur, depuis ce dépôt, dans une transaction. Pour chaque nouveau fichier de `supabase/migrations/` :

```
cat supabase/migrations/<fichier>.sql | ssh tenkko 'docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -1'
```

Puis enregistrer la version dans l'historique (même table que la CLI Supabase) :

```
ssh tenkko 'docker exec supabase-db psql -U postgres -d postgres -c "insert into supabase_migrations.schema_migrations (version, name) values (''<horodatage>'', ''<nom>'')"'
```

Ne jamais modifier une migration déjà appliquée : une nouvelle migration. Les tests de sécurité se lancent en local (`npx supabase test db`), pas sur le serveur.

## 3. Images des apps

Une image par app, depuis la racine du dépôt (le workspace a besoin de `apps/` et de `packages/`). `APP_DIR` choisit l'app compilée en web, `SUPABASE_URL` est l'adresse de l'app elle-même. Les valeurs sont figées dans le JavaScript au build : changer d'URL impose de reconstruire. Seule la clé publishable va ici, jamais la clé secrète.

```
KEY=<SUPABASE_PUBLISHABLE_KEY de supabase/.env>
docker build -t vca-famille    --build-arg APP_DIR=apps/mobile --build-arg SUPABASE_URL=https://famille.tenkko.fr    --build-arg SUPABASE_PUBLISHABLE_KEY=$KEY .
docker build -t vca-aine       --build-arg APP_DIR=apps/aine   --build-arg SUPABASE_URL=https://aine.tenkko.fr       --build-arg SUPABASE_PUBLISHABLE_KEY=$KEY .
docker build -t vca-partenaire --build-arg APP_DIR=apps/web    --build-arg SUPABASE_URL=https://partenaire.tenkko.fr --build-arg SUPABASE_PUBLISHABLE_KEY=$KEY .
```

`--build-arg SITE_URL=https://famille.tenkko.fr`, `--build-arg OCR_API_URL=...` et `--build-arg STT_API_URL=...` sont facultatifs, mais figés au build : sans `OCR_API_URL` et `STT_API_URL`, les boutons de lecture de document et de dictée ne s'affichent pas. En production, les trois images reçoivent les trois.

Sur le serveur, un conteneur par image :

```
docker run -d --name vca-famille    --restart unless-stopped -p 127.0.0.1:8084:8080 vca-famille
docker run -d --name vca-aine       --restart unless-stopped -p 127.0.0.1:8085:8080 vca-aine
docker run -d --name vca-partenaire --restart unless-stopped -p 127.0.0.1:8086:8080 vca-partenaire
```

Sans Docker sur le serveur pour construire (ou pour gagner du temps), construire en local avec `--platform linux/amd64` puis transférer : `docker save vca-famille | gzip | ssh tenkko 'gunzip | docker load'`. Pour mettre à jour une app : reconstruire son image, la transférer, puis `docker rm -f vca-<app>` et relancer le `docker run` ci-dessus.

## 3 bis. Landing page

HTML statique, sans build : un nginx sans root sert le dossier `landing/` copié sur le serveur.

```
tar -C landing -cf - . | ssh tenkko 'mkdir -p ~/landing && find ~/landing -mindepth 1 -delete && tar -C ~/landing -xf -'
ssh tenkko 'docker rm -f vca-landing; docker run -d --name vca-landing --restart unless-stopped -p 127.0.0.1:8087:8080 -v ~/landing:/usr/share/nginx/html:ro nginxinc/nginx-unprivileged:1.27-alpine'
```

Pour mettre la page à jour, relancer la première commande seule, sans redémarrer le conteneur : elle vide le dossier sans le supprimer. Ne jamais supprimer `~/landing` lui-même : le conteneur resterait branché sur l'ancien dossier, qui serait vide. L'enregistrement DNS `simone` se crée comme ceux des apps (section 4).

Depuis Windows, `tar` dans un tube PowerShell abîme les fichiers binaires (polices, images) : copier avec `scp` à la place, puis rendre le dossier lisible. `scp -r` crée les sous-dossiers en `drwx------` ; le conteneur nginx tourne avec un autre utilisateur et répond alors `403 Forbidden` (`Permission denied` dans `docker logs vca-landing`).

```
scp -r landing/. tenkko:~/landing/
ssh tenkko 'chmod -R a+rX ~/landing'
```

`scp` ajoute et remplace des fichiers sans supprimer ceux que `main` a retirés : les supprimer à la main sur le serveur.

## 4. Caddy

Sur tenkko, chaque app a son fichier dans `/opt/<app>/Caddyfile`, importé par `/etc/caddy/Caddyfile`. Ces fichiers appartiennent à root : il faut `sudo`.

`deploy/Caddyfile` déclare les trois domaines des apps et celui de la landing (qui n'a pas d'API). Pour chacun, il envoie `/auth/v1`, `/rest/v1`, `/realtime/v1`, `/storage/v1`, `/functions/v1` et `/graphql/v1` vers la passerelle (`127.0.0.1:8000`), et tout le reste vers l'app. Studio n'est pas exposé. Pas de CORS à régler : l'app et l'API ont la même origine.

```
sudo cp deploy/Caddyfile /opt/vibecodingarena/Caddyfile
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl reload caddy
```

Le fichier est déjà importé par `/etc/caddy/Caddyfile` (`import /opt/vibecodingarena/Caddyfile`). Sur un nouveau serveur : `echo 'import /opt/vibecodingarena/Caddyfile' | sudo tee -a /etc/caddy/Caddyfile`.

Le DNS doit exister avant le rechargement, sinon Caddy n'obtient pas de certificat :

```
scw dns record add dns-zone=tenkko.fr name=famille    type=A data=<IP de tenkko> ttl=300
scw dns record add dns-zone=tenkko.fr name=aine       type=A data=<IP de tenkko> ttl=300
scw dns record add dns-zone=tenkko.fr name=partenaire type=A data=<IP de tenkko> ttl=300
```

`reverse_proxy` laisse passer les WebSockets (Realtime).

## 5. Edge Function `extract-items`

La fonction tire des tâches et des dépenses d'une dictée (FAM-09). Elle n'écrit rien en base. La clé `OPENROUTER_API_KEY` est déjà posée sur tenkko et transmise au service `functions` par `docker-compose.yml` : rien à ajouter.

Depuis un poste qui a le dépôt à jour sur `main` :

```
scp -r supabase/functions/extract-items tenkko:~/vibecodingarena/supabase/volumes/functions/
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose restart functions'
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs --tail 20 functions'
```

Vérifier ensuite :

- Sans jeton, la fonction refuse : `curl -s -o /dev/null -w '%{http_code}' -X POST https://famille.tenkko.fr/functions/v1/extract-items` répond 401.
- Dans l'app, une dictée sur un proche de ton cercle renvoie des propositions ; sur un proche hors de ton cercle, la fonction répond 403.
- Les logs du service `functions` ne contiennent jamais le texte dicté ni la clé : seuls les statuts d'erreur y figurent.

## 6. Edge Function `create-elder-account`

La fonction crée le compte Aîné d'une personne aidée (AIN-01). Seul l'aidant principal du cercle, qui a accepté son invitation, peut l'appeler. Elle crée l'utilisateur avec l'API d'administration de l'Auth, e-mail confirmé d'office (aucun SMTP nécessaire), puis remplit `care_recipients.account_id`. Si la liaison échoue, elle supprime l'utilisateur créé.

Si la réponse de l'Auth se perd, l'utilisateur existe mais n'est lié à personne. La fonction marque chaque utilisateur qu'elle crée (`app_metadata.elder_for`, l'identifiant de la personne aidée). Au nouvel essai, quand l'Auth répond « adresse déjà utilisée », elle reprend ce compte, remplace son mot de passe par celui de la demande et le lie. Elle ne le reprend que s'il porte cette marque pour cette même personne aidée, ne s'est jamais connecté et n'a aucune trace (lien, cercle, structure, rôle autre que `user`). Sinon elle répond 409 comme avant. Un compte repris n'est jamais supprimé. Un utilisateur orphelin créé avant cette marque ne se reprend pas : le supprimer à la main dans `auth.users`.

Contrat : `POST { care_recipient_id, email, password }` avec le jeton de l'appelant. Elle répond `201 { account_id }`, ou `400`, `401`, `403`, `409` avec `{ message }`, une phrase en français.

Prérequis : la migration qui ajoute `care_recipients.account_id` (#95) est appliquée (section 2). Sans elle, la fonction ne peut pas lire la colonne : elle répond 500 et ne crée aucun utilisateur.

La fonction lit la clé secrète dans `SUPABASE_SERVICE_ROLE_KEY`, que le `docker-compose.yml` de Supabase auto-hébergé transmet déjà au service `functions`, avec `SUPABASE_URL` et `SUPABASE_ANON_KEY`. Vérifier qu'elle est bien là, sans l'afficher :

```
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose exec -T functions sh -c '\''test -n "$SUPABASE_SERVICE_ROLE_KEY" && echo présente || echo absente'\'''
```

Si elle manque, la fonction écrit « SUPABASE_SERVICE_ROLE_KEY absente » dans les logs (jamais la valeur) et répond 500 à toute demande.

Depuis un poste qui a le dépôt à jour sur `main` :

```
scp -r supabase/functions/create-elder-account tenkko:~/vibecodingarena/supabase/volumes/functions/
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose restart functions'
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs --tail 20 functions'
```

Vérifier ensuite :

- Sans jeton, la fonction refuse : `curl -s -o /dev/null -w '%{http_code}' -X POST https://famille.tenkko.fr/functions/v1/create-elder-account` répond 401.
- Avec le jeton d'un compte qui n'est pas aidant principal de la personne aidée (simple membre, ou hors du cercle), elle répond 403.
- Avec le jeton de l'aidant principal et une adresse de test, elle répond 201. La ligne de `care_recipients` porte alors l'`account_id` rendu, et le compte se connecte dans l'app Aîné.
- Un deuxième appel pour la même personne aidée répond 409, et aucun nouvel utilisateur n'apparaît dans `auth.users`.
- Les logs du service `functions` ne contiennent jamais l'adresse e-mail, le mot de passe ni la clé. Choisis un mot de passe de test sans `$`, guillemet ni apostrophe, puis vérifie que ces deux commandes répondent 0 :

```
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs functions | grep -cF "<adresse de test>"'
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs functions | grep -cF "<mot de passe de test>"'
```

## 7. Edge Function `send-circle-invitation`

La fonction envoie l'e-mail d'une invitation au cercle (FAM-03, #13). L'app reçoit le jeton en clair de `create_circle_invitation`, puis le passe à la fonction : seul le serveur parle au SMTP. L'e-mail contient le lien `https://famille.tenkko.fr/invitation?token=...`, le nom de la personne aidée, celui de qui invite et la date d'expiration.

Son sujet est fixe : « Invitation à rejoindre un cercle familial ». Aucun nom n'y figure. Les deux noms sont du texte libre, envoyé depuis l'adresse du domaine : un nom qui contient une URL, `www.`, un domaine (`ameli-remb.fr`) ou une adresse e-mail est remplacé en entier par le texte neutre, « Quelqu'un de ta famille » pour qui invite, « ton proche » pour la personne aidée (#197). Aucun morceau de l'adresse ne paraît. Les autres noms restent tels quels. Le corps se termine par une ligne pour qui ne connaît pas l'expéditeur : ignorer le message, rien ne se passera sans lui.

Contrat : `POST { token }` avec le jeton de session de l'appelant. Elle répond `202`, ou `400`, `401`, `403`, `405`, `409`, `500`, `502`, `503` avec `{ message }`, une phrase en français. `500` veut dire que la clé service manque ou qu'une erreur inattendue est survenue. Seul l'auteur de l'invitation peut l'envoyer, une seule fois, tant qu'elle est en attente. Si l'envoi SMTP échoue, `email_sent_at` revient à null et l'aidant peut réessayer.

Prérequis : les migrations `20261206090000` à `20261206103000` sont appliquées (section 2).

Le service `functions` ne reçoit pas les variables SMTP par défaut. Dans `~/vibecodingarena/supabase/docker-compose.yml`, ajouter à la section `environment:` du service `functions` (les valeurs restent dans `.env`, celles de l'Auth, section 1) :

```
      SITE_URL: ${SITE_URL}
      SMTP_HOST: ${SMTP_HOST}
      SMTP_PORT: ${SMTP_PORT}
      SMTP_USER: ${SMTP_USER}
      SMTP_PASS: ${SMTP_PASS}
      SMTP_ADMIN_EMAIL: ${SMTP_ADMIN_EMAIL}
      SMTP_SENDER_NAME: ${SMTP_SENDER_NAME}
      SMTP_SENDER: ${SMTP_SENDER:-}
```

`SMTP_SENDER` est facultatif : vide, l'expéditeur est `SMTP_ADMIN_EMAIL`. Sans `SITE_URL`, le lien part vers `https://famille.tenkko.fr`. Sur le port 465, la connexion est chiffrée dès le départ ; sur les autres, STARTTLS est exigé. STARTTLS (587) passe par la compatibilité Node de l'edge runtime, non vérifiée sur tenkko : si le 587 échoue en 502, préférer le 465.

`setup.sh` remplit le `.env` de valeurs SMTP factices (`SMTP_HOST=supabase-mail`, `SMTP_USER=fake_mail_user`, `SMTP_PASS=fake_mail_password`, `SMTP_ADMIN_EMAIL=admin@example.com`, `SMTP_SENDER_NAME=fake_sender`). Remplace-les toutes par celles d'un vrai SMTP. Tant que l'hôte, l'utilisateur ou le mot de passe reste factice, la fonction les traite comme absents. Une adresse d'expédition oubliée (`admin@example.com`) n'est pas détectée : l'e-mail risque d'être refusé, et la fonction répond 502.

Si une variable SMTP manque ou reste factice, la fonction écrit « SMTP non configuré » dans les logs (jamais une valeur) et répond 503 sans toucher l'invitation.

Au premier démarrage, l'edge runtime télécharge nodemailer depuis registry.npmjs.org : le conteneur `functions` doit pouvoir le joindre.

Depuis un poste qui a le dépôt à jour sur `main` (le dossier entier : `index.ts` importe `handler.ts`) :

```
scp -r supabase/functions/send-circle-invitation tenkko:~/vibecodingarena/supabase/volumes/functions/
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose up -d functions'
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs --tail 20 functions'
```

`up -d` recrée le conteneur et lui donne les nouvelles variables ; `restart` les ignorerait. Vérifier qu'elles sont là, par leur nom seul, sans les valeurs :

```
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose exec -T functions env | cut -d= -f1 | grep -E "^(SMTP_|SITE_URL)"'
```

Vérifier aussi que le conteneur joint le serveur SMTP sur son port (pare-feu sortant de Scaleway ou de l'hébergeur SMTP) : sinon la fonction répond 502.

Vérifier ensuite :

- Sans jeton, la fonction refuse : `curl -s -o /dev/null -w '%{http_code}' -X POST https://famille.tenkko.fr/functions/v1/send-circle-invitation` répond 401.
- Avec le jeton de l'aidant qui a créé une invitation vers une adresse de test, elle répond 202 et l'e-mail arrive, avec un lien qui ouvre l'aperçu de l'invitation. `email_sent_at` est rempli.
- Un deuxième appel avec le même jeton répond 409. Avec le jeton d'un autre compte, elle répond 403.
- Les logs du service `functions` ne contiennent jamais l'adresse ni le jeton : `docker compose logs functions | grep -cF "<adresse de test>"` répond 0.

## 8. Edge Functions `create-checkout-session` et `create-billing-portal`

Les deux fonctions ouvrent le paiement de l'abonnement d'une personne aidée (#258). Le paiement se fait sur Stripe Checkout hébergé, dans le navigateur : jamais d'achat dans l'app. Seul l'aidant principal accepté du cercle peut les appeler. La fonction le vérifie avec le jeton de l'appelant, donc par la RLS de `circle_members`.

Contrat commun : `POST { care_recipient_id }` avec le jeton de l'appelant. Elles répondent `200 { url }`, ou `400`, `401`, `403`, `404`, `405`, `409`, `500`, `502`, `503` avec `{ error }`, une phrase en français. `500` veut dire que la clé secrète de Supabase manque ou qu'une erreur inattendue est survenue.

- `create-checkout-session` crée ou retrouve le client Stripe de la personne aidée (`subscriptions.stripe_customer_id`), puis ouvre une session d'abonnement au prix `STRIPE_PRICE_ID`. Le prix ne vient jamais de l'appelant. Elle répond `409` si un abonnement `active`, `trialing`, `past_due`, `unpaid` ou `paused` existe déjà : on le gère alors par le portail. Elle regarde en base, puis demande à Stripe les abonnements du client : le webhook n'a peut-être pas encore écrit le statut d'un paiement tout juste fait.
- `create-billing-portal` ouvre le portail client Stripe (changer de carte, annuler). Elle répond `404` tant que la personne aidée n'a aucun client Stripe.

Prérequis : la migration `20261206160000_subscriptions.sql` est appliquée (section 2), et Terence a créé le compte Stripe, le produit et le prix (#256). Le portail client doit aussi être configuré dans le tableau de bord Stripe (Réglages, Facturation, Portail client), sinon Stripe refuse d'ouvrir la session.

Variables, à poser dans `~/vibecodingarena/supabase/.env` puis à transmettre au service `functions` dans la section `environment:` de son `docker-compose.yml` (jamais dans le dépôt) :

```
      STRIPE_SECRET_KEY: ${STRIPE_SECRET_KEY}
      STRIPE_PRICE_ID: ${STRIPE_PRICE_ID}
      SITE_URL: ${SITE_URL}
```

- `STRIPE_SECRET_KEY` : la clé secrète de l'API Stripe. Sans elle, les deux fonctions répondent `503`. Avec une clé restreinte, donner l'écriture sur Customers, Checkout Sessions et Customer portal, et la lecture sur Subscriptions (Checkout demande à Stripe les abonnements du client avant d'ouvrir une session).
- `STRIPE_PRICE_ID` : l'identifiant du prix de l'abonnement (`price_...`). Sans lui, Checkout répond `503`.
- `SITE_URL` : déjà posée pour les invitations (section 7). Stripe y renvoie l'aidant, vers `/abonnement?retour=ok` ou `/abonnement?retour=annule` pour Checkout, `/abonnement` pour le portail.

Les fonctions lisent aussi `SUPABASE_URL`, `SUPABASE_ANON_KEY` et `SUPABASE_SERVICE_ROLE_KEY`, déjà transmises au service `functions`. Les journaux ne contiennent jamais de clé, d'identifiant Stripe ni de réponse de Stripe. Quand Stripe refuse une demande, ils donnent son chemin et son statut HTTP (`stripe /checkout/sessions : 401` : clé refusée ; `400` : portail client non configuré ou `SITE_URL` sans schéma).

Depuis un poste qui a le dépôt à jour sur `main`. Le dossier `_shared` est importé par les deux fonctions : il part avec elles.

```
scp -r supabase/functions/_shared supabase/functions/create-checkout-session supabase/functions/create-billing-portal tenkko:~/vibecodingarena/supabase/volumes/functions/
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose up -d functions'
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs --tail 20 functions'
```

`up -d` recrée le conteneur et lui donne les nouvelles variables. Vérifier qu'elles sont là, par leur nom seul :

```
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose exec -T functions env | cut -d= -f1 | grep -E "^STRIPE_"'
```

Vérifier ensuite, avec une clé Stripe de test d'abord :

- Sans jeton, chaque fonction refuse : `curl -s -o /dev/null -w '%{http_code}' -X POST https://famille.tenkko.fr/functions/v1/create-checkout-session` répond 401, de même pour `create-billing-portal`.
- Avec le jeton d'un simple membre du cercle, ou d'un compte hors du cercle, elles répondent 403.
- Avec le jeton de l'aidant principal, Checkout répond 200 et une adresse `https://checkout.stripe.com/...`. Une fois le paiement de test fait, un deuxième appel répond 409 (Stripe connaît l'abonnement, même avant le webhook).
- Le portail répond 200 une fois le client Stripe créé par Checkout.
- Les clients Stripe créés avec la clé de test restent dans `subscriptions.stripe_customer_id` : avec la clé live, Stripe répond « No such customer » et Checkout comme le portail répondent 502. Avant de passer en live, vider ces colonnes sur le serveur, avec un `WHERE` : `update public.subscriptions set stripe_customer_id = null where stripe_customer_id is not null and stripe_subscription_id is null;`.

## 9. Edge Function `stripe-webhook`

Le webhook reçoit les événements de Stripe et écrit l'état de l'abonnement dans `subscriptions` avec la clé secrète : c'est la seule voie qui écrit dans cette table (#258). Il traite `checkout.session.completed`, `customer.subscription.updated`, `customer.subscription.deleted` et `invoice.payment_failed`. Tout autre événement est acquitté sans effet.

Il ne prend pas l'état dans le corps de l'événement : l'événement dit quel abonnement a bougé, le webhook relit cet abonnement chez Stripe et écrit des valeurs absolues (`status`, `current_period_end`, identifiants Stripe). Un événement rejoué, ou reçu dans le désordre, relit le même état et ne change rien. Seule limite : deux livraisons qui se chevauchent à la milliseconde peuvent écrire l'état relu le plus ancien en dernier ; l'événement suivant le corrige. Un second abonnement ne remplace jamais un abonnement encore en vie (`active`, `trialing`, `past_due`, `unpaid`, `paused`) : avant de l'ignorer, le webhook demande à Stripe si l'ancien est vraiment en vie (la base peut retarder sur un `deleted`), puis l'écrit dans les logs, sans identifiant.

Réponses : `200 { received: true }` quand l'événement est traité ou sans effet (y compris un abonnement que Stripe ne connaît pas, `404`), `400` si la signature est absente ou fausse, ou si le corps signé n'est pas du JSON (aucune écriture), `405` hors POST, `503` si `STRIPE_WEBHOOK_SECRET` ou `STRIPE_SECRET_KEY` manque, `500` si Stripe ou la base ne répond pas, ou si la clé secrète de Supabase manque : Stripe réessaie alors tout seul. Quand Stripe refuse une relecture, les logs donnent son statut (`stripe subscriptions : 401`), jamais l'identifiant.

Route : `https://famille.tenkko.fr/functions/v1/stripe-webhook`. Le `Caddyfile` envoie déjà tout `/functions/v1/*` vers la passerelle : rien à ajouter côté Caddy.

**Jeton Supabase.** Stripe n'envoie ni jeton ni clé `apikey` : la fonction doit être joignable sans eux, et c'est la signature qui l'authentifie. Dans ce dépôt, aucune fonction ne pose `verify_jwt` : les trois autres exigent un jeton dans leur propre code, et le webhook ne le fait pas. Sur un Supabase auto-hébergé, le contrôle du jeton et de `apikey` dépend de la passerelle et du fichier `main/index.ts` du service `functions` sur tenkko, hors dépôt. À vérifier sur le serveur avant de brancher Stripe :

```
curl -s -o /dev/null -w '%{http_code}' -X POST https://famille.tenkko.fr/functions/v1/stripe-webhook
```

Une fois les variables ci-dessous posées, la fonction doit répondre `400` à cette demande sans en-tête (signature absente) ; avant, elle répond `503` (ou `500` sans clé secrète de Supabase), ce qui prouve déjà que la passerelle la laisse passer. Un `401` vient de la passerelle ou du runtime : désactiver la vérification du jeton pour cette seule fonction (ou ouvrir la route sans `apikey` dans la passerelle), sans toucher aux autres. Le dépôt n'y peut rien : c'est un réglage du serveur.

Variables, à poser dans `~/vibecodingarena/supabase/.env` et à transmettre au service `functions` dans son `docker-compose.yml` (jamais dans le dépôt) :

```
      STRIPE_SECRET_KEY: ${STRIPE_SECRET_KEY}
      STRIPE_WEBHOOK_SECRET: ${STRIPE_WEBHOOK_SECRET}
      STRIPE_PRICE_ID: ${STRIPE_PRICE_ID}
```

- `STRIPE_WEBHOOK_SECRET` : le secret de signature du point de terminaison (`whsec_...`), affiché par Stripe quand Terence crée le point de terminaison sur l'adresse ci-dessus, pour les quatre événements listés plus haut.
- `STRIPE_SECRET_KEY` : la clé secrète de l'API, pour relire l'abonnement. Le webhook ne s'en sert qu'en lecture.
- `STRIPE_PRICE_ID` : lu par `create-checkout-session`, pas par le webhook. Il est rappelé ici pour tenir les trois variables au même endroit.

Depuis un poste qui a le dépôt à jour sur `main` :

```
scp -r supabase/functions/stripe-webhook tenkko:~/vibecodingarena/supabase/volumes/functions/
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose up -d functions'
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs --tail 20 functions'
```

Vérifier ensuite, avec le mode test de Stripe d'abord :

- Une demande sans signature répond `400`, et `subscriptions` ne change pas.
- Un paiement de test sur Checkout fait passer `status` à `active` pour la personne aidée, avec `stripe_subscription_id` et `current_period_end` remplis. Renvoyer le même événement depuis le tableau de bord Stripe ne change rien.
- Annuler l'abonnement dans le portail fait passer `status` à `canceled`.
- Les logs du service `functions` ne contiennent ni clé, ni secret de signature, ni identifiant Stripe : `docker compose logs functions | grep -cE "whsec_|sk_|cus_|sub_"` répond 0.

## 10. Edge Function `media-token` et passerelle `stt-ocr-api`

La fonction `media-token` émet un jeton court terme (`HS256`, 90 s, usage unique via `jti`, scopé `ocr` ou `stt`) pour que les apps web et mobiles appellent la passerelle GPU (par exemple `https://api.sunshyne.cc`) sans embarquer de clé secrète ni nécessiter Tailscale côté client.

Sur `tenkko`, dans `~/vibecodingarena/supabase/.env` puis dans la section `environment:` du service `functions` de `docker-compose.yml`, poser :

```
      MEDIA_TOKEN_SECRET: ${MEDIA_TOKEN_SECRET}
```

Le secret doit faire au moins 32 caractères ASCII (généré par exemple avec `openssl rand -hex 32`), et être identique des deux côtés :

- dans `~/vibecodingarena/supabase/.env` sur `tenkko` ;
- dans `~/.config/stt-ocr-api/api.env` sur `omarchy`, accompagné de `CORS_ALLOW_ORIGINS=https://famille.tenkko.fr`.

Déployer la fonction depuis un poste à jour sur `main` :

```
scp -r supabase/functions/media-token tenkko:~/vibecodingarena/supabase/volumes/functions/
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose up -d functions'
```

Vérifier ensuite :

- Sans jeton Supabase, `curl -s -o /dev/null -w '%{http_code}' -X POST https://famille.tenkko.fr/functions/v1/media-token -H 'Content-Type: application/json' -d '{"scope":"ocr"}'` répond 401.
- Côté apps Flutter, passer uniquement `--dart-define=OCR_API_URL=https://api.sunshyne.cc` et `--dart-define=STT_API_URL=https://api.sunshyne.cc` (aucune clé secrète).

## Contrôles

- `curl -I https://famille.tenkko.fr/healthz` répond 200.
- `curl -s -o /dev/null -w '%{http_code}' https://famille.tenkko.fr/auth/v1/health` répond 401 (la clé `apikey` est requise : la passerelle répond).
- Créer un compte dans l'app : une ligne apparaît dans `public.profiles` avec le rôle `user`.
- Un utilisateur normal ne peut pas se donner le rôle `admin` (la base répond 42501).
- Pour promouvoir le premier admin, passer par SQL sur le serveur : `set_user_role` refuse tout appelant qui n'est pas déjà admin.
