# frp/frps (servidor de tunel reverso)

Servidor [frp](https://github.com/fatedier/frp) (`frps`, versão pinada em
`v0.72.1` - ver comentário no `Dockerfile`) pra expor softwares que rodam sem IP
público/atrás de NAT, usando o `frpc` desses softwares pra abrir um túnel reverso até
esse servidor Pterodactyl. Dois modos de túnel, que podem conviver no mesmo `frps`:

1. **TCP/UDP clássico** - `frpc` pede uma `remotePort` fixa.
2. **HTTP por subdomínio** - pensado pro caso de uso real deste egg: expor servidores
   **MCP de apps Electron** (rodando em `127.0.0.1:7272` na máquina do usuário) atrás de
   um Nginx Proxy Manager com SSL, por subdomínio:

   ```
   Cliente de IA -> Nginx Proxy Manager (SSL, *.mcp.blast.net.br, noutra máquina)
                 -> frps (vhostHTTPPort)
                 -> frpc no PC do usuário
                 -> app Electron (127.0.0.1:7272)
   ```

A sintaxe abaixo (`vhostHTTPPort`, `subDomainHost`, `allowPorts`, `log.*`, `auth.*`) foi
conferida direto no código-fonte do frp `v0.72.1` (`pkg/config/v1/server.go`) e testada
de ponta a ponta: build real da imagem, container rodando de verdade (`docker run`),
`frps verify -c` no `frps.toml` gerado, e um `frps`+`frpc` reais conectando através das
portas publicadas pelo Docker, com um backend HTTP de teste respondendo em
`http://subdominio.mcp.blast.net.br/` através da porta HTTP vhost.

### `log.to` tem que ser `"console"`, nunca um arquivo

O Pterodactyl decide que o servidor "terminou de iniciar" lendo o **STDOUT do
container** e procurando a string de `config.startup.done` do egg (aqui,
`"frps started successfully"`). Isso só funciona se o `frps` realmente escrever esse
log no stdout. Rodando o container de verdade, confirmei que com `log.to` apontando
pra um arquivo (como estava numa versão anterior deste egg) o `docker logs` só mostra
as linhas do nosso `entrypoint.sh` - a mensagem de sucesso do `frps` fica presa dentro
do arquivo, nunca chega no stdout, e o painel ficaria travado em "Starting..." pra
sempre. Por isso `log.to = "console"` é fixo no `entrypoint.sh` - a cópia em disco
continua existindo do mesmo jeito, só que via `tee` do próprio script (em
`/home/container/boot.log`), que já captura stdout+stderr inteiro.

## Portas

- **Porta principal** (alocação padrão do Pterodactyl, env `SERVER_PORT` injetada
  automaticamente pelo painel): é a porta de **controle** (`bindPort`) - onde todo
  `frpc` se conecta e autentica com o token, pros dois modos de túnel.
- **Porta(s) do túnel TCP/UDP clássico**: crie uma ou mais **alocações adicionais** na
  aba *Network* do servidor, com a porta/faixa que preferir, e liste exatamente essas
  portas na variável `ALLOWED_PORTS` (ex: `20000-20100,30005`). O `frps` só aceita abrir
  túnel TCP/UDP nas portas listadas ali (`allowPorts`).
- **Porta do túnel HTTP por subdomínio**: crie **mais uma alocação adicional** e
  preencha `VHOST_HTTP_PORT` com ela (ex: `7997`) - é essa porta que o Nginx Proxy
  Manager (ou outro proxy com SSL) deve usar como *Forward Port*. Preencha também
  `SUBDOMAIN_HOST` com o domínio base (ex: `mcp.blast.net.br`); as duas variáveis têm
  que ser configuradas juntas.

### `ALLOWED_PORTS` vazia NÃO libera todas as portas

O `frps`, quando `allowPorts` não é definido (ou vem como lista vazia), libera por
padrão **as 65535 portas** pra qualquer `frpc` que souber o token - isso foi confirmado
lendo `server/ports/ports.go` do frp e reproduzido num teste local. Pra evitar isso, o
`entrypoint.sh` nunca deixa esse caso acontecer: se você deixar `ALLOWED_PORTS` em
branco (por exemplo, pra usar só o túnel HTTP por subdomínio), ele gera

```toml
bindPort = 7987          # = SERVER_PORT
kcpBindPort = 7987       # mesmo numero, so pra UDP

allowPorts = [
  { start = 7987, end = 7987 },  # mesmo numero = SERVER_PORT
]
```

ou seja, a única porta tecnicamente "liberada" é o próprio `SERVER_PORT` - que já está
ocupado pelo canal de controle TCP do próprio `frps`, e o `kcpBindPort` (um recurso
nativo do frp, usado normalmente pro transporte KCP) faz o `frps` abrir ele mesmo um
listener UDP nesse mesmo número. Qualquer tentativa de túnel TCP ou UDP clássico nessa
porta esbarra num `EADDRINUSE` de verdade - **sem depender de root nem de porta
privilegiada** (a versão anterior deste egg usava a porta 1 como armadilha, confiando
que o Wings do Pterodactyl roda sem root; isso quebra em qualquer Docker configurado
com `net.ipv4.ip_unprivileged_port_start=0`, bem comum, que deixa processo sem-root
abrir porta 1 numa boa). Testado com `frps`/`frpc` reais da v0.72.1: pedido de túnel
`tcp` devolve `start error: port unavailable`, e `udp` devolve
`start error: acquire port <N> error: port unavailable` - os dois por colisão de
socket, não por permissão. Na prática, isso desativa o modo TCP/UDP clássico sem abrir
mão de nada.

