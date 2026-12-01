#!/bin/bash
# Egg generica pra QUALQUER projeto em Rust - nao sabe nada sobre nenhum
# projeto especifico. Git e OPCIONAL (USE_GIT=false por padrao): sem ele,
# a egg so compila/roda o que ja estiver em /home/container (enviado por
# SFTP, por exemplo - um binario pronto, ou o codigo-fonte). Com
# USE_GIT=true, clona/atualiza um repositorio antes disso. Um projeto que
# precisa de passos proprios (gerar config, compilar um artefato extra tipo
# um plugin wasm, etc) coloca isso num script .pterodactyl/boot.sh dentro
# do SEU PROPRIO repositorio/upload - essa egg so detecta e delega pra ele,
# nunca o contrario.
cd /home/container
exec > >(tee -a /home/container/boot.log) 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

export HOME=/home/container
# Convencao comum pra apps Rust que leem a porta do ambiente. Quem nao usa
# isso (ex: bind fixo num arquivo de config proprio) resolve no seu boot.sh.
export PORT="${SERVER_PORT:-8080}"
# So /home/container e gravavel aqui - o resto do sistema de arquivos
# (incluindo /usr/local/rustup, onde o toolchain foi instalado no build da
# imagem, e /usr/local/cargo, o CARGO_HOME padrao da imagem) e somente
# leitura. RUSTUP_TOOLCHAIN sozinho nao basta: o `cargo` do PATH padrao e
# so um atalho do rustup, que sincroniza/verifica o toolchain (escrevendo
# em /usr/local/rustup/tmp) toda vez que roda, mesmo com o toolchain ja
# fixado - e falha com "Read-only file system". Apontar o PATH direto pro
# binario real do (unico) toolchain instalado na imagem pula o rustup
# inteiro - o nome do diretorio nao segue um padrao fixo (pode ser
# "1.100.1-x86_64-unknown-linux-gnu" ou "stable-x86_64-unknown-linux-gnu"
# dependendo de como foi instalado), entao descobre qual e, em vez de adivinhar.
RUST_TOOLCHAIN_DIR=$(find /usr/local/rustup/toolchains -mindepth 1 -maxdepth 1 -type d | head -n1)
if [ -n "$RUST_TOOLCHAIN_DIR" ] && [ -d "$RUST_TOOLCHAIN_DIR/bin" ]; then
    export PATH="${RUST_TOOLCHAIN_DIR}/bin:${PATH}"
else
    echo "AVISO: nenhum toolchain encontrado em /usr/local/rustup/toolchains - usando cargo/rustc do PATH padrao (via rustup)."
fi

# CARGO_HOME da imagem (/usr/local/cargo) tambem e somente leitura - o
# registry de dependencias baixadas (~/.cargo/registry) precisa de um lugar
# gravavel, senao a primeira dependencia baixada ja derruba o build.
export CARGO_HOME="$HOME/.cargo"
mkdir -p "$CARGO_HOME"

WORKDIR="/home/container"

