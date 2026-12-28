#!/bin/bash
# /home/container e o unico diretorio gravavel (volume persistente do
# Pterodactyl) - o frps.toml e regerado aqui a cada start, a partir das
# variaveis do egg, entao qualquer mudanca feita no painel (token, portas
# liberadas, subdominio etc.) vale no proximo Start sem precisar editar
# arquivo nenhum. O token NUNCA e impresso no boot.log - so vai pro
# frps.toml (arquivo, nao log).
cd /home/container
exec > >(tee -a /home/container/boot.log) 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

set -o pipefail

fail() { echo "ERRO: $*" >&2; exit 1; }

[ -z "$SERVER_PORT" ] && fail "SERVER_PORT nao veio do Pterodactyl (porta principal/alocacao padrao)"
[[ "$SERVER_PORT" =~ ^[0-9]+$ ]] || fail "SERVER_PORT=${SERVER_PORT} nao e um numero"

# Token nunca pode ficar vazio: sem ele qualquer frpc conectaria sem
# autenticar (auth.token vazio desliga a autenticacao no frp). Por isso
# falha aqui em vez de deixar o frps subir aberto.
if [ -z "$FRPS_TOKEN" ]; then
    fail "variavel FRPS_TOKEN nao configurada - sem token o frps ficaria aberto pra qualquer frpc"
fi

LOG_LEVEL="${LOG_LEVEL:-info}"
case "$LOG_LEVEL" in
    trace|debug|info|warn|error) ;;
    *) fail "LOG_LEVEL=${LOG_LEVEL} invalido - use trace, debug, info, warn ou error" ;;
esac

# --- Modo TCP/UDP classico (remotePort fixo, tipo tcp/udp) -----------------
#
# ALLOWED_PORTS aceita porta unica, lista separada por virgula e faixas
# com "-" (ex: "20000-20100,30005") - tem que bater exatamente com a(s)
# alocacao(oes) adicional(is) que voce criou pra essa instancia na aba
# Network do Pterodactyl, senao o frps recusa o tunel (allowPorts).
#
# IMPORTANTE: no frp, se "allowPorts" vier vazio OU a variavel nem for
# definida, o frps libera TODAS as 65535 portas pra qualquer frpc que
# souber o token (comportamento padrao do server/ports.Manager, testado
# na v0.72.1). Entao NUNCA deixamos o allowPorts realmente vazio: se
# ALLOWED_PORTS nao foi preenchida, o modo TCP/UDP classico fica
# efetivamente desligado usando como allowlist so o proprio SERVER_PORT -
# que ja esta ocupado pelo canal de controle do proprio frps (TCP) e,
# pra cobrir UDP tambem, ligamos "kcpBindPort" nesse mesmo numero (faz o
# frps abrir ele mesmo um listener UDP ali). Assim qualquer tentativa de
# tunel tcp/udp classico esbarra num "port unavailable" de verdade (o
# socket ja esta em uso) - SEM depender de privilegio de root/porta
# reservada, que varia de docker pra docker (muita imagem roda com
# net.ipv4.ip_unprivileged_port_start=0, entao "porta 1" sozinha NAO e
# garantia nenhuma). Confirmado em teste local com frps/frpc reais:
# TCP -> "port unavailable", UDP -> "acquire port <N> error: port
# unavailable". O modo HTTP por subdominio (vhostHTTPPort) abaixo NAO
# depende disso e continua funcionando normal.
KCP_TOML=""
if [ -n "$ALLOWED_PORTS" ]; then
    ALLOW_TOML=""
    IFS=',' read -ra PARTS <<< "$ALLOWED_PORTS"
    for part in "${PARTS[@]}"; do
        part="$(echo "$part" | xargs)"
        [ -z "$part" ] && continue
        if [[ "$part" == *-* ]]; then
            start="${part%-*}"
            end="${part#*-}"
            [[ "$start" =~ ^[0-9]+$ && "$end" =~ ^[0-9]+$ ]] \
                || fail "ALLOWED_PORTS=${ALLOWED_PORTS} tem uma faixa invalida (${part})"
            [ "$start" -ge 1 ] && [ "$end" -le 65535 ] && [ "$start" -le "$end" ] \
                || fail "ALLOWED_PORTS=${ALLOWED_PORTS}: faixa ${part} fora de 1-65535 ou invertida"
        else
            [[ "$part" =~ ^[0-9]+$ ]] || fail "ALLOWED_PORTS=${ALLOWED_PORTS} tem uma porta invalida (${part})"
            start="$part"
            end="$part"
            [ "$start" -ge 1 ] && [ "$start" -le 65535 ] \
                || fail "ALLOWED_PORTS=${ALLOWED_PORTS}: porta ${part} fora de 1-65535"
        fi
        ALLOW_TOML="${ALLOW_TOML}  { start = ${start}, end = ${end} },
