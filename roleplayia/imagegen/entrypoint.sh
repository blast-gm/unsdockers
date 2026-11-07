#!/bin/bash
# O codigo da aplicacao (app.py/requirements.txt) nao vai na imagem: vive no
# volume persistente do Pterodactyl (/home/container). Fora dali o
# filesystem e somente leitura, entao HOME/caches tambem apontam pra la
# (mesma licao do manga-ocr/ocr-proxy).
cd /home/container
export HOME=/home/container
export XDG_CACHE_HOME="$HOME/cache"
export HF_HOME="$HOME/cache/huggingface"
export TORCH_HOME="$HOME/cache/torch"
mkdir -p "$XDG_CACHE_HOME" "$HF_HOME" "$TORCH_HOME" "$HOME/images"
exec > >(tee -a "$HOME/boot.log") 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

if [ ! -f "$HOME/app.py" ]; then
  echo "app.py nao encontrado em $HOME - nada a rodar."
  sleep infinity
fi

if [ -f "$HOME/requirements.txt" ]; then
  pip install --no-cache-dir -r "$HOME/requirements.txt"
fi

exec python3 "$HOME/app.py"
