# Bendito Fogão, Infra

Configuração dos ambientes do sistema de controle de caixa da marmitaria delivery Bendito Fogão. Reúne as variáveis de ambiente que a API e o front-end precisam para rodar em cada ambiente.

A lista completa das variáveis está em [`variaveis.md`](variaveis.md), e os modelos de cada ambiente estão em `env/`. A configuração de implantação da produção está em [`producao/`](producao/README.md). O roteiro único do responsável para pôr a produção no ar na VPS e fazer a troca de 27/12/2026, na ordem, está em [`vps/`](vps/README.md).

## Ambientes

| Ambiente | Ramo | Uso |
|---|---|---|
| Homologação | `dev` | Validação do responsável antes de publicar |
| Produção | `main` | Sistema em uso no dia a dia |

## O que fica aqui

* Os nomes das variáveis de ambiente de cada parte do sistema, com a descrição do que cada uma faz.
* Um modelo de arquivo de variáveis por ambiente, sem valores secretos.
* A configuração de implantação da produção na VPS, com os roteiros de instalação, publicação, cópia, restauração e troca, em [`producao/`](producao/README.md).
* O roteiro único da montagem da produção na VPS e da troca, com o estado de cada item, em [`vps/`](vps/README.md).
* A preparação do computador do balcão: impressora de cupom Epson TM-T88V e atalhos do Chrome para imprimir com um clique, em `balcao/`.

## Segredos

Senhas, chaves e qualquer valor secreto não são gravados em texto aberto neste repositório nem em nenhum outro do projeto. Aqui ficam apenas os nomes das variáveis e modelos com valores de exemplo.

## Hospedagem

Homologação definida pelo responsável em 04/12/2026, publicada sempre da branch `dev`:

| Parte | Onde | Endereço |
|---|---|---|
| Front-end | Vercel, projeto `bendito-fogao-homolog` | https://bendito-fogao-homolog.vercel.app |
| API | Render, serviço Docker `bendito-fogao-homolog-api` (plano gratuito, Virginia), deploy automático a cada merge na `dev` | https://bendito-fogao-homolog-api.onrender.com |
| Banco | Render PostgreSQL 17 `bendito-fogao-homolog-db` (plano gratuito, expira em 03/01/2027) | só pela rede interna do Render |

* O `vercel.json` do front repassa `/api/*` para a API no Render. O navegador fala só com o domínio do Vercel, e o cookie `bf_sessao` (`SameSite=Strict`) funciona sem mudança na API. Por isso `VITE_API_URL` fica vazio na homologação e `CORS_ORIGENS` é o endereço do Vercel.
* O front ainda não está ligado ao GitHub no Vercel: a publicação é feita pelo `vercel deploy --prod` a partir da `dev`, até o app do Vercel no GitHub ter acesso ao repositório.
* No plano gratuito, a API dorme depois de alguns minutos sem uso e a primeira chamada pode levar perto de um minuto.
* Os valores secretos (senha do banco e resumo da senha do administrador) ficam só nas variáveis do serviço no Render. A senha do administrador fica com o responsável, fora dos repositórios.

Produção definida na spec 025, publicada sempre da branch `main`:

| Parte | Onde | Endereço |
|---|---|---|
| Front-end | Vercel, projeto `bendito-fogao`, publicado pelo fluxo do `bendito-delivary-app` a cada envio para a `main` | https://bendito-fogao.vercel.app |
| API | VPS Contabo, composição Docker `bendito-prod`, serviço `bendito-api`, atrás do Caddy; publicada pelo fluxo do `bendito-delivary-api` a cada envio para a `main` | https://91-90-80-167.sslip.io, só pelo repasse `/api` da tela |
| Banco | VPS, serviço `bendito-banco`, PostgreSQL 17, volume `bendito_prod_banco` | só pela rede interna da composição |
| Cópia de segurança | Manual, sob demanda, cifrada com `age` e baixada para a máquina do responsável, sem serviço pago; uma cópia local antes de cada publicação, 3 guardadas na VPS | fora da VPS |

* Os roteiros, o guia e o roteiro da troca de domingo estão em [`producao/`](producao/README.md).
* A promoção é sempre na ordem API e depois app.

## Fluxo de trabalho

* `main` é a produção e `dev` é a homologação.
* Todo trabalho nasce em um ramo próprio a partir de `dev` e chega por pull request. O merge é feito somente pelo responsável do projeto.
* Mudança em um ambiente vai primeiro para a homologação e só depois para a produção.

## Repositórios do projeto

* [bendito-delivary-documentacao](https://github.com/ramons02/bendito-delivary-documentacao): constituição, histórias de usuário e protótipo
* [bendito-delivary-api](https://github.com/ramons02/bendito-delivary-api): back-end em Java
* [bendito-delivary-app](https://github.com/ramons02/bendito-delivary-app): front-end em React
* [bendito-delivary-infra](https://github.com/ramons02/bendito-delivary-infra): este repositório
