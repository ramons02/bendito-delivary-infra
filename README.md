# Bendito Fogão, Infra

Configuração dos ambientes do sistema de controle de caixa da marmitaria delivery Bendito Fogão. Reúne as variáveis de ambiente que a API e o front-end precisam para rodar em cada ambiente.

A lista completa das variáveis está em [`variaveis.md`](variaveis.md), e os modelos de cada ambiente estão em `env/`. A configuração de implantação entra quando a hospedagem for decidida.

## Ambientes

| Ambiente | Ramo | Uso |
|---|---|---|
| Homologação | `dev` | Validação do responsável antes de publicar |
| Produção | `main` | Sistema em uso no dia a dia |

## O que fica aqui

* Os nomes das variáveis de ambiente de cada parte do sistema, com a descrição do que cada uma faz.
* Um modelo de arquivo de variáveis por ambiente, sem valores secretos.
* A configuração de implantação de cada ambiente.

## Segredos

Senhas, chaves e qualquer valor secreto não são gravados em texto aberto neste repositório nem em nenhum outro do projeto. Aqui ficam apenas os nomes das variáveis e modelos com valores de exemplo.

## Hospedagem

A hospedagem e a forma de autenticação ainda não foram decididas. Entram como decisão do responsável do projeto antes da fase de código de produção, como prevê o Artigo VI da constituição.

## Fluxo de trabalho

* `main` é a produção e `dev` é a homologação.
* Todo trabalho nasce em um ramo próprio a partir de `dev` e chega por pull request. O merge é feito somente pelo responsável do projeto.
* Mudança em um ambiente vai primeiro para a homologação e só depois para a produção.

## Repositórios do projeto

* [bendito-delivary-documentacao](https://github.com/ramons02/bendito-delivary-documentacao): constituição, histórias de usuário e protótipo
* [bendito-delivary-api](https://github.com/ramons02/bendito-delivary-api): back-end em Java
* [bendito-delivary-app](https://github.com/ramons02/bendito-delivary-app): front-end em React
* [bendito-delivary-infra](https://github.com/ramons02/bendito-delivary-infra): este repositório
