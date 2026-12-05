# Image de production : Flutter web compilé, servi par nginx (sans root).
# Les valeurs SUPABASE_* sont figées AU BUILD (elles finissent dans le JavaScript du navigateur) :
#   docker build -t vibecodingarena \
#     --build-arg SUPABASE_URL=https://xxxx.supabase.co \
#     --build-arg SUPABASE_PUBLISHABLE_KEY=sb_publishable_... .
# Seule la clé publishable a sa place ici. Jamais la clé secrète (service role).
# Le contexte de build est la RACINE du dépôt (workspace pub : apps/ et packages/).
# APP_DIR est l'app Flutter à compiler en web. Elle passera à apps/web quand ce front end existera.
# Déploiement sur tenkko : voir docs/deploiement.md.

ARG FLUTTER_VERSION=3.44.0
ARG APP_DIR=apps/mobile

FROM ghcr.io/cirruslabs/flutter:${FLUTTER_VERSION} AS build
ARG APP_DIR
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
COPY apps/mobile/pubspec.yaml apps/mobile/pubspec.yaml
COPY packages/shared/pubspec.yaml packages/shared/pubspec.yaml
COPY packages/auth/pubspec.yaml packages/auth/pubspec.yaml
RUN cd $APP_DIR && flutter pub get
COPY . .
ARG SUPABASE_URL
ARG SUPABASE_PUBLISHABLE_KEY
RUN test -n "$SUPABASE_URL" && test -n "$SUPABASE_PUBLISHABLE_KEY" \
    || (echo "SUPABASE_URL et SUPABASE_PUBLISHABLE_KEY sont obligatoires (--build-arg)" && exit 1)
RUN cd $APP_DIR && flutter build web --release \
    --dart-define=SUPABASE_URL=$SUPABASE_URL \
    --dart-define=SUPABASE_PUBLISHABLE_KEY=$SUPABASE_PUBLISHABLE_KEY

FROM nginxinc/nginx-unprivileged:1.27-alpine AS run
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
ARG APP_DIR
COPY --from=build /app/${APP_DIR}/build/web /usr/share/nginx/html
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8080/healthz || exit 1
