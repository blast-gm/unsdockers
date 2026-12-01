# rust (egg genérica)

Imagem única para rodar **qualquer** projeto em Rust como servidor no Pterodactyl -
não é feita para um projeto específico, e **Git é opcional** (`USE_GIT=false` por
padrão).

## Sem Git (padrão)

A egg só usa o que já estiver no volume do servidor:

- **Binário pronto**: suba por SFTP/gerenciador de arquivos e aponte `BIN_PATH`
  pra ele - a egg roda direto, sem compilar nada.
- **Código-fonte sem repositório**: suba os arquivos do crate direto (zip
  extraído, etc) e a egg compila com `cargo build` normalmente.

## Com `USE_GIT=true`

Clona (ou atualiza, se `AUTO_UPDATE=true`) o repositório de `GIT_REPOSITORY`/
`GIT_BRANCH`/`GIT_TOKEN` antes de seguir pro mesmo fluxo abaixo.

## Depois de resolver os arquivos (com ou sem Git)

- Se houver um script `.pterodactyl/boot.sh` (no volume, ou dentro do
  repositório clonado), delega tudo pra ele - build, geração de configuração,
  execução. Esse é o caminho esperado pra qualquer projeto com necessidades
  próprias.
- Senão, compila um único crate com `cargo build` (variáveis `CARGO_PACKAGE`,
  `CARGO_TARGET`, `BUILD_PROFILE`, etc, ver `eggs/egg-rust-generic.json`) e
  executa o binário resultante.

Esta imagem nunca deve ganhar lógica específica de um projeto (nome de arquivo
de config, nome de plugin, porta fixa, etc) - isso é sempre responsabilidade
de quem sobe o próprio binário/código/`.pterodactyl/boot.sh`.
