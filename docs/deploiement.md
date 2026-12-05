# Déploiement sur tenkko (Supabase auto-hébergé + app web)

Tout tourne sur le serveur Scaleway `tenkko` (alias SSH `tenkko`), derrière Caddy. Rien n'est hébergé chez Supabase Cloud.

## État

- Pile Supabase installée dans `~/vibecodingarena/supabase` sur tenkko, démarrée, tous les conteneurs sains. Passerelle sur `127.0.0.1:8000`, pooler Postgres sur `127.0.0.1:5432` et `6543`. Aucun port n'est ouvert sur Internet.
- Migration `20261205100000_profiles_and_roles` appliquée.
- Domaine unique : `vca.tenkko.fr` (l'app et l'API Supabase). Enregistrement DNS `A` vers l'IP de tenkko.
- Image de l'app construite avec `SUPABASE_URL=https://vca.tenkko.fr`, lancée sur `127.0.0.1:8084`.
- Reste à faire : DNS, import du `Caddyfile` (sudo), SMTP.

## Prérequis sur le serveur

L'utilisateur `terence` doit pouvoir lancer Docker (groupe `docker`, déjà fait). Les ports 8080 à 8083 de 127.0.0.1 sont pris par d'autres services : ne pas les réutiliser. Prévoir l'app sur `127.0.0.1:8084`.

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

- `SUPABASE_PUBLIC_URL` = `https://vca.tenkko.fr` et `API_EXTERNAL_URL` = `https://vca.tenkko.fr/auth/v1`
- `SITE_URL` = `https://vca.tenkko.fr`
- `ADDITIONAL_REDIRECT_URLS` : l'adresse de l'app (ici la même), sinon le lien de récupération du mot de passe est refusé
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

## 3. Image de l'app

```
docker build -t vibecodingarena \
  --build-arg SUPABASE_URL=https://vca.tenkko.fr \
  --build-arg SUPABASE_PUBLISHABLE_KEY=<SUPABASE_PUBLISHABLE_KEY de supabase/.env> .
docker run -d --name vibecodingarena --restart unless-stopped -p 127.0.0.1:8084:8080 vibecodingarena
```

Le contexte de build est la racine du dépôt (le workspace a besoin de `apps/` et de `packages/`). `--build-arg APP_DIR=apps/<app>` choisit l'app compilée en web (par défaut `apps/mobile`, en attendant l'app web). Les valeurs sont figées dans le JavaScript au build : changer d'URL impose de reconstruire. Seule la clé publishable va ici, jamais la clé secrète.

Sans Docker sur le serveur pour construire (ou pour gagner du temps), construire en local avec `--platform linux/amd64` puis transférer : `docker save vibecodingarena | gzip | ssh tenkko 'gunzip | docker load'`.

## 4. Caddy

Sur tenkko, chaque app a son fichier dans `/opt/<app>/Caddyfile`, importé par `/etc/caddy/Caddyfile`. Ces fichiers appartiennent à root : il faut `sudo`.

Un seul domaine sert l'app et l'API : `deploy/Caddyfile` envoie `/auth/v1`, `/rest/v1`, `/realtime/v1`, `/storage/v1`, `/functions/v1` et `/graphql/v1` vers la passerelle (`127.0.0.1:8000`), et tout le reste vers l'app (`127.0.0.1:8084`). Studio n'est pas exposé. Pas de CORS à régler : l'app et l'API ont la même origine.

```
sudo mkdir -p /opt/vibecodingarena
sudo cp deploy/Caddyfile /opt/vibecodingarena/Caddyfile
echo 'import /opt/vibecodingarena/Caddyfile' | sudo tee -a /etc/caddy/Caddyfile
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl reload caddy
```

Le DNS doit exister avant le rechargement, sinon Caddy n'obtient pas de certificat :

```
scw dns record add dns-zone=tenkko.fr name=vca type=A data=<IP de tenkko> ttl=300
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

- Sans jeton, la fonction refuse : `curl -s -o /dev/null -w '%{http_code}' -X POST https://vca.tenkko.fr/functions/v1/extract-items` répond 401.
- Dans l'app, une dictée sur un proche de ton cercle renvoie des propositions ; sur un proche hors de ton cercle, la fonction répond 403.
- Les logs du service `functions` ne contiennent jamais le texte dicté ni la clé : seuls les statuts d'erreur y figurent.

