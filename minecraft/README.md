# sarielserver (Minecraft em Rust, Java + Bedrock)

Imagem para rodar o [SarielServer](https://github.com/blast-gm/SarielServer) - nosso
fork do [Pumpkin](https://github.com/Pumpkin-MC/Pumpkin), servidor de Minecraft escrito
inteiramente em Rust, sem JVM. Vem com o plugin
[sariel-essentials](https://github.com/blast-gm/SarielServer/tree/main/sariel-plugins/sariel-essentials)
embutido (permissões estilo LuckPerms, homes, warps, spawn, tpa, economia e kits).

## Java x Bedrock no mesmo servidor

O Pumpkin tem suporte a Bedrock **nativo** no mesmo processo (sem precisar de um
Geyser separado): um listener Java (TCP) e um listener Bedrock rodam juntos, no
mesmo mundo. Isso ainda é **W.I.P. no upstream** - o transporte usado é NetherNet
(o mesmo do crossplay via Xbox/console), não o RakNet clássico sobre UDP que o
Geyser e os clientes Bedrock de celular/PC normalmente usam, então não está
confirmado que um cliente Bedrock comum já consegue conectar hoje. Teste antes de
depender disso.

Por padrão a imagem só expõe a porta Java (alocação principal da egg). Pra testar
o Bedrock, crie uma segunda alocação no servidor e configure a variável
`BEDROCK_PORT` da egg com ela.

## Build local

```
docker build -t sarielserver -f sarielserver/Dockerfile ./
```

A imagem compila o SarielServer (`SARIELSERVER_REF`, default `main`) e o plugin
sariel-essentials direto do GitHub a cada build - não há nada do código-fonte
deles vendorizado aqui.
