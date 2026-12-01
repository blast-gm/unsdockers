########## builder ##########
FROM        rust:1-bookworm AS builder

LABEL       author="Blast" maintainer="blastlindu@gmail.com"

ENV         DEBIAN_FRONTEND=noninteractive \
            CARGO_NET_GIT_FETCH_WITH_CLI=true

RUN         apt-get update \
            && apt-get install -y --no-install-recommends \
               build-essential pkg-config cmake clang git ca-certificates \
            && apt-get clean && rm -rf /var/lib/apt/lists/*

ARG         SARIELSERVER_REF=main
WORKDIR     /build

# blast-gm/SarielServer: fork do servidor de Minecraft em Rust Pumpkin
# (https://github.com/Pumpkin-MC/Pumpkin), com o plugin sariel-essentials
# embutido no proprio repositorio em sariel-plugins/.
RUN         git clone --depth 1 --branch "${SARIELSERVER_REF}" \
               https://github.com/blast-gm/SarielServer.git /build/server

# Binario do servidor (nativo, x86_64)
RUN         cd /build/server \
            && cargo build --release -p pumpkin

# Plugin sariel-essentials, compilado para componente WebAssembly
RUN         rustup target add wasm32-wasip2 \
            && cd /build/server/sariel-plugins/sariel-essentials \
            && cargo build --target wasm32-wasip2 --release

########## runtime ##########
FROM        debian:bookworm-slim

LABEL       author="Blast" maintainer="blastlindu@gmail.com"

ENV         DEBIAN_FRONTEND=noninteractive

RUN         apt-get update \
            && apt-get install -y --no-install-recommends ca-certificates tini curl \
            && apt-get clean && rm -rf /var/lib/apt/lists/*

COPY        --from=builder /build/server/target/release/pumpkin /opt/pumpkin
COPY        --from=builder /build/server/sariel-plugins/sariel-essentials/target/wasm32-wasip2/release/sariel_essentials.wasm /opt/sariel-essentials.wasm

COPY        ./sarielserver/entrypoint.sh /entrypoint.sh
RUN         chmod +x /opt/pumpkin /entrypoint.sh

WORKDIR     /home/container

# 25565/tcp: Java Edition. 19132/udp: Bedrock Edition (ainda W.I.P. no
# Pumpkin - veja sariel-plugins/sariel-essentials/README.md do fork para
# o estado atual do cross-play).
EXPOSE      25565/tcp
EXPOSE      19132/udp

STOPSIGNAL  SIGINT

ENTRYPOINT  ["/usr/bin/tini", "-g", "--"]
CMD         ["/entrypoint.sh"]