## 6. Edge Function `create-elder-account`

La fonction crée le compte Aîné d'une personne aidée (AIN-01). Seul l'aidant principal du cercle, qui a accepté son invitation, peut l'appeler. Elle crée l'utilisateur avec l'API d'administration de l'Auth, e-mail confirmé d'office (aucun SMTP nécessaire), puis remplit `care_recipients.account_id`. Si la liaison échoue, elle supprime l'utilisateur créé.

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

- Sans jeton, la fonction refuse : `curl -s -o /dev/null -w '%{http_code}' -X POST https://vca.tenkko.fr/functions/v1/create-elder-account` répond 401.
- Avec le jeton d'un compte qui n'est pas aidant principal de la personne aidée (simple membre, ou hors du cercle), elle répond 403.
- Avec le jeton de l'aidant principal et une adresse de test, elle répond 201. La ligne de `care_recipients` porte alors l'`account_id` rendu, et le compte se connecte dans l'app Aîné.
- Un deuxième appel pour la même personne aidée répond 409, et aucun nouvel utilisateur n'apparaît dans `auth.users`.
- Les logs du service `functions` ne contiennent jamais l'adresse e-mail, le mot de passe ni la clé. Choisis un mot de passe de test sans `$`, guillemet ni apostrophe, puis vérifie que ces deux commandes répondent 0 :

```
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs functions | grep -cF "<adresse de test>"'
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose logs functions | grep -cF "<mot de passe de test>"'
```

## 7. Edge Function `invite-circle-member`

La fonction invite un proche dans le cercle par e-mail (#13). Elle crée l'invitation avec le jeton de l'appelant, par la fonction SQL `create_circle_invitation` : la base refuse un appelant qui n'est pas membre accepté du cercle. Puis elle envoie l'e-mail avec la clé secrète : l'invitation de l'Auth pour une adresse sans compte, un lien de connexion pour un compte existant. Les deux mènent à `SITE_URL/?invitation=<jeton>`.

Contrat : `POST { care_recipient_id, email }` avec le jeton de l'appelant. Elle répond `201 { sent: true }`, ou `400`, `401`, `403`, `409`, `502` avec `{ message }`, une phrase en français.

Prérequis :

- la migration `circle_invitations` (#13) est appliquée (section 2) ;
- le service `functions` reçoit `SITE_URL` (`https://vca.tenkko.fr`), en plus de `SUPABASE_SERVICE_ROLE_KEY`. Sans elle, la fonction écrit « SUPABASE_SERVICE_ROLE_KEY ou SITE_URL absente » dans les logs et répond 500 ;
- le modèle `supabase/templates/invite.html` est posé sur l'Auth (`GOTRUE_MAILER_TEMPLATES_INVITE`, sujet « Rejoins le cercle familial »).

Déploiement, comme la section 6 :

```
scp -r supabase/functions/invite-circle-member tenkko:~/vibecodingarena/supabase/volumes/functions/
ssh tenkko 'cd ~/vibecodingarena/supabase && docker compose restart functions'
```

Vérifier : sans jeton, 401 ; un compte hors du cercle, 403 ; un membre et une adresse de test, 201 et un e-mail reçu. Les logs ne contiennent jamais l'adresse ni le jeton.

## Contrôles

- `curl -I https://vca.tenkko.fr/healthz` répond 200.
- `curl -s -o /dev/null -w '%{http_code}' https://vca.tenkko.fr/auth/v1/health` répond 401 (la clé `apikey` est requise : la passerelle répond).
- Créer un compte dans l'app : une ligne apparaît dans `public.profiles` avec le rôle `user`.
- Un utilisateur normal ne peut pas se donner le rôle `admin` (la base répond 42501).
- Pour promouvoir le premier admin, passer par SQL sur le serveur : `set_user_role` refuse tout appelant qui n'est pas déjà admin.
