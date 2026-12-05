# Déploiement sur tenkko (Supabase auto-hébergé + app web)

Tout tourne sur le serveur Scaleway `tenkko` (alias SSH `tenkko`), derrière Caddy. Rien n'est hébergé chez Supabase Cloud.

## État

- Pile Supabase installée dans `~/vibecodingarena/supabase` sur tenkko, démarrée, tous les conteneurs sains. Passerelle sur `127.0.0.1:8000`, pooler Postgres sur `127.0.0.1:5432` et `6543`. Aucun port n'est ouvert sur Internet.
- Migration `20261205100000_profiles_and_roles` appliquée.
- Reste à faire : domaines, `Caddyfile`, SMTP, image de l'app.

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

Quand les domaines existent, régler dans `.env` puis `sh run.sh recreate` :

- `SUPABASE_PUBLIC_URL` et `API_EXTERNAL_URL` (se termine par `/auth/v1`) : adresse publique de l'API
- `SITE_URL` : adresse publique de l'app
- `ADDITIONAL_REDIRECT_URLS` : l'adresse de l'app, sinon le lien de récupération du mot de passe est refusé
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
  --build-arg SUPABASE_URL=https://api.exemple.fr \
  --build-arg SUPABASE_PUBLISHABLE_KEY=<SUPABASE_PUBLISHABLE_KEY de supabase/.env> .
docker run -d --name vibecodingarena --restart unless-stopped -p 127.0.0.1:8084:8080 vibecodingarena
```

Les valeurs sont figées dans le JavaScript au build : changer d'URL impose de reconstruire. Seule la clé publishable va ici, jamais la clé secrète.

## 4. Caddy

Sur tenkko, chaque app a son fichier dans `/opt/<app>/Caddyfile`, importé par `/etc/caddy/Caddyfile`. Ces fichiers appartiennent à root : il faut `sudo`. Créer `/opt/vibecodingarena/Caddyfile` (domaines à choisir sous `tenkko.fr`) :

```
arena.exemple.fr {
    encode zstd gzip
    reverse_proxy 127.0.0.1:8084
}
api-arena.exemple.fr {
    reverse_proxy 127.0.0.1:8000
}
```

Ajouter `import /opt/vibecodingarena/Caddyfile` à `/etc/caddy/Caddyfile`, puis `sudo caddy validate --config /etc/caddy/Caddyfile` et `sudo systemctl reload caddy`. Le DNS des deux noms doit pointer vers tenkko. L'API de Supabase doit rester joignable en WebSocket (Realtime) : `reverse_proxy` s'en charge.

## Contrôles

- `curl -I https://arena.exemple.fr/healthz` répond 200.
- Créer un compte dans l'app : une ligne apparaît dans `public.profiles` avec le rôle `user`.
- Un utilisateur normal ne peut pas se donner le rôle `admin` (la base répond 42501).
- Pour promouvoir le premier admin, passer par SQL sur le serveur : `set_user_role` refuse tout appelant qui n'est pas déjà admin.
