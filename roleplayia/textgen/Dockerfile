FROM        python:3.11-slim

LABEL       author="Blast" maintainer="blastlindu@gmail.com"

ENV         DEBIAN_FRONTEND=noninteractive \
            PIP_NO_CACHE_DIR=1 \
            PYTHONUNBUFFERED=1 \
            CMAKE_ARGS="-DGGML_NATIVE=OFF"

# build-essential/cmake: pra compilar o llama-cpp-python (sem wheel
# pre-buildado universal); libgomp1: runtime OpenMP do llama.cpp em CPU.
RUN         apt-get update \
            && apt-get install -y --no-install-recommends \
               build-essential cmake libgomp1 curl tini \
            && apt-get clean && rm -rf /var/lib/apt/lists/*

RUN         pip install --no-cache-dir \
               fastapi==0.115.5 \
               "uvicorn[standard]==0.32.1" \
               python-multipart \
               llama-cpp-python==0.3.4 \
               huggingface_hub

COPY        ./textgen/entrypoint.sh /entrypoint.sh
RUN         chmod +x /entrypoint.sh

# Somente o runtime: o codigo da aplicacao (app.py) nao vai nessa imagem,
# fica no volume persistente do servidor (/home/container), fora deste repo.
# ENTRYPOINT (nao CMD) pq o egg do Pterodactyl nesse node ignora o campo
# "startup" - so assim garante que roda sempre, nao importa o que ele mande.
WORKDIR     /home/container

STOPSIGNAL  SIGINT
ENTRYPOINT  ["/usr/bin/tini", "-g", "--", "/entrypoint.sh"]
