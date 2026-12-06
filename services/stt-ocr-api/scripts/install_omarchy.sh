#!/usr/bin/env bash
set -euo pipefail

# Script d'installation idempotent sur omarchy (RTX 4090, GPU 0).
# Crée 3 venvs Python 3.12 via uv, génère la clé API si absente,
# télécharge les poids et installe les unités systemd utilisateur.

ROOT_DIR="${ROOT_DIR:-$HOME/stt-ocr-api}"
CONFIG_DIR="${CONFIG_DIR:-$HOME/.config/stt-ocr-api}"
ENV_FILE="$CONFIG_DIR/api.env"
TORCH_CUDA_INDEX="${TORCH_CUDA_INDEX:-https://download.pytorch.org/whl/cu128}"
NEMO_COMMIT="${NEMO_COMMIT:-e0d1eac9c72e5b36b4cd3e5ca2c807dbd01762b0}"

export PATH="$HOME/.local/bin:$PATH"
export HF_HOME="$ROOT_DIR/hf"
export TMPDIR="$ROOT_DIR/tmp"

mkdir -p "$ROOT_DIR/hf" "$ROOT_DIR/tmp" "$CONFIG_DIR" "$HOME/.config/systemd/user"
chmod 700 "$CONFIG_DIR"

echo "==> Installation de Python 3.12 via uv"
uv python install 3.12

echo "==> Création de venv-gateway"
uv venv --python 3.12 "$ROOT_DIR/venv-gateway" --allow-existing
uv pip install --python "$ROOT_DIR/venv-gateway/bin/python" -r "$ROOT_DIR/gateway/requirements.txt"

echo "==> Création de venv-ocr (PyTorch CUDA + transformers 5.26.0)"
uv venv --python 3.12 "$ROOT_DIR/venv-ocr" --allow-existing
uv pip install --python "$ROOT_DIR/venv-ocr/bin/python" \
  --index-url "$TORCH_CUDA_INDEX" torch torchvision
uv pip install --python "$ROOT_DIR/venv-ocr/bin/python" -r "$ROOT_DIR/ocr/requirements.txt"

echo "==> Création de venv-stt (PyTorch CUDA + NeMo commit figé)"
uv venv --python 3.12 "$ROOT_DIR/venv-stt" --allow-existing
uv pip install --python "$ROOT_DIR/venv-stt/bin/python" \
  --index-url "$TORCH_CUDA_INDEX" torch torchaudio
uv pip install --python "$ROOT_DIR/venv-stt/bin/python" -r "$ROOT_DIR/stt/requirements.txt"
uv pip install --python "$ROOT_DIR/venv-stt/bin/python" \
  "nemo_toolkit[asr] @ git+https://github.com/NVIDIA/NeMo.git@${NEMO_COMMIT}"

if [ ! -f "$ENV_FILE" ]; then
  echo "==> Génération d'une nouvelle clé API dans $ENV_FILE (mode 600)"
  umask 077
  KEY="$(head -c 48 /dev/urandom | base64 -w0 | tr -d '=+/' | head -c 48)"
  printf 'API_KEY=%s\n' "$KEY" > "$ENV_FILE"
  chmod 600 "$ENV_FILE"
else
  echo "==> Clé API déjà présente dans $ENV_FILE (conservée)"
fi

echo "==> Téléchargement des poids dans $HF_HOME"
PYTHONPATH="$ROOT_DIR" "$ROOT_DIR/venv-ocr/bin/python" "$ROOT_DIR/scripts/download_models.py"

echo "==> Installation des unités systemd --user"
cp "$ROOT_DIR/systemd/stt-api.service" "$HOME/.config/systemd/user/"
cp "$ROOT_DIR/systemd/ocr-api.service" "$HOME/.config/systemd/user/"
cp "$ROOT_DIR/systemd/stt-ocr-gateway.service" "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user enable --now stt-api.service ocr-api.service stt-ocr-gateway.service

echo "==> Terminé. Vérifie l'état avec : systemctl --user status stt-api ocr-api stt-ocr-gateway"
