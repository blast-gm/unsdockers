#!/bin/bash
# Egg generica pra QUALQUER projeto em Rust - nao sabe nada sobre nenhum
# projeto especifico. Clona um repositorio git, compila com cargo e roda
# o binario resultante. Um projeto que precisa de passos proprios (gerar
# config, compilar um artefato extra tipo um plugin wasm, etc) coloca
# isso num script .pterodactyl/boot.sh dentro do SEU PROPRIO repositorio -
# essa egg so detecta e delega pra ele, nunca o contrario.
cd /home/container
exec > >(tee -a /home/container/boot.log) 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

export HOME=/home/container
# Convencao comum pra apps Rust que leem a porta do ambiente. Quem nao usa
# isso (ex: bind fixo num arquivo de config proprio) resolve no seu boot.sh.
export PORT="${SERVER_PORT:-8080}"
# Sem isto, um git clone/fetch sem credenciais numa URL privada FICA PRESO
# esperando usuario/senha pra sempre (nao ha TTY aqui pra perguntar e nem
# pra cancelar) em vez de falhar na hora com uma mensagem de erro.
export GIT_TERMINAL_PROMPT=0

if [ -z "${GIT_REPOSITORY:-}" ]; then
    echo "ERRO: defina a variavel GIT_REPOSITORY da egg (URL do repositorio git a clonar)."
    exit 1
fi

GIT_BRANCH="${GIT_BRANCH:-main}"
REPO_DIR="/home/container/app"

# Autentica via header HTTP (mesma tecnica do actions/checkout do GitHub)
# em vez de token embutido na URL: um token na URL pode ser pego/trocado por
# um credential helper global configurado na imagem/node, o header no
# comando nao passa por nenhum helper.
GIT_ARGS=()
if [ -n "${GIT_TOKEN:-}" ]; then
    AUTH_HEADER="Authorization: Basic $(printf 'x-access-token:%s' "$GIT_TOKEN" | base64 -w 0)"
    GIT_ARGS=(-c "http.extraHeader=${AUTH_HEADER}")
fi

if [ ! -d "$REPO_DIR/.git" ]; then
    echo "Clonando $GIT_REPOSITORY (branch $GIT_BRANCH)..."
    rm -rf "$REPO_DIR"
    if ! git "${GIT_ARGS[@]}" clone --branch "$GIT_BRANCH" --depth 1 "$GIT_REPOSITORY" "$REPO_DIR"; then
        echo "ERRO: falha ao clonar $GIT_REPOSITORY. Repositorio privado sem (ou com) GIT_TOKEN invalido?"
        exit 1
    fi
else
    if [ "${AUTO_UPDATE:-true}" = "true" ]; then
        echo "Atualizando $REPO_DIR..."
        if ! git "${GIT_ARGS[@]}" -C "$REPO_DIR" fetch --depth 1 origin "$GIT_BRANCH" \
            || ! git -C "$REPO_DIR" reset --hard "origin/$GIT_BRANCH"; then
            echo "ERRO: falha ao atualizar $REPO_DIR (git fetch/reset)."
            exit 1
        fi
    else
        echo "AUTO_UPDATE=false - usando o checkout existente sem atualizar."
    fi
fi

cd "$REPO_DIR"
if [ -n "${GIT_SUBDIR:-}" ]; then
    cd "$GIT_SUBDIR"
fi

# Delega pro script do proprio projeto se ele existir. A partir daqui a
# responsabilidade de compilar e executar e inteiramente do boot.sh.
if [ -f ".pterodactyl/boot.sh" ]; then
    echo "Encontrado .pterodactyl/boot.sh - delegando build/execucao pra ele."
    chmod +x .pterodactyl/boot.sh
    exec .pterodactyl/boot.sh
fi

# Sem boot.sh: fluxo generico de "um binario, um crate".
if [ -n "${CARGO_TARGET:-}" ]; then
    rustup target add "$CARGO_TARGET"
fi

BUILD_CMD=(cargo build)
[ "${BUILD_PROFILE:-release}" = "release" ] && BUILD_CMD+=(--release)
[ -n "${CARGO_PACKAGE:-}" ] && BUILD_CMD+=(-p "$CARGO_PACKAGE")
[ -n "${CARGO_TARGET:-}" ] && BUILD_CMD+=(--target "$CARGO_TARGET")
if [ -n "${CARGO_BUILD_ARGS:-}" ]; then
    # shellcheck disable=SC2206
    BUILD_CMD+=($CARGO_BUILD_ARGS)
fi

echo "Compilando: ${BUILD_CMD[*]}"
if ! "${BUILD_CMD[@]}"; then
    echo "ERRO: cargo build falhou."
    exit 1
fi

if [ -n "${BIN_PATH:-}" ]; then
    BIN="$BIN_PATH"
else
    PROFILE_DIR="debug"
    [ "${BUILD_PROFILE:-release}" = "release" ] && PROFILE_DIR="release"
    TARGET_DIR="target"
    [ -n "${CARGO_TARGET:-}" ] && TARGET_DIR="target/${CARGO_TARGET}"
    BIN_NAME="${CARGO_PACKAGE:-$(basename "$PWD")}"
    BIN="${TARGET_DIR}/${PROFILE_DIR}/${BIN_NAME}"
fi

echo "Executando: $BIN ${START_ARGS:-}"
# shellcheck disable=SC2086
exec "$BIN" ${START_ARGS:-}
