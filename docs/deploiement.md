# Déploiement sur tenkko (Supabase auto-hébergé + app web)

Tout tourne sur le serveur Scaleway `tenkko` (alias SSH `tenkko`), derrière Caddy. Rien n'est hébergé chez Supabase Cloud.

## Prérequis sur le serveur

L'utilisateur `terence` doit pouvoir lancer Docker. À faire une fois, avec un compte qui a sudo :

```
sudo usermod -aG docker terence
```

Puis se reconnecter en SSH. Les ports 8080 à 8083 de 127.0.0.1 sont déjà pris par d'autres services : ne pas les réutiliser.

## 1. Supabase auto-hébergé

```
ssh tenkko
mkdir -p ~/vibecodingarena && cd ~/vibecodingarena
git clone --depth 1 https://github.com/supabase/supabase supabase-src
cp -r supabase-src/docker supabase-docker && cd supabase-docker
cp .env.example .env
sh ./utils/generate-keys.sh        # génère les secrets : à lire, puis à ranger dans le gestionnaire de mots de passe
```

Dans `.env`, régler au minimum :

- `POSTGRES_PASSWORD`, `JWT_SECRET`, `ANON_KEY`, `SERVICE_ROLE_KEY`, `DASHBOARD_PASSWORD` (issus du script, jamais ceux par défaut)
- `SITE_URL` = adresse publique de l'app, `API_EXTERNAL_URL` et `SUPABASE_PUBLIC_URL` = adresse publique de l'API
- `KONG_HTTP_PORT=8090` et lier Kong à `127.0.0.1` dans `docker-compose.yml` pour que seul Caddy y accède

```
docker compose pull && docker compose up -d
docker compose ps
```

Les e-mails (récupération, confirmation) exigent un SMTP réel : renseigner `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_ADMIN_EMAIL` dans `.env`. Les modèles français de `supabase/templates/` se branchent avec `GOTRUE_MAILER_TEMPLATES_RECOVERY` et `GOTRUE_MAILER_TEMPLATES_CONFIRMATION` (adresse où le conteneur `auth` peut lire les fichiers). Ajouter l'adresse de l'app dans `ADDITIONAL_REDIRECT_URLS`, sinon le lien de récupération est refusé.

## 2. Appliquer les migrations

Depuis ce dépôt, avec un tunnel SSH vers Postgres (ne jamais exposer le port 5432 sur Internet) :

```
ssh -L 54329:127.0.0.1:5432 tenkko
npx supabase db push --db-url "postgresql://postgres:<POSTGRES_PASSWORD>@127.0.0.1:54329/postgres"
```

(Il faut publier le port 5432 sur 127.0.0.1 du serveur dans le compose, ou passer par `docker exec` et `psql`.)

## 3. Image de l'app

```
docker build -t vibecodingarena \
  --build-arg SUPABASE_URL=https://api.exemple.fr \
  --build-arg SUPABASE_PUBLISHABLE_KEY=<clé publishable ou ANON_KEY> .
docker run -d --name vibecodingarena --restart unless-stopped -p 127.0.0.1:8084:8080 vibecodingarena
```

Les valeurs sont figées dans le JavaScript au build. Changer d'URL impose de reconstruire l'image.

## 4. Caddy

Ajouter deux blocs au `Caddyfile` (domaines à choisir) :

```
app.exemple.fr {
  reverse_proxy 127.0.0.1:8084
}
api.exemple.fr {
  reverse_proxy 127.0.0.1:8090
}
```

Puis `sudo systemctl reload caddy`. Le DNS des deux noms doit pointer vers tenkko.

## Contrôles

- `curl -I https://app.exemple.fr/healthz` répond 200.
- Créer un compte dans l'app, vérifier qu'une ligne apparaît dans `public.profiles` avec le rôle `user`.
- Pour promouvoir un admin la première fois, passer par SQL sur le serveur (la fonction `set_user_role` refuse tout appelant qui n'est pas déjà admin).
