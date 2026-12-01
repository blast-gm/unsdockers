FROM        rust:1-bookworm

LABEL       author="Blast" maintainer="blastlindu@gmail.com"

ENV         DEBIAN_FRONTEND=noninteractive \
            CARGO_NET_GIT_FETCH_WITH_CLI=true

# build-essential/pkg-config/cmake/clang: cobre a maioria das crates com
# dependencias nativas (openssl-sys, rocksdb, etc) sem ter que adivinhar
# projeto por projeto. git: pra clonar o repo na hora do boot (ver
# entrypoint.sh) - nao vem codigo de nenhum projeto Rust dentro desta
# imagem, ela e generica pra qualquer um.
RUN         apt-get update \
            && apt-get install -y --no-install-recommends \
               build-essential pkg-config cmake clang git ca-certificates curl tini \
            && apt-get clean && rm -rf /var/lib/apt/lists/*

COPY        ./generic/entrypoint.sh /entrypoint.sh
RUN         chmod +x /entrypoint.sh

WORKDIR     /home/container

STOPSIGNAL  SIGINT

ENTRYPOINT  ["/usr/bin/tini", "-g", "--"]
CMD         ["/entrypoint.sh"]
