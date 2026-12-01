# rust (egg genérica)

Imagem única para rodar **qualquer** projeto em Rust como servidor no Pterodactyl -
não é feita para um projeto específico. No boot, o `entrypoint.sh` clona o
repositório git configurado na egg (`GIT_REPOSITORY`/`GIT_BRANCH`/`GIT_TOKEN`) e:

- Se o repositório tiver um script `.pterodactyl/boot.sh`, delega tudo pra ele
  (build, geração de configuração, execução). Esse é o caminho esperado pra
  qualquer projeto com necessidades próprias - inclusive o
  [SarielServer](https://github.com/blast-gm/SarielServer), que carrega o seu
  `boot.sh` no próprio repositório, não aqui.
- Senão, compila um único crate com `cargo build` (variáveis `CARGO_PACKAGE`,
  `CARGO_TARGET`, `BUILD_PROFILE`, etc, ver `eggs/egg-rust-generic.json`) e
  executa o binário resultante.

Esta imagem nunca deve ganhar lógica específica de um projeto (nome de arquivo
de config, nome de plugin, porta fixa, etc) - isso é sempre responsabilidade
do `.pterodactyl/boot.sh` do próprio projeto.
