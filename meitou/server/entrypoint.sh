#!/bin/bash
# Entrypoint Pterodactyl do servidor dedicado do MeitouClient (Kenshi). So monta a linha de
# comando a partir das variaveis da egg e chama o binario oficial (/opt/meitou/MeitouClient, da
# imagem ghcr.io/vlcekm/meitou-server) - toda a logica do jogo em si (validar o save, abrir as
# portas, ler o meitou.server.json etc.) e dele, nao duplicamos nada disso aqui.
#
# Mesma licao do frps e do git-builder deste repo: /home/container e o UNICO diretorio gravavel
# que o Wings monta e mostra no SFTP/gerenciador de arquivos - por isso KENSHI_PATH e
# MEITOU_DATA_DIR (setados no Dockerfile) apontam pra dentro dele, em vez dos /kenshi e /data da
# imagem oficial.
set -o pipefail

# O Wings roda o container com o uid que o node configurou, quase sempre sem entrada em
# /etc/passwd - sem $HOME setado, o .NET (Environment.GetFolderPath/DataFolder.Root) tenta
# escrever em "/.local" (raiz do sistema de arquivos, somente leitura) e derruba com
# TypeInitializationException logo na subida. /home/container e o unico lugar gravavel que
# temos garantido, entao e o HOME certo aqui.
export HOME=/home/container

cd /home/container
exec > >(tee -a /home/container/boot.log) 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

fail() { echo "ERRO: $*" >&2; exit 1; }

[ -n "$SERVER_PORT" ] || fail "SERVER_PORT nao foi definido (o Pterodactyl sempre injeta essa variavel - rode isto dentro do painel)"
case "$SERVER_PORT" in ''|*[!0-9]*) fail "SERVER_PORT invalido: '$SERVER_PORT'" ;; esac

# O jogo nao vem com a instalacao: so entra em /home/container/kenshi quem o dono do servidor
# mandar (copia da propria compra do Kenshi). data/mods.cfg e o arquivo que confirma que ali e
# mesmo uma instalacao do jogo (docs/dedicated-server.md: "seu data/mods.cfg e a ordem de carga
# do servidor").
if [ ! -f "$KENSHI_PATH/data/mods.cfg" ]; then
    fail "Instalacao do Kenshi nao encontrada em $KENSHI_PATH/data/mods.cfg. Envie sua copia LEGAL do jogo (a pasta Kenshi inteira, com data/, etc.) pra dentro de 'kenshi/' na raiz do servidor via SFTP, ou peca pro admin do node configurar um Mount somente leitura do Kenshi compartilhado apontando pra essa pasta. Nenhum asset do jogo vem com esta imagem."
fi

mkdir -p "$MEITOU_DATA_DIR/logs"

TRANSPORT="${TRANSPORT:-udp}"
case "$TRANSPORT" in
    udp|tcp) ;;
    *) fail "TRANSPORT invalido: '$TRANSPORT' (use 'udp' ou 'tcp')" ;;
esac

if [ -n "$PLAYER_MODE" ]; then
    case "$PLAYER_MODE" in
        coop|clans) ;;
        *) fail "PLAYER_MODE invalido: '$PLAYER_MODE' (use 'coop' ou 'clans')" ;;
    esac
fi

is_port() {
    case "$1" in ''|*[!0-9]*) return 1 ;; esac
    [ "$1" -ge 1 ] && [ "$1" -le 65535 ]
}

for pair in "ADMIN_PORT:$ADMIN_PORT" "RCON_PORT:$RCON_PORT" "PUBLIC_PORT:$PUBLIC_PORT"; do
    name="${pair%%:*}"; value="${pair#*:}"
    if [ -n "$value" ] && ! is_port "$value"; then
        fail "$name invalido: '$value' (precisa ser um numero de porta entre 1 e 65535)"
    fi
done

if [ -n "$ADMIN_PORT" ] && [ "$ADMIN_PORT" = "$SERVER_PORT" ]; then fail "ADMIN_PORT nao pode ser igual a SERVER_PORT"; fi
if [ -n "$RCON_PORT" ] && [ "$RCON_PORT" = "$SERVER_PORT" ]; then fail "RCON_PORT nao pode ser igual a SERVER_PORT"; fi
if [ -n "$ADMIN_PORT" ] && [ -n "$RCON_PORT" ] && [ "$ADMIN_PORT" = "$RCON_PORT" ]; then fail "ADMIN_PORT e RCON_PORT nao podem ser a mesma porta"; fi

