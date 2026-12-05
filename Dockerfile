# Image de production : Flutter web compilé, servi par nginx (sans root).
# Les valeurs SUPABASE_* sont figées AU BUILD (elles finissent dans le JavaScript du navigateur) :
#   docker build -t vibecodingarena \
#     --build-arg SUPABASE_URL=https://xxxx.supabase.co \
#     --build-arg SUPABASE_PUBLISHABLE_KEY=sb_publishable_... .
# Seule la clé publishable a sa place ici. Jamais la clé secrète (service role).
# Déploiement sur tenkko : voir docs/deploiement.md.

ARG FLUTTER_VERSION=3.44.2

FROM ghcr.io/cirruslabs/flutter:${FLUTTER_VERSION} AS build
WORKDIR /app
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get
COPY . .
ARG SUPABASE_URL
ARG SUPABASE_PUBLISHABLE_KEY
RUN test -n "$SUPABASE_URL" && test -n "$SUPABASE_PUBLISHABLE_KEY" \
    || (echo "SUPABASE_URL et SUPABASE_PUBLISHABLE_KEY sont obligatoires (--build-arg)" && exit 1)
RUN flutter build web --release \
    --dart-define=SUPABASE_URL=$SUPABASE_URL \
    --dart-define=SUPABASE_PUBLISHABLE_KEY=$SUPABASE_PUBLISHABLE_KEY

FROM nginxinc/nginx-unprivileged:1.27-alpine AS run
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/build/web /usr/share/nginx/html
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8080/healthz || exit 1