O `frps.toml` é gerado pelo `entrypoint.sh` a cada **Start**, a partir das variáveis do
egg - trocar token, portas liberadas, ou subdomínio no painel e clicar Start de novo já
aplica, sem editar arquivo manualmente. Nenhuma variável sensível (`FRPS_TOKEN`) é
impressa no `boot.log` - ela só vai parar dentro do `frps.toml` (arquivo, não log).

## Variáveis

| Variável | Uso |
|---|---|
| `FRPS_TOKEN` | Token que todo `frpc` precisa configurar igual (`auth.token`). Obrigatório - sem ele o servidor não sobe. |
| `ALLOWED_PORTS` | Porta(s)/faixa(s) liberadas para túnel TCP/UDP clássico. Vazio = modo TCP/UDP desativado (ver acima). |
| `VHOST_HTTP_PORT` | Alocação adicional onde o frps escuta HTTP puro por subdomínio. Vazio = túnel HTTP desativado. |
| `SUBDOMAIN_HOST` | Domínio base do túnel HTTP por subdomínio (ex: `mcp.blast.net.br`). Exige `VHOST_HTTP_PORT` preenchida junto. |
| `LOG_LEVEL` | `trace`/`debug`/`info`/`warn`/`error` |

Todas são validadas pelo `entrypoint.sh` antes de gerar o `frps.toml` - qualquer valor
inválido (porta fora de 1-65535, faixa invertida, domínio mal formado, token vazio,
`SUBDOMAIN_HOST` sem `VHOST_HTTP_PORT` etc.) imprime o motivo no console e encerra o
processo com **código de saída diferente de zero** (`exit 1`), em vez de subir com uma
configuração quebrada ou insegura, ou ficar parado fingindo sucesso. O Pterodactyl
mostra isso como falha de start - corrija a variável indicada no log e clique em Start
de novo.

## Configurando o frpc - túnel TCP/UDP clássico

```toml
serverAddr = "<IP do node Pterodactyl>"
serverPort = <porta principal alocada pro frps>

[auth]
method = "token"
token = "<mesmo FRPS_TOKEN>"

[[proxies]]
name = "meu-servico"
type = "tcp"
localIP = "127.0.0.1"
localPort = 8080
remotePort = <uma das portas listadas em ALLOWED_PORTS>
```

## Configurando o frpc - túnel HTTP por subdomínio (servidor MCP de app Electron)

No PC do usuário, ao lado do app Electron que expõe o MCP em `127.0.0.1:7272`:

```toml
serverAddr = "<IP do node Pterodactyl>"
serverPort = <porta principal alocada pro frps>

[auth]
method = "token"
token = "<mesmo FRPS_TOKEN>"

[[proxies]]
name = "mcp-electron"
type = "http"
localIP = "127.0.0.1"
localPort = 7272
subdomain = "<nome unico, ex: nome-do-usuario>"
```

Isso faz o serviço responder em `http://<subdomain>.<SUBDOMAIN_HOST>/` na porta
`VHOST_HTTP_PORT` do `frps` (HTTP puro, sem SSL - o SSL é feito pelo Nginx Proxy
Manager, um passo antes).

## Configurando o Proxy Host no Nginx Proxy Manager

O NPM fica numa máquina à parte, cuidando do SSL de `*.mcp.blast.net.br`, e manda o
tráfego pra porta `VHOST_HTTP_PORT` do node do Pterodactyl:

- **Domain Names**: `*.mcp.blast.net.br` (ou o subdomínio específico)
- **Scheme**: `http`
- **Forward Hostname/IP**: IP do node onde o `frps` roda
- **Forward Port**: o valor de `VHOST_HTTP_PORT` (ex: `7997`)
- **Websockets Support**: **ligado** - o MCP tende a usar WebSocket/SSE, e o frp
  repassa `Upgrade`/`Connection` sem problema, mas o NPM só faz o proxy dessas headers
  se essa opção estiver marcada.
- **SSL**: certificado wildcard (ou por subdomínio) pra `*.mcp.blast.net.br`, com
  "Force SSL" ligado.
- **Advanced** (bloco de configuração customizada do Nginx), pra evitar timeout/buffer
  cortando conexões longas de MCP:

  ```nginx
  proxy_buffering off;
  proxy_read_timeout 3600s;
  proxy_send_timeout 3600s;
  ```

## Fora do escopo (anotado, não implementado)

Autenticação por usuário via **server plugins** do frp (pra um usuário não conseguir
"tomar" o subdomínio de outro) **não foi implementada**. Hoje existe um único
`FRPS_TOKEN` compartilhado entre todo mundo que conectar - qualquer `frpc` com esse
token pode escolher qualquer `subdomain` livre. Isso é aceitável só pra teste/uso
pessoal; pra multi-usuário de verdade, precisaria de um `server plugin` HTTP (frp
chama um endpoint seu no `NewProxy`/`Login` pra validar token+subdomínio por usuário)
antes de abrir pra mais gente.

## Egg

`../eggs/egg-frps.json` - mesmo padrão de import manual dos outros eggs deste
repositório (a API do Pterodactyl não tem endpoint de import de egg).