"
    done
    if [ -z "$ALLOW_TOML" ]; then
        fail "ALLOWED_PORTS=${ALLOWED_PORTS} nao gerou nenhuma porta valida"
    fi
    TCP_MODE_DESC="${ALLOWED_PORTS}"
else
    ALLOW_TOML="  { start = ${SERVER_PORT}, end = ${SERVER_PORT} },
"
    KCP_TOML="kcpBindPort = ${SERVER_PORT}
"
    TCP_MODE_DESC="desativado (ALLOWED_PORTS vazia - nenhum tunel tcp/udp classico sera aceito)"
fi

# --- Modo HTTP por subdominio (frpc tipo "http" + subdomain) --------------
#
# VHOST_HTTP_PORT: porta adicional (alocada no Pterodactyl) onde o frps
# escuta HTTP puro pra rotear por Host - e essa porta que o Nginx Proxy
# Manager (ou qualquer proxy com SSL) deve apontar como destino/upstream.
# SUBDOMAIN_HOST: dominio base (ex: mcp.blast.net.br) - o frpc so precisa
# mandar "subdomain = algo" e o frps monta algo.mcp.blast.net.br sozinho.
VHOST_TOML=""
if [ -n "$VHOST_HTTP_PORT" ]; then
    [[ "$VHOST_HTTP_PORT" =~ ^[0-9]+$ ]] || fail "VHOST_HTTP_PORT=${VHOST_HTTP_PORT} nao e um numero"
    [ "$VHOST_HTTP_PORT" -ge 1 ] && [ "$VHOST_HTTP_PORT" -le 65535 ] \
        || fail "VHOST_HTTP_PORT=${VHOST_HTTP_PORT} fora de 1-65535"
    [ "$VHOST_HTTP_PORT" = "$SERVER_PORT" ] \
        && fail "VHOST_HTTP_PORT nao pode ser igual a SERVER_PORT (${SERVER_PORT}) - aloque uma porta adicional diferente"
    VHOST_TOML="vhostHTTPPort = ${VHOST_HTTP_PORT}
"
fi

if [ -n "$SUBDOMAIN_HOST" ]; then
    [[ "$SUBDOMAIN_HOST" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$ ]] \
        || fail "SUBDOMAIN_HOST=${SUBDOMAIN_HOST} nao parece um dominio valido (ex: mcp.blast.net.br)"
    [ -z "$VHOST_HTTP_PORT" ] \
        && fail "SUBDOMAIN_HOST configurado sem VHOST_HTTP_PORT - preencha as duas variaveis juntas pra habilitar tunel HTTP por subdominio"
    VHOST_TOML="${VHOST_TOML}subDomainHost = \"${SUBDOMAIN_HOST}\"
"
fi

cat > /home/container/frps.toml <<EOF
bindAddr = "0.0.0.0"
bindPort = ${SERVER_PORT}
${KCP_TOML}
${VHOST_TOML}
# log.to = "console" (nao um arquivo!): o Pterodactyl detecta o servidor
# "pronto" (config.startup.done) lendo o STDOUT do container - se o frps
# escrevesse o log so num arquivo (como estava antes), a mensagem de
# sucesso nunca apareceria no console do painel e ele ficaria preso em
# "Starting..." pra sempre (confirmado rodando o container de verdade:
# com log.to em arquivo, "docker logs" so mostra as linhas do nosso
# entrypoint, nunca as do frps). O "tee" no topo deste script ja grava
# tudo que vai pro stdout em /home/container/boot.log, entao a copia em
# disco continua existindo, so que no lugar certo.
log.to = "console"
log.level = "${LOG_LEVEL}"

auth.method = "token"
auth.token = "${FRPS_TOKEN}"

allowPorts = [
${ALLOW_TOML}]
EOF

echo "Porta principal (control/frpc): ${SERVER_PORT}"
echo "Tunel TCP/UDP classico (ALLOWED_PORTS): ${TCP_MODE_DESC}"
if [ -n "$VHOST_HTTP_PORT" ]; then
    echo "Tunel HTTP por subdominio: porta ${VHOST_HTTP_PORT}, host base '${SUBDOMAIN_HOST:-<nao configurado>}'"
else
    echo "Tunel HTTP por subdominio: desativado (VHOST_HTTP_PORT vazia)"
fi
echo "=== subindo frps ==="

exec frps -c /home/container/frps.toml
