#!/bin/bash
# Mesma licao do manga-ocr/LibreTranslate: /home/container e o UNICO
# diretorio gravavel (volume persistente do Pterodactyl), o resto da
# imagem e somente leitura. O repo clonado, o cache do gradle/maven/m2 e
# o SDK do Android baixado pelo sdkmanager em runtime TEM que morar aqui
# dentro, senao some a cada restart do container e o build fica lento
# (ou quebra) toda vez.
cd /home/container
exec > >(tee -a /home/container/boot.log) 2>&1
echo "=== boot $(date -u +%FT%TZ) ==="

set -o pipefail

export HOME=/home/container
export GRADLE_USER_HOME="$HOME/.gradle"
export M2_HOME_CACHE="$HOME/.m2"
export ANDROID_SDK_HOME="$HOME/.android"
mkdir -p "$GRADLE_USER_HOME" "$M2_HOME_CACHE" "$ANDROID_SDK_HOME" "$HOME/output"

# O console do Pterodactyl (xterm.js) entende cor ANSI, mas git/gradle/maven
# desligam a cor sozinhos porque o stdout deles nao e um tty de verdade (ele
# passa pelo tee do boot.log). Forcando aqui pra sair tudo colorido mesmo
# assim - sem isso o log fica cinza/branco do começo ao fim.
export TERM="${TERM:-xterm-256color}"
export FORCE_COLOR=1
export CLICOLOR_FORCE=1
export GIT_COLOR="-c color.ui=always -c color.status=always"
GRADLE_COLOR_OPTS="--console=rich"
MAVEN_COLOR_OPTS="-Dstyle.color=always"

# Processo que NUNCA sai sozinho depois de terminar (sucesso ou falha):
# se o container morrer logo apos subir, o Pterodactyl conta isso como
# CRASH e reinstala/reinicia tudo de novo. Entao em qualquer saida (erro
# ou build ok) ele fica em "sleep infinity" ate alguem clicar Stop
# (manda SIGINT, ver STOPSIGNAL no Dockerfile) - isso conta como parada
# normal, nao crash.
fail() { echo "ERRO: $*"; echo "=== BUILD FALHOU ==="; exec sleep infinity; }

[ -z "$GIT_REPO_URL" ] && fail "variavel GIT_REPO_URL nao configurada"
GIT_BRANCH="${GIT_BRANCH:-main}"
BUILD_SYSTEM="${BUILD_SYSTEM:-auto}"
JAVA_VERSION="${JAVA_VERSION:-21}"

# Troca o JDK ativo (java/javac) pela versao pedida. As 4 versoes ficam
# todas instaladas na imagem desde a build (ver Dockerfile); aqui so
# aponta os links em /usr/bin pra versao certa deste projeto.
JDK_DIR="/usr/lib/jvm/temurin-${JAVA_VERSION}-jdk-amd64"
if [ ! -d "$JDK_DIR" ]; then
    fail "JAVA_VERSION=${JAVA_VERSION} invalido - use 8, 11, 17, 21 ou 25"
fi
export JAVA_HOME="$JDK_DIR"
export PATH="$JAVA_HOME/bin:$PATH"
echo "JDK ativo: $(java -version 2>&1 | head -n1)"

# URL com token embutido so em memoria (nunca escrito em disco/log) para
# repositorio privado, igual se faz com segredo em CI.
CLONE_URL="$GIT_REPO_URL"
if [ -n "$GIT_TOKEN" ]; then
    CLONE_URL=$(echo "$GIT_REPO_URL" | sed -E "s#https://#https://${GIT_TOKEN}@#")
fi

REPO_DIR="$HOME/repo"
if [ ! -d "$REPO_DIR/.git" ]; then
    echo "Clonando $GIT_REPO_URL (branch $GIT_BRANCH)..."
    git $GIT_COLOR clone --branch "$GIT_BRANCH" --single-branch "$CLONE_URL" "$REPO_DIR" \
        || fail "git clone falhou"
else
    echo "Repositorio ja existe, baixando apenas o que mudou..."
    cd "$REPO_DIR" || fail "nao achei $REPO_DIR"
    git remote set-url origin "$CLONE_URL"
    git $GIT_COLOR fetch origin "$GIT_BRANCH" || fail "git fetch falhou"
    git $GIT_COLOR checkout -B "$GIT_BRANCH" "origin/$GIT_BRANCH" || fail "git checkout falhou"
    git $GIT_COLOR reset --hard "origin/$GIT_BRANCH" || fail "git reset falhou"
    git clean -fdx -e /output || true
fi

