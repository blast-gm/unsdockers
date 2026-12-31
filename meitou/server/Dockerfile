# Egg/Docker Pterodactyl para o servidor dedicado do MeitouClient
# (github.com/VlcekM/MeitouClient, docs/dedicated-server.md), uma reimplementacao em C#/.NET do
# Kenshi. Nenhum asset do jogo e distribuido aqui (nem pela MeitouClient): quem rodar o servidor
# precisa ter uma copia legal do Kenshi e fornece-la via /home/container/kenshi (ver README).
#
# A imagem oficial (ghcr.io/vlcekm/meitou-server) ja traz o binario certo pro Linux - sem as libs
# que so um jogo com tela usa (DLSS, NGX, FidelityFX, o world viewer) - e os ajustes de GC pra
# servidor dedicado (ver o Dockerfile deles em server/Dockerfile no repo do projeto). Em vez de
# recompilar tudo de novo aqui (arriscando divergir da build oficial e quebrar a paridade de mods
# com os clientes - docs/replication.md#mod-parity), so trocamos o entrypoint pelas convencoes do
# Pterodactyl:
#   - Tudo sob /home/container, o UNICO diretorio que o Wings monta e expoe por SFTP/gerenciador
#     de arquivos (a imagem oficial usa /kenshi e /data direto na raiz, que o painel nao ve).
#   - SERVER_PORT dinamico (a alocacao do Pterodactyl) no lugar do --listen 27015 fixo.
#   - STOPSIGNAL SIGINT preservado (a imagem oficial ja usa isso): segundo
#     docs/dedicated-server.md, SIGTERM (o sinal padrao do "docker stop") derruba na hora e perde
#     o progresso desde o ultimo save; SIGINT fecha limpo, salvando antes. O config.stop da egg
#     tem que ser "^C" (Wings manda SIGINT), nunca o stop padrao do painel.
ARG MEITOU_VERSION=0.60.0
FROM ghcr.io/vlcekm/meitou-server:${MEITOU_VERSION}

USER root
# tini: a imagem oficial nao traz; precisamos de um PID 1 que repasse sinais (SIGINT) de verdade
# pro processo do jogo em vez de ignora-los, o que aconteceria se /entrypoint.sh fosse PID 1 direto.
RUN apt-get update \
    && apt-get install -y --no-install-recommends tini \
    && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /entrypoint.sh
RUN chmod 755 /entrypoint.sh && mkdir -p /home/container

# So redireciona os caminhos que a imagem oficial ja aceita via env (KENSHI_PATH, MEITOU_DATA_DIR)
# pra dentro do volume unico do Pterodactyl. Nao precisamos recriar a logica de instalacao: o jogo
# em si continua sendo o binario e as libs que vieram da imagem oficial em /opt/meitou.
# HOME tambem aqui, de defesa (o entrypoint.sh ja exporta): o Wings roda o container com o uid
# que o node configurou, sem entrada em /etc/passwd - sem isso o .NET tenta escrever o estado dele
# em "/.local" (raiz do sistema de arquivos, somente leitura) e cai na subida.
ENV KENSHI_PATH=/home/container/kenshi \
    MEITOU_DATA_DIR=/home/container/data \
    HOME=/home/container
WORKDIR /home/container

STOPSIGNAL SIGINT
ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/entrypoint.sh"]
