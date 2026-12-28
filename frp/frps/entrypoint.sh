#!/bin/bash
# /home/container e o unico diretorio gravavel (volume persistente do
# Pterodactyl) - o frps.toml e regerado aqui a cada start, a partir das
# variaveis do egg, entao qualquer mudanca feita no painel (token, portas
# liberadas etc.) vale no proximo Start sem precisar editar arquivo nenhum.
cd /home/container
exec > >(tee -a /home/container/boot.log) 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

set -o pipefail

[ -z "$SERVER_PORT" ] && { echo "ERRO: SERVER_PORT nao veio do Pterodactyl (porta principal/alocacao padrao)"; exec sleep infinity; }
[ -z "$FRPS_TOKEN" ] && { echo "ERRO: variavel FRPS_TOKEN nao configurada"; exec sleep infinity; }
[ -z "$ALLOWED_PORTS" ] && { echo "ERRO: variavel ALLOWED_PORTS nao configurada"; exec sleep infinity; }

LOG_LEVEL="${LOG_LEVEL:-info}"

# ALLOWED_PORTS aceita porta unica, lista separada por virgula e faixas
# com "-" (ex: "20000-20100,30005") - tem que bater exatamente com a(s)
# alocacao(oes) secundaria(s) que voce criou pra essa instancia na aba
# Network do Pterodactyl, senao o frps recusa o tunel (allowPorts).
ALLOW_TOML=""
IFS=',' read -ra PARTS <<< "$ALLOWED_PORTS"
for part in "${PARTS[@]}"; do
    part="$(echo "$part" | xargs)"
    [ -z "$part" ] && continue
    if [[ "$part" == *-* ]]; then
        start="${part%-*}"
        end="${part#*-}"
    else
        start="$part"
        end="$part"
    fi
    ALLOW_TOML="${ALLOW_TOML}  { start = ${start}, end = ${end} },
"
done
if [ -z "$ALLOW_TOML" ]; then
    echo "ERRO: ALLOWED_PORTS=${ALLOWED_PORTS} nao gerou nenhuma porta valida"
    exec sleep infinity
fi

cat > /home/container/frps.toml <<EOF
bindAddr = "0.0.0.0"
bindPort = ${SERVER_PORT}

log.to = "/home/container/frps.log"
log.level = "${LOG_LEVEL}"
log.maxDays = 3

auth.method = "token"
auth.token = "${FRPS_TOKEN}"

allowPorts = [
${ALLOW_TOML}]
EOF

echo "Porta principal (control/frpc): ${SERVER_PORT}"
echo "Portas liberadas pro tunel: ${ALLOWED_PORTS}"
echo "=== subindo frps ==="

exec frps -c /home/container/frps.toml