# admin/rcon so fazem sentido com as duas partes configuradas juntas (porta + senha): deixar so
# uma faltando e quase sempre esquecimento, nao intencao (docs/dedicated-server.md).
if [ -n "$ADMIN_PORT" ] && [ -z "$MEITOU_ADMIN_PASSWORD" ]; then fail "ADMIN_PORT foi definido mas MEITOU_ADMIN_PASSWORD esta vazio - defina os dois juntos, ou nenhum"; fi
if [ -z "$ADMIN_PORT" ] && [ -n "$MEITOU_ADMIN_PASSWORD" ]; then fail "MEITOU_ADMIN_PASSWORD foi definido mas ADMIN_PORT esta vazio - aloque uma porta extra no Pterodactyl e defina os dois juntos"; fi
if [ -n "$RCON_PORT" ] && [ -z "$MEITOU_RCON_PASSWORD" ]; then fail "RCON_PORT foi definido mas MEITOU_RCON_PASSWORD esta vazio - defina os dois juntos, ou nenhum"; fi
if [ -z "$RCON_PORT" ] && [ -n "$MEITOU_RCON_PASSWORD" ]; then fail "MEITOU_RCON_PASSWORD foi definido mas RCON_PORT esta vazio - aloque uma porta extra no Pterodactyl e defina os dois juntos"; fi

ARGS=(--server --no-gpu --listen "$SERVER_PORT")
[ "$TRANSPORT" = "tcp" ] && ARGS+=(--transport tcp)

# Sem --new-game/--load/--continue (nem no comando nem em EXTRA_ARGS), decide sozinho: continua o
# save mais novo se houver, ou comeca um mundo novo (mesma regra do entrypoint.sh oficial).
case " $EXTRA_ARGS " in
    *" --new-game "*|*" --load "*|*" --continue "*) ;;
    *)
        if [ -n "$(find "$MEITOU_DATA_DIR/save" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | head -n 1)" ]; then
            ARGS+=(--continue)
        else
            ARGS+=(--new-game)
        fi
        ;;
esac

[ -n "$PLAYER_MODE" ] && ARGS+=(--player-mode "$PLAYER_MODE")
[ -n "$MAX_PLAYERS" ] && [ "$MAX_PLAYERS" != "0" ] && ARGS+=(--max-players "$MAX_PLAYERS")
[ -n "$SERVER_NAME" ] && ARGS+=(--server-name "$SERVER_NAME")
[ -n "$MOTD" ] && ARGS+=(--motd "$MOTD")
[ "$PAUSE_WHEN_EMPTY" = "true" ] && ARGS+=(--pause-when-empty)
if [ "$PUBLIC" = "true" ]; then
    ARGS+=(--public)
    [ -n "$PUBLIC_PORT" ] && ARGS+=(--public-port "$PUBLIC_PORT")
    [ -n "$PUBLIC_HOST" ] && ARGS+=(--public-host "$PUBLIC_HOST")
fi
[ -n "$ADMIN_PORT" ] && ARGS+=(--admin-port "$ADMIN_PORT" --admin-bind 0.0.0.0)
[ -n "$RCON_PORT" ] && ARGS+=(--rcon-port "$RCON_PORT" --rcon-bind 0.0.0.0)

if [ -n "$EXTRA_ARGS" ]; then
    # shellcheck disable=SC2206
    EXTRA=($EXTRA_ARGS)
    ARGS+=("${EXTRA[@]}")
fi

echo "Porta principal (--listen, UDP ou TCP conforme TRANSPORT): $SERVER_PORT"
echo "Transporte: $TRANSPORT"
echo "Kenshi em: $KENSHI_PATH | dados em: $MEITOU_DATA_DIR"
[ -n "$ADMIN_PORT" ] && echo "Web admin: porta $ADMIN_PORT (HTTP, Basic Auth em texto puro - evite expor sem necessidade)"
[ -n "$RCON_PORT" ] && echo "RCON: porta $RCON_PORT (protocolo Source RCON, senha em texto puro - evite expor sem necessidade)"
echo "=== subindo MeitouClient ==="

exec /opt/meitou/MeitouClient "${ARGS[@]}"
