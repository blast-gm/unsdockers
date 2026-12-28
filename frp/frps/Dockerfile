FROM        alpine:3.20

LABEL       author="Blast" maintainer="blastlindu@gmail.com"

# Fixado numa versao testada de verdade (ver frp/README.md: sintaxe do
# frps.toml - vhostHTTPPort/subDomainHost/allowPorts - validada rodando
# esse binario real, frps verify -c e um frps+frpc de ponta a ponta
# nessa versao). Pode trocar via --build-arg FRP_VERSION=vX.Y.Z ou
# FRP_VERSION=latest, mas ai vale reconferir a sintaxe manualmente.
ARG         FRP_VERSION=v0.72.1
ARG         TARGETARCH

# tini: PID 1 decente pra receber SIGINT (Stop do Pterodactyl) e encerrar
# o frps direito. curl/tar: so usados aqui no build pra baixar o binario.
RUN         apk add --no-cache ca-certificates tini curl tar bash \
            && set -eux; \
            if [ "$FRP_VERSION" = "latest" ]; then \
                FRP_VERSION=$(curl -fsSL https://api.github.com/repos/fatedier/frp/releases/latest \
                    | grep -o '"tag_name": *"[^"]*"' | head -n1 | cut -d'"' -f4); \
            fi; \
            echo "Instalando frp ${FRP_VERSION}"; \
            FRP_VERSION_NUM="${FRP_VERSION#v}"; \
            curl -fsSL -o /tmp/frp.tar.gz \
                "https://github.com/fatedier/frp/releases/download/${FRP_VERSION}/frp_${FRP_VERSION_NUM}_linux_${TARGETARCH}.tar.gz"; \
            mkdir -p /tmp/frp; \
            tar -xzf /tmp/frp.tar.gz -C /tmp/frp --strip-components=1; \
            mv /tmp/frp/frps /usr/local/bin/frps; \
            chmod +x /usr/local/bin/frps; \
            rm -rf /tmp/frp /tmp/frp.tar.gz

COPY        ./frps/entrypoint.sh /entrypoint.sh
RUN         chmod +x /entrypoint.sh

WORKDIR     /home/container

STOPSIGNAL  SIGINT

ENTRYPOINT  ["/sbin/tini", "-g", "--"]
CMD         ["/entrypoint.sh"]
