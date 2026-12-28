FROM        debian:12-slim

LABEL       author="Blast" maintainer="blastlindu@gmail.com"

ENV         DEBIAN_FRONTEND=noninteractive \
            LANG=C.UTF-8

# git: clonar/atualizar o repo a cada start. maven: fallback quando o
# projeto nao tem mvnw. unzip/wget/curl: baixar gradle e o Android SDK
# cmdline-tools (eles nao vem em nenhum apt do Debian). Varios JDK da
# Temurin (8/11/17/21/25) porque mod/plugin de Minecraft antigo costuma
# exigir Java 8, versoes "medias" usam 17/21, e o Minecraft mais recente
# (1.21.4+/data pack novo) ja exige Java 25 - o entrypoint troca o
# "javac"/"java" ativo pela env JAVA_VERSION.
RUN         apt-get update \
            && apt-get install -y --no-install-recommends \
               curl wget unzip git ca-certificates gnupg tini \
            && curl -fsSL https://packages.adoptium.net/artifactory/api/gpg/key/public \
               | gpg --dearmor -o /usr/share/keyrings/adoptium.gpg \
            && echo "deb [signed-by=/usr/share/keyrings/adoptium.gpg] https://packages.adoptium.net/artifactory/deb bookworm main" \
               > /etc/apt/sources.list.d/adoptium.list \
            && apt-get update \
            && apt-get install -y --no-install-recommends \
               temurin-8-jdk temurin-11-jdk temurin-17-jdk temurin-21-jdk temurin-25-jdk maven \
            && apt-get clean && rm -rf /var/lib/apt/lists/*

# Gradle "de sistema" - so e usado quando o projeto NAO tem ./gradlew no
# repositorio (a grande maioria dos projetos modernos tem wrapper, que e
# sempre preferido por já travar a versão certa do gradle pro projeto).
ENV         GRADLE_VERSION=8.10.2
RUN         wget -q "https://services.gradle.org/distributions/gradle-${GRADLE_VERSION}-bin.zip" -O /tmp/gradle.zip \
            && unzip -q /tmp/gradle.zip -d /opt \
            && ln -s "/opt/gradle-${GRADLE_VERSION}/bin/gradle" /usr/local/bin/gradle \
            && rm /tmp/gradle.zip

# Android SDK cmdline-tools - plugins/mods de Minecraft nunca precisam
# disso, so entra em uso quando BUILD_SYSTEM=android (apps Android). As
# platforms/build-tools especificas sao instaladas pelo entrypoint via
# sdkmanager, conforme ANDROID_PLATFORM/ANDROID_BUILD_TOOLS, porque
# pre-instalar todas elas deixaria a imagem gigante pra quase ningum usar.
ENV         ANDROID_HOME=/opt/android-sdk \
            ANDROID_SDK_ROOT=/opt/android-sdk
RUN         mkdir -p "$ANDROID_HOME/cmdline-tools" \
            && wget -q https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip -O /tmp/cmdline-tools.zip \
            && unzip -q /tmp/cmdline-tools.zip -d "$ANDROID_HOME/cmdline-tools" \
            && mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest" \
            && rm /tmp/cmdline-tools.zip
ENV         PATH="${ANDROID_HOME}/cmdline-tools/latest/bin:${ANDROID_HOME}/platform-tools:${PATH}"
RUN         yes | sdkmanager --licenses >/dev/null 2>&1 || true \
            && sdkmanager --install "platform-tools" >/dev/null 2>&1 || true

COPY        ./builder/entrypoint.sh /entrypoint.sh
RUN         chmod +x /entrypoint.sh

WORKDIR     /home/container

STOPSIGNAL  SIGINT

ENTRYPOINT  ["/usr/bin/tini", "-g", "--"]
CMD         ["/entrypoint.sh"]
