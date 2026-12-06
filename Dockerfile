# Image de production : Flutter web compilé, servi par nginx (sans root).
# Les valeurs SUPABASE_*, SITE_URL, OCR_API_URL et STT_API_URL sont figées AU BUILD (elles finissent dans le JavaScript du navigateur) :
#   docker build -t vibecodingarena \
#     --build-arg SUPABASE_URL=https://xxxx.supabase.co \
#     --build-arg SUPABASE_PUBLISHABLE_KEY=sb_publishable_... \
#     --build-arg OCR_API_URL=https://api.sunshyne.cc \
#     --build-arg STT_API_URL=https://api.sunshyne.cc .
# Seule la clé publishable a sa place ici. Jamais la clé secrète (service role).
# Le contexte de build est la RACINE du dépôt (workspace pub : apps/ et packages/).
# APP_DIR est l'app Flutter à compiler en web : apps/mobile (Famille), apps/aine ou apps/web (partenaire).
# Une image par app ; SUPABASE_URL est l'adresse de l'app elle-même (même origine que l'API).
# Déploiement sur tenkko : voir docs/deploiement.md.

ARG FLUTTER_VERSION=3.44.0
ARG APP_DIR=apps/mobile

FROM ghcr.io/cirruslabs/flutter:${FLUTTER_VERSION} AS build
ARG APP_DIR
WORKDIR /app
# Tout le workspace est copié avant `pub get` : pub refuse de résoudre si un
# membre listé dans `workspace:` manque, et la liste grandit à chaque feature.
COPY . .
RUN cd $APP_DIR && flutter pub get
ARG SUPABASE_URL
ARG SUPABASE_PUBLISHABLE_KEY
# Facultatifs : vides, la fonction qui en dépend reste désactivée (lecture de document, dictée) ou prend sa valeur par défaut (SITE_URL, base des liens d'invitation).
ARG SITE_URL=""
ARG OCR_API_URL=""
ARG STT_API_URL=""
RUN test -n "$SUPABASE_URL" && test -n "$SUPABASE_PUBLISHABLE_KEY" \
    || (echo "SUPABASE_URL et SUPABASE_PUBLISHABLE_KEY sont obligatoires (--build-arg)" && exit 1)
RUN cd $APP_DIR && flutter build web --release \
    --dart-define=SUPABASE_URL="$SUPABASE_URL" \
    --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY" \
    --dart-define=SITE_URL="$SITE_URL" \
    --dart-define=OCR_API_URL="$OCR_API_URL" \
    --dart-define=STT_API_URL="$STT_API_URL"

FROM nginxinc/nginx-unprivileged:1.27-alpine AS run
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
ARG APP_DIR
COPY --from=build /app/${APP_DIR}/build/web /usr/share/nginx/html
USER 101:101
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8080/healthz || exit 1
