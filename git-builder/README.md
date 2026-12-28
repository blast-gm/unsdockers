# git-builder (compila Minecraft e Android a partir do GitHub)

Imagem genérica pra vincular um servidor Pterodactyl a um repositório + branch do
GitHub e compilar a cada **Start**: plugin/mod de Minecraft (Gradle ou Maven) ou app
Android (Gradle + Android SDK).

## O que acontece a cada Start

1. Se o repo ainda não foi clonado em `/home/container/repo`, clona (`git clone`).
   Se já existe, só baixa o que mudou (`git fetch` + `git reset --hard` na branch
   configurada) - não clona tudo de novo.
2. Detecta sozinho o sistema de build (`app/build.gradle` → Android, `gradlew`/
   `build.gradle` → Gradle, `mvnw`/`pom.xml` → Maven), ou usa o que a variável
   `Build System` forçar.
3. Troca o JDK ativo pela `Java Version` escolhida (8/11/17/21/25 - todos já vêm
   instalados na imagem).
4. Compila (`./gradlew`/`gradle`, `./mvnw`/`mvn`, ou instala o SDK do Android via
   `sdkmanager` e roda o gradle) e copia os artefatos (`.jar`/`.apk`/`.aab`) pra
   `/home/container/output`.
5. **Fica em standby (`sleep infinity`)**, com sucesso ou erro - o processo nunca
   termina sozinho. Isso é de propósito: se o container morresse sozinho pouco depois
   de subir, o Pterodactyl conta como **crash** e reinicia tudo de novo em loop. Pra
   encerrar de fato, clique em **Stop** no painel (manda `SIGINT`, que é tratado como
   parada normal).

O log do git/gradle/maven sai colorido mesmo passando pelo `tee` do `boot.log`
(`FORCE_COLOR`, `color.ui=always`, `--console=rich`, `-Dstyle.color=always`).

## Variáveis principais

| Variável | Uso |
|---|---|
| `GIT_REPO_URL` / `GIT_BRANCH` / `GIT_TOKEN` | Repo a acompanhar (token só pra privado) |
| `BUILD_SYSTEM` | `auto` / `gradle` / `maven` / `android` |
| `JAVA_VERSION` | `8`, `11`, `17`, `21` ou `25` (Minecraft mais recente pede 25) |
| `GRADLE_TASK` / `MAVEN_GOALS` | Task/goals a rodar |
| `ANDROID_PLATFORM` / `ANDROID_BUILD_TOOLS` | Só quando `BUILD_SYSTEM=android` |
| `BUILD_COMMAND` | Sobrescreve tudo acima com um comando customizado |

## Egg

`../eggs/egg-git-builder.json` - mesmo padrão de import manual dos outros eggs deste
repositório (a API do Pterodactyl não tem endpoint de import de egg).
