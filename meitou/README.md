# MeitouClient - servidor dedicado de Kenshi

Egg + Docker do Pterodactyl pro servidor dedicado do [MeitouClient](https://github.com/VlcekM/MeitouClient),
uma reimplementação em C#/.NET do [Kenshi](https://lofigames.com/) que roda conteúdo, mods e saves
originais sem alteração. Documentação oficial do servidor dedicado:
[`docs/dedicated-server.md`](https://github.com/VlcekM/MeitouClient/blob/master/docs/dedicated-server.md).

## IMPORTANTE: nenhum asset do jogo vem com esta imagem

Nem o MeitouClient nem esta imagem distribuem qualquer arquivo do Kenshi. **Você precisa possuir
uma cópia legal do jogo** - a instalação pode trazer os arquivos de duas formas:

### Opção 1: baixar sozinho via Steam (steamcmd)

Preencha **Usuario da Steam** e **Senha da Steam** (a conta que *possui* o Kenshi na Steam) antes
de criar o servidor, ou edite as variáveis e clique em Reinstall. A instalação roda o steamcmd e
baixa o appid `233860` (Kenshi) direto pra `kenshi/`.

- Se a Steam pedir **Steam Guard** no primeiro login por aqui, a instalação falha e mostra no log
  pra onde o código foi mandado (e-mail ou app). Pegue o código, preencha em **Código Steam Guard**
  e clique em Reinstall de novo rapidamente (o código expira em minutos).
- Depois de um login bem-sucedido, a sessão fica guardada em `data/.steamcmd-home` (dentro do
  volume do servidor, não se perde entre reinstalações) - uma próxima atualização do jogo
  (Reinstall de novo) tem mais chance de não pedir Steam Guard outra vez pra mesma conta.
- **Senha da Steam só é usada durante a instalação** (processo efêmero do steamcmd) - não fica
  salva em nenhum arquivo deste repositório nem aparece no startup/log do servidor.
- Isso baixa de novo a cada Reinstall: útil pra atualizar o jogo, mas evite clicar em Reinstall à
  toa (steamcmd valida e só baixa o que mudou, então custa banda mas não leva tanto tempo quanto o
  primeiro download).

### Opção 2: enviar manualmente por SFTP

1. Crie o servidor deixando Usuario/Senha da Steam em branco (instalação só confirma que o volume existe).
2. Conecte por SFTP (dados de acesso na aba "File Manager"/"SFTP" do servidor no painel).
3. Copie a pasta de instalação do Kenshi **inteira** (a que tem `data/` dentro) para dentro da
   pasta `kenshi/` na raiz do servidor, resultando em `kenshi/data/mods.cfg`,
   `kenshi/data/vfs.exe` (ou equivalente), etc.

Em qualquer uma das duas opções: clique em Start só depois. Sem o Kenshi em `kenshi/data/mods.cfg`
o entrypoint recusa subir com uma mensagem clara (não fica em loop de crash: ele só falha e para,
exatamente como qualquer outro erro de configuração).

**Se você administra o node** e vai rodar vários servidores de Kenshi, evite baixar/copiar a
instalação (alguns GB) pra cada um: configure um
[Mount](https://pterodactyl.io/panel/1.0/configuration.html) somente leitura em `kenshi/` apontando
pra uma única instalação compartilhada no host - é o mesmo papel que o `-v /srv/kenshi:/kenshi:ro`
da documentação oficial cumpre fora do Pterodactyl.

A pasta `kenshi/` deve ser tratada como somente leitura pelo próprio jogo (ele só lê `data/mods.cfg`
pra saber a ordem de carregamento); os saves, configurações e caches ficam em `data/` (outra pasta
na raiz do servidor), que o Pterodactyl já gerencia como parte normal do volume do servidor.

## Portas

- **Porta principal** (a alocação padrão do Pterodactyl): é o `--listen` do servidor - onde os
  jogadores se conectam. UDP por padrão; mude a variável **Transporte** para `tcp` se preferir TCP
  (aí a alocação precisa ser TCP também, não UDP).
- **Porta do Admin (Web)** e **Porta do RCON**: alocações **adicionais**, opcionais - só crie se for
  usar o painel web de administração e/ou RCON (ver abaixo).
- **Porta Publica (se diferente)**: só preencha se o endereço que os jogadores alcançam de fora for
  diferente da porta alocada aqui - por exemplo se você expuser este servidor atrás do
  [egg de frps deste repositório](../frp/README.md) (frpc tipo `tcp`/`udp` com `remotePort`
  diferente da porta interna).

## Variáveis da egg

| Variável | Env | O que faz |
|---|---|---|
| Usuario da Steam | `STEAM_USER` | conta Steam dona do Kenshi, só usada na instalação (steamcmd) |
| Senha da Steam | `STEAM_PASS` | senha da conta acima, só usada na instalação |
| Codigo Steam Guard | `STEAM_AUTH` | código de uma vez, só quando a Steam pedir no primeiro login |
| Transporte | `TRANSPORT` | `udp` (padrão) ou `tcp` - `--transport` |
| Modo de Jogadores | `PLAYER_MODE` | `clans` ou `coop` - `--player-mode`, só importa num mundo novo |
| Maximo de Jogadores | `MAX_PLAYERS` | `--max-players`, 0 = sem limite |
| Nome do Servidor | `SERVER_NAME` | `--server-name`, até 48 caracteres |
| Mensagem do Dia | `MOTD` | `--motd` |
| Pausar Quando Vazio | `PAUSE_WHEN_EMPTY` | `--pause-when-empty` |
| Listagem Publica | `PUBLIC` | `--public`, exige Transporte=udp e a porta principal acessível da internet |
| Porta Publica (se diferente) | `PUBLIC_PORT` | `--public-port` |
| Host Publico (DNS) | `PUBLIC_HOST` | `--public-host`, registro DNS **A** (não CNAME) |
| Senha do Admin (Web) | `MEITOU_ADMIN_PASSWORD` | senha do painel web - preencha junto com a porta |
| Porta do Admin (Web) | `ADMIN_PORT` | `--admin-port`, alocação adicional |
| Senha do RCON | `MEITOU_RCON_PASSWORD` | senha do Source RCON - preencha junto com a porta |
| Porta do RCON | `RCON_PORT` | `--rcon-port`, alocação adicional |
| Host Token | `MEITOU_HOST_TOKEN` | token pra `--stop-with-host` (modo "Host game") |
| Chave de Traducao de Chat | `MEITOU_CHAT_TRANSLATION_KEY` | chave do LibreTranslate/Google/Azure, usado com `--chat-translation` em Argumentos Extras |
| Argumentos Extras | `EXTRA_ARGS` | qualquer outra flag, ex: `--freeze-offline --no-offline-raids --no-camera-leash --nav-prebake` |

A lista completa de opções de `--server` está em
[`docs/launch-options.md`](https://github.com/VlcekM/MeitouClient/blob/master/docs/launch-options.md)
e no próprio `--help` do binário. Opções sem variável dedicada nesta egg (regras de raide, hub de
clãs, upkeep de propriedade, etc.) também podem ir em **Argumentos Extras**, ou direto num
`data/meitou.server.json` enviado por SFTP (lido antes dos argumentos de linha de comando -
[`docs/dedicated-server.md#server-config`](https://github.com/VlcekM/MeitouClient/blob/master/docs/dedicated-server.md#server-config)).

## Web admin e RCON

- **Web admin**: preencha **Senha do Admin (Web)** + **Porta do Admin (Web)** juntas, abra
  `http://<ip-do-node>:<porta>/` e entre como `admin`. HTTP Basic manda a senha em texto puro -
  use uma senha forte; se puder, coloque atrás de um proxy HTTPS (ex: o
  [frps + Nginx Proxy Manager deste repositório](../frp/README.md), modo HTTP por subdomínio).
- **RCON**: preencha **Senha do RCON** + **Porta do RCON** juntas. Protocolo Source RCON padrão
  (`mcrcon`, `rcon-cli`, a maioria dos painéis de servidor de jogos) - também manda a senha em
  texto puro.

## Salvar antes de parar

`Stop` no painel manda `SIGINT` pro processo (é isso que a imagem oficial já espera - olhe o
`STOPSIGNAL SIGINT` do `Dockerfile` dela): o servidor salva (`shutdown`) e fecha limpo. **Nunca**
use "Kill"/force-stop pra encerrar de propósito: mata o processo na hora (`SIGTERM`/`SIGKILL`) e
perde tudo que aconteceu desde o último autosave (a cada 10 minutos de jogo não pausado).

## Imagem

`ghcr.io/blast-gm/unsdockers:meitou_server`, derivada da imagem oficial
`ghcr.io/vlcekm/meitou-server` (só trocando o entrypoint pelas convenções do Pterodactyl - tudo sob
`/home/container`, porta dinâmica, sem recompilar nada do jogo). Versão pinada no `Dockerfile`
(`ARG MEITOU_VERSION`); pra atualizar, rode o workflow `build meitou-server` manualmente passando a
tag nova (ex: `0.61.0` - sem o `v`, igual a imagem oficial publica) ou edite o `ARG` e dê push.

**Atenção à versão/protocolo**: este projeto muda rápido - já vimos o protocolo de rede subir de
versão em questão de horas (165 → 166 em um único dia). O Meitou Launcher atualiza o cliente
sozinho, então se o servidor ficar pinado numa versão antiga demais os jogadores recebem
"the server is older than the game (protocol X, the game's Y)" e não conseguem entrar. Se isso
acontecer: confira a versão/protocolo atual em
[`ghcr.io/vlcekm/meitou-server:latest`](https://github.com/vlcekm/meitou-server/pkgs/container/meitou-server)
(ou pergunte no servidor do projeto) e rode o workflow `build meitou-server` de novo passando essa
versão nova em `meitou_version`. A documentação oficial também avisa que clientes e servidor
precisam da mesma versão/commit pra mods funcionarem direito
([`docs/replication.md#mod-parity`](https://github.com/VlcekM/MeitouClient/blob/master/docs/replication.md#mod-parity)).

**Linux ARM64**: a imagem oficial só existe para `linux/amd64` (sem release ARM64 - ver
`docs/dedicated-server.md#linux-arm64`), então esta egg também só roda em nodes `amd64`.