if [ "${USE_GIT:-false}" = "true" ]; then
    if [ -z "${GIT_REPOSITORY:-}" ]; then
        echo "ERRO: USE_GIT=true mas a variavel GIT_REPOSITORY nao foi definida."
        exit 1
    fi

    # Sem isto, um git clone/fetch sem credenciais numa URL privada FICA
    # PRESO esperando usuario/senha pra sempre (nao ha TTY aqui pra
    # perguntar e nem pra cancelar) em vez de falhar na hora com erro.
    export GIT_TERMINAL_PROMPT=0

    GIT_BRANCH="${GIT_BRANCH:-main}"
    REPO_DIR="/home/container/app"

    # Autentica via header HTTP (mesma tecnica do actions/checkout do
    # GitHub) em vez de token embutido na URL: um token na URL pode ser
    # pego/trocado por um credential helper global configurado na
    # imagem/node, o header no comando nao passa por nenhum helper.
    GIT_ARGS=()
    if [ -n "${GIT_TOKEN:-}" ]; then
        AUTH_HEADER="Authorization: Basic $(printf 'x-access-token:%s' "$GIT_TOKEN" | base64 -w 0)"
        GIT_ARGS=(-c "http.extraHeader=${AUTH_HEADER}")
    fi

    # Se o repositorio configurado mudou desde o ultimo boot (ex: trocou de
    # projeto), um fetch/reset contra o remote ANTIGO so vai falhar ou
    # atualizar a coisa errada - reclona do zero nesse caso.
    if [ -d "$REPO_DIR/.git" ]; then
        current_url=$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null)
        if [ "$current_url" != "$GIT_REPOSITORY" ]; then
            echo "GIT_REPOSITORY mudou ($current_url -> $GIT_REPOSITORY) - reclonando do zero."
            rm -rf "$REPO_DIR"
        fi
    fi

    if [ ! -d "$REPO_DIR/.git" ]; then
        echo "Clonando $GIT_REPOSITORY (branch $GIT_BRANCH)..."
        rm -rf "$REPO_DIR"
        if ! git "${GIT_ARGS[@]}" clone --branch "$GIT_BRANCH" --depth 1 "$GIT_REPOSITORY" "$REPO_DIR"; then
            echo "ERRO: falha ao clonar $GIT_REPOSITORY. Repositorio privado sem (ou com) GIT_TOKEN invalido? Rede do node bloqueada pelo GitHub?"
            exit 1
        fi
    elif [ "${AUTO_UPDATE:-true}" = "true" ]; then
        echo "Atualizando $REPO_DIR..."
        if ! git "${GIT_ARGS[@]}" -C "$REPO_DIR" fetch --depth 1 origin "$GIT_BRANCH" \
            || ! git -C "$REPO_DIR" reset --hard "origin/$GIT_BRANCH"; then
            echo "ERRO: falha ao atualizar $REPO_DIR (git fetch/reset)."
            exit 1
        fi
    else
        echo "AUTO_UPDATE=false - usando o checkout existente sem atualizar."
    fi

    WORKDIR="$REPO_DIR"
    [ -n "${GIT_SUBDIR:-}" ] && WORKDIR="$WORKDIR/$GIT_SUBDIR"
else
    echo "USE_GIT=false - usando os arquivos ja presentes em /home/container (envie por SFTP ou pelo gerenciador de arquivos)."
fi

cd "$WORKDIR" || { echo "ERRO: diretorio '$WORKDIR' nao existe."; exit 1; }

# Binario ja pronto (enviado direto, ou de um boot anterior): roda sem
# compilar nada. E o caminho mais simples quando nao se quer nem git nem
# cargo build nenhum - so sobe o binario e vai.
if [ -n "${BIN_PATH:-}" ] && [ -x "$BIN_PATH" ]; then
    echo "Executando binario ja existente: $BIN_PATH ${START_ARGS:-}"
    # shellcheck disable=SC2086
    exec "$BIN_PATH" ${START_ARGS:-}
fi

# Delega pro script do proprio projeto se ele existir. A partir daqui a
# responsabilidade de compilar e executar e inteiramente do boot.sh.
if [ -f ".pterodactyl/boot.sh" ]; then
    echo "Encontrado .pterodactyl/boot.sh - delegando build/execucao pra ele."
    chmod +x .pterodactyl/boot.sh
    exec .pterodactyl/boot.sh
fi

# Nem binario pronto, nem boot.sh: compila um unico crate com cargo.
if [ ! -f "Cargo.toml" ]; then
    echo "ERRO: nao ha BIN_PATH executavel, nem .pterodactyl/boot.sh, nem Cargo.toml em '$WORKDIR'."
    echo "Suba um binario (defina BIN_PATH), um projeto com .pterodactyl/boot.sh, ou um crate Cargo valido."
    exit 1
fi

# cargo respeita rust-toolchain(.toml) mesmo chamado diretamente (sem passar
# pelo shim do rustup no PATH): se o arquivo pede um canal por nome (ex:
# "stable") que nao bate com o toolchain ja instalado na imagem (instalado
# por versao, tipo "1.100.1"), cargo tenta resolver isso via rustup de
# qualquer jeito, escrevendo em /usr/local/rustup e falhando. So usamos o
# toolchain que ja vem na imagem, entao neutraliza o arquivo do projeto.
for f in rust-toolchain.toml rust-toolchain; do
    if [ -f "$f" ]; then
        echo "Ignorando $f do projeto - usando o toolchain da propria imagem."
        mv "$f" "${f}.disabled-by-egg"
    fi
done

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
