FROM        python:3.11-slim

LABEL       author="Blast" maintainer="blastlindu@gmail.com"

ENV         DEBIAN_FRONTEND=noninteractive \
            PIP_NO_CACHE_DIR=1 \
            PYTHONUNBUFFERED=1

RUN         apt-get update \
            && apt-get install -y --no-install-recommends \
               libgomp1 curl tini \
            && apt-get clean && rm -rf /var/lib/apt/lists/*

# torch CPU-only, mesma licao do manga-ocr/ocr-proxy: node de producao
# nao tem GPU, roda com CUDA so inflaria a imagem a toa.
RUN         pip install --no-cache-dir torch --index-url https://download.pytorch.org/whl/cpu \
            && pip install --no-cache-dir \
               diffusers==0.31.0 \
               transformers==4.46.3 \
               accelerate==1.1.1 \
               safetensors \
               pillow \
               fastapi==0.115.5 \
               "uvicorn[standard]==0.32.1" \
               python-multipart

COPY        ./imagegen/entrypoint.sh /entrypoint.sh
RUN         chmod +x /entrypoint.sh

# Somente o runtime: o codigo da aplicacao (app.py) nao vai nessa imagem,
# fica no volume persistente do servidor (/home/container), fora deste repo.
# ENTRYPOINT (nao CMD) pq o egg do Pterodactyl nesse node ignora o campo
# "startup" - so assim garante que roda sempre, nao importa o que ele mande.
WORKDIR     /home/container

STOPSIGNAL  SIGINT
ENTRYPOINT  ["/usr/bin/tini", "-g", "--", "/entrypoint.sh"]