cd "$REPO_DIR" || fail "nao entrei no repo"
echo "Commit atual: $(git $GIT_COLOR log -1 --format='%C(yellow)%h%Creset %s')"

# Deteccao automatica do sistema de build do projeto, a nao ser que o
# usuario force via variavel BUILD_SYSTEM.
if [ "$BUILD_SYSTEM" = "auto" ]; then
    if [ -f "app/build.gradle" ] || [ -f "app/build.gradle.kts" ]; then
        BUILD_SYSTEM="android"
    elif [ -f "./gradlew" ] || [ -f "build.gradle" ] || [ -f "build.gradle.kts" ]; then
        BUILD_SYSTEM="gradle"
    elif [ -f "./mvnw" ] || [ -f "pom.xml" ]; then
        BUILD_SYSTEM="maven"
    else
        fail "nao deu pra detectar gradle/maven/android - configure BUILD_SYSTEM manualmente"
    fi
fi
echo "Sistema de build: $BUILD_SYSTEM"

OUTPUT_DIR="$HOME/output"
rm -rf "$OUTPUT_DIR"/*
collect_output() {
    # Copia os artefatos gerados (jar/apk/aab) pro /home/container/output,
    # fora da pasta do repo (que e descartavel/recriavel a qualquer hora).
    find . \
        \( -path '*/build/libs/*.jar' -o -path '*/target/*.jar' \
           -o -path '*/outputs/*.apk' -o -path '*/outputs/*.aab' \) \
        -newer /home/container/boot.log -type f 2>/dev/null \
        | while read -r f; do
            echo "Artefato: $f"
            cp "$f" "$OUTPUT_DIR/"
        done
}

if [ -n "$BUILD_COMMAND" ]; then
    echo "Executando BUILD_COMMAND customizado: $BUILD_COMMAND"
    bash -c "$BUILD_COMMAND" || fail "BUILD_COMMAND falhou"
    collect_output
elif [ "$BUILD_SYSTEM" = "maven" ]; then
    MAVEN_GOALS="${MAVEN_GOALS:-clean package}"
    if [ -f "./mvnw" ]; then
        chmod +x ./mvnw
        ./mvnw -B $MAVEN_COLOR_OPTS $MAVEN_GOALS || fail "maven (mvnw) falhou"
    else
        mvn -B $MAVEN_COLOR_OPTS $MAVEN_GOALS || fail "maven falhou"
    fi
    collect_output
elif [ "$BUILD_SYSTEM" = "gradle" ]; then
    GRADLE_TASK="${GRADLE_TASK:-build}"
    if [ -f "./gradlew" ]; then
        chmod +x ./gradlew
        ./gradlew --no-daemon $GRADLE_COLOR_OPTS $GRADLE_TASK || fail "gradle (gradlew) falhou"
    else
        gradle --no-daemon $GRADLE_COLOR_OPTS $GRADLE_TASK || fail "gradle falhou"
    fi
    collect_output
elif [ "$BUILD_SYSTEM" = "android" ]; then
    ANDROID_PLATFORM="${ANDROID_PLATFORM:-platforms;android-34}"
    ANDROID_BUILD_TOOLS="${ANDROID_BUILD_TOOLS:-build-tools;34.0.0}"
    GRADLE_TASK="${GRADLE_TASK:-assembleRelease}"
    echo "Instalando componentes do Android SDK: $ANDROID_PLATFORM / $ANDROID_BUILD_TOOLS"
    yes | sdkmanager --licenses >/dev/null 2>&1 || true
    sdkmanager --install "$ANDROID_PLATFORM" "$ANDROID_BUILD_TOOLS" \
        || fail "sdkmanager nao conseguiu instalar o SDK pedido"
    if [ -f "./gradlew" ]; then
        chmod +x ./gradlew
        ./gradlew --no-daemon $GRADLE_COLOR_OPTS $GRADLE_TASK || fail "gradle (gradlew) falhou"
    else
        gradle --no-daemon $GRADLE_COLOR_OPTS $GRADLE_TASK || fail "gradle falhou"
    fi
    collect_output
else
    fail "BUILD_SYSTEM=${BUILD_SYSTEM} desconhecido - use auto, gradle, maven ou android"
fi

echo "=== BUILD CONCLUIDO - artefatos em /home/container/output ==="
ls -la "$OUTPUT_DIR" || true

# O container continua de pe (sem reiniciar em loop) pra dar tempo de
# olhar o log/baixar o artefato pelo file manager; clicar em "Stop" no
# painel manda SIGINT (ver STOPSIGNAL no Dockerfile) e encerra na hora.
exec sleep infinity
