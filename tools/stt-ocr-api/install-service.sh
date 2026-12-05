#!/usr/bin/env bash
# Installation root du service stt-ocr-api. A lancer une fois : sudo bash install-service.sh
#
# Ce script :
#   - cree l'utilisateur systeme "stt-ocr" (sans shell) et /opt/stt-ocr-api ;
#   - installe Python 3.12 et les dependances aux versions figees ;
#   - telecharge les modeles aux revisions figees ;
#   - GENERE la cle API et l'ecrit dans /etc/stt-ocr-api.env (mode 600) ;
#   - installe l'unite systemd et lance le service ;
#   - teste /stt et /ocr (il n'affiche que le code HTTP et le texte).
#
# Il ne touche ni au pare-feu ni a Caddy : le service ecoute sur 127.0.0.1:8010.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST=/opt/stt-ocr-api
ENVFILE=/etc/stt-ocr-api.env
SVC=stt-ocr
PORT=8010
UV_VERSION=0.13.13
UV_SHA256=f5721ccf97321af0b405ca7d615a830a332848e3dfb293bcd93e95c829ab37a9
PY_VERSION=3.12

[ "$(id -u)" -eq 0 ] || { echo "Lance ce script avec sudo."; exit 1; }

echo "== Espace disque =="
df -h /opt | tail -1
free_gb=$(df --output=avail -BG /opt | tail -1 | tr -dc 0-9)
# Seulement a la premiere installation : une mise a jour reutilise l'existant.
if [ ! -x "$DEST/venv/bin/python" ] && [ "$free_gb" -lt 15 ]; then
  echo "ATTENTION : moins de 15 Go libres sur /opt (il en faut environ 10). Arret."
  exit 1
fi

echo "== Utilisateur et dossiers =="
id "$SVC" >/dev/null 2>&1 || useradd --system --home-dir "$DEST" --shell /usr/sbin/nologin "$SVC"
install -d -o "$SVC" -g "$SVC" -m 750 "$DEST" "$DEST/tmp" "$DEST/hf" "$DEST/bin" "$DEST/python"
cp -r "$SRC/app" "$SRC/samples" "$SRC/download_models.py" "$SRC/README.md" \
      "$SRC/requirements-torch.txt" "$SRC/requirements.lock" "$SRC/requirements.in" "$DEST/"
chown -R "$SVC:$SVC" "$DEST"

run() { sudo -u "$SVC" -H env UV_CACHE_DIR="$DEST/.uv-cache" UV_PYTHON_INSTALL_DIR="$DEST/python" \
        UV_PYTHON_INSTALL_BIN=0 HF_HOME="$DEST/hf" PATH="$DEST/bin:/usr/bin:/bin" "$@"; }

echo "== uv $UV_VERSION =="
if [ ! -x "$DEST/bin/uv" ]; then
  tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/uv.tgz" \
    "https://github.com/astral-sh/uv/releases/download/$UV_VERSION/uv-x86_64-unknown-linux-gnu.tar.gz"
  echo "$UV_SHA256  $tmp/uv.tgz" | sha256sum -c -
  tar xzf "$tmp/uv.tgz" --strip-components=1 -C "$DEST/bin"
  chown "$SVC:$SVC" "$DEST/bin/"*
  rm -rf "$tmp"
fi

echo "== Python et dependances =="
cd "$DEST"
# On arrete le service avant de reconstruire le venv : torch est importe a la demande.
systemctl stop stt-ocr-api.service 2>/dev/null || true
run uv python install "$PY_VERSION"
run uv venv --python "$PY_VERSION" --clear "$DEST/venv"
run uv pip install --python "$DEST/venv/bin/python" \
    --index-url https://download.pytorch.org/whl/cpu -r requirements-torch.txt
run uv pip install --python "$DEST/venv/bin/python" -r requirements.lock

echo "== Modeles aux revisions figees (environ 5 Go) =="
run env PYTHONPATH="$DEST" "$DEST/venv/bin/python" download_models.py

echo "== Cle API =="
if [ -s "$ENVFILE" ] && grep -q '^API_KEY=' "$ENVFILE"; then
  echo "$ENVFILE existe deja : la cle est conservee (supprime le fichier pour en generer une autre)."
else
  umask 077
  key=$(head -c 48 /dev/urandom | base64 -w0 | tr -d '=+/' | head -c 48)
  printf 'API_KEY=%s\n' "$key" > "$ENVFILE"
  chown root:root "$ENVFILE"; chmod 600 "$ENVFILE"
  echo
  echo "################################################################"
  echo "#  CLE API GENEREE : COPIE-LA MAINTENANT DANS TON GESTIONNAIRE  #"
  echo "#  DE MOTS DE PASSE. Elle ne sera plus affichee.               #"
  echo "################################################################"
  echo "X-API-Key: $key"
  echo "################################################################"
  echo
  unset key
fi

echo "== Service systemd =="
install -m 644 "$SRC/stt-ocr-api.service" /etc/systemd/system/stt-ocr-api.service
systemctl daemon-reload
systemctl enable stt-ocr-api.service
systemctl restart stt-ocr-api.service

echo "== Attente du demarrage =="
for _ in $(seq 1 60); do
  curl -fsS -m 2 "http://127.0.0.1:$PORT/health" >/dev/null 2>&1 && break
  sleep 1
done
curl -fsS -m 2 "http://127.0.0.1:$PORT/health"; echo

echo "== Test de bout en bout (la cle est lue dans $ENVFILE, jamais affichee) =="
hdr() { printf 'X-API-Key: %s\n' "$(sed -n 's/^API_KEY=//p' "$ENVFILE")"; }
echo "-- sans cle (doit donner 401)"
failed=0
code=$(curl -s -m 10 -o /dev/null -w '%{http_code}' -F file=@"$DEST/samples/test.wav" "http://127.0.0.1:$PORT/stt") || true
echo "$code"
[ "$code" = "401" ] || failed=1
check() {  # check <route> <fichier> : affiche le texte et le code HTTP
  local out code
  out=$(curl -s -m 280 -w '\n%{http_code}' -H @<(hdr) -F file=@"$DEST/samples/$2" "http://127.0.0.1:$PORT/$1") || true
  code=${out##*$'\n'}
  echo "${out%$'\n'*}"
  echo "HTTP $code"
  [ "$code" = "200" ] || failed=1
}
echo "-- /stt"
check stt test.wav
echo "-- /ocr (le premier appel charge le modele : compte environ une minute)"
check ocr test.png

echo
systemctl --no-pager --lines=0 status stt-ocr-api.service | head -5 || true
if [ "$failed" -ne 0 ]; then
  echo "ECHEC : un test de bout en bout n'a pas rendu HTTP 200. Voir : journalctl -u stt-ocr-api"
  exit 1
fi
echo "Installation terminee. Service : stt-ocr-api, adresse : http://127.0.0.1:$PORT"
