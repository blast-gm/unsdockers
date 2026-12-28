# frp/frps (servidor de tunel reverso)

Servidor [frp](https://github.com/fatedier/frp) (`frps`) pra expor softwares que rodam
sem IP público/atrás de NAT, usando o `frpc` desses softwares pra abrir um túnel
reverso até esse servidor Pterodactyl.

## Portas

- **Porta principal** (alocação padrão do Pterodactyl, env `SERVER_PORT` injetada
  automaticamente pelo painel): é a porta de **controle** - onde o `frpc` dos seus
  softwares se conecta e autentica com o token.
- **Porta(s) do túnel**: crie uma ou mais **alocações adicionais** na aba *Network* do
  servidor (qualquer porta livre do node), com a porta/faixa que preferir, e liste
  exatamente essas portas na variável `ALLOWED_PORTS` (ex: `20000-20100,30005`). O
  `frps` só aceita abrir túnel nas portas listadas ali (`allowPorts`) - é assim que ele
  recusa qualquer tentativa de tunelar numa porta que não foi alocada pra essa
  instância.

O `frps.toml` é gerado pelo `entrypoint.sh` a cada **Start**, a partir das variáveis do
egg - trocar token ou portas liberadas no painel e clicar Start de novo já aplica, sem
editar arquivo manualmente.

## Variáveis

| Variável | Uso |
|---|---|
| `FRPS_TOKEN` | Token que todo `frpc` precisa configurar igual (`auth.token`) |
| `ALLOWED_PORTS` | Porta(s)/faixa(s) liberadas para túnel, batendo com as alocações extras |
| `LOG_LEVEL` | `trace`/`debug`/`info`/`warn`/`error` |

## Configurando o frpc (do lado do software que você quer expor)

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

## Egg

`../eggs/egg-frps.json` - mesmo padrão de import manual dos outros eggs deste
repositório (a API do Pterodactyl não tem endpoint de import de egg).
