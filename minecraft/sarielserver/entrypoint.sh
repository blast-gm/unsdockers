#!/bin/bash
# O volume persistente do Pterodactyl fica em /home/container - o resto do
# sistema de arquivos e SOMENTE LEITURA (mesma licao do manga-ocr/
# libretranslate). O Pumpkin escreve pumpkin.toml e os arquivos do mundo
# relativos ao diretorio de trabalho, por isso o cd abaixo.
cd /home/container
exec > >(tee -a /home/container/boot.log) 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

export HOME=/home/container

mkdir -p plugins
# O .wasm do plugin vem sempre da imagem (atualiza numa imagem nova); os
# dados dele (homes/warps/kits/economia/permissoes) ficam em
# plugins/data/sariel-essentials no volume e nao sao tocados aqui.
cp -f /opt/sariel-essentials.wasm plugins/sariel-essentials.wasm

if [ ! -f pumpkin.toml ]; then
    echo "Primeiro boot: gerando pumpkin.toml padrao..."
    # O Pumpkin escreve a config padrao ao carregar, antes de abrir a rede.
    # Deixa rodar alguns segundos so pra isso e mata: o resto (mundo etc)
    # e inicializado de verdade na execucao final, mais abaixo.
    timeout 5 /opt/pumpkin >/dev/null 2>&1 || true
fi

if [ -f pumpkin.toml ]; then
    # Porta Java: a alocacao principal do Pterodactyl.
    sed -i "s/0\.0\.0\.0:25565/0.0.0.0:${SERVER_PORT:-25565}/" pumpkin.toml

    # Porta Bedrock: so remapeia se uma 2a alocacao foi configurada na egg.
    # Sem isso o Bedrock continua habilitado por padrao, so que escutando
    # numa porta que o Pterodactyl nao expoe para fora do container.
    if [ -n "${BEDROCK_PORT:-}" ]; then
        sed -i "s/0\.0\.0\.0:19132/0.0.0.0:${BEDROCK_PORT}/" pumpkin.toml
    fi

    if [ -n "${MOTD:-}" ]; then
        sed -i "s/^motd = \".*\"/motd = \"${MOTD//\"/\\\"}\"/" pumpkin.toml
    fi
    if [ -n "${MAX_PLAYERS:-}" ]; then
        sed -i "s/^max_players = [0-9]*/max_players = ${MAX_PLAYERS}/" pumpkin.toml
    fi
    if [ -n "${ONLINE_MODE:-}" ]; then
        sed -i "s/^online_mode = .*/online_mode = ${ONLINE_MODE}/" pumpkin.toml
    fi

    # Sem console interativo aqui: sem isto o Pumpkin NEGA (nao trava, mas
    # nega) o pedido de permissao fs.write.data do sariel-essentials no
    # primeiro load, e o plugin fica sem conseguir salvar dados.
    sed -i "s/^ask_permission_confirmation = .*/ask_permission_confirmation = false/" pumpkin.toml
fi

exec /opt/pumpkin
