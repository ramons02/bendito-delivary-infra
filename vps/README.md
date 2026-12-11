# Produção na VPS: roteiro único do responsável

Roteiro, na ordem, para colocar a produção do Bendito Fogão no ar na VPS e fazer a troca de domingo 27/12/2026 (spec 025, Fase 9, tarefas T048 a T067). Cada item diz onde roda, o comando, o resultado esperado e como voltar atrás. Marque o andamento em [`estado.md`](estado.md).

Este roteiro só aponta para o que já está escrito em outro lugar:

* O que é comum à VPS (rede, Caddy, SSH da conta `deploy`) é do `Infra_vps` e fica lá, no [runbook dos sistemas hospedados](https://gitlab.com/ramonsillvagit/infra/-/blob/main/docs/runbook-sistemas-hospedados.md). Aqui cada passo de lá aparece pelo número, com um resumo de uma linha.
* O que é só do Bendito Fogão está em [`producao/`](../producao/README.md): o guia da produção, os roteiros e o [roteiro da troca](../producao/roteiro-da-troca.md).
* Os cenários citados são os do guia rápido da spec 025 (`bendito-delivary-documentacao/specs/025-publicar-a-producao/quickstart.md`).

## Regras de todos os itens

* **FisioClinic antes e depois.** Antes e depois de todo passo que mexe na VPS, rode na sua máquina, no clone do `Infra_vps`, `scripts/conferir-fisioclinic.sh`. Antes: sem `FISIOCLINIC OK`, o passo não começa. Depois: sem `FISIOCLINIC OK`, rode a volta do passo na hora.
* **Um passo por vez**, conferindo a saída antes do próximo.
* **Nada de segredo na tela**, no chat ou em arquivo do repositório: só nomes, modos, donos e impressões digitais. Os valores vêm do seu cofre, na pasta do Bendito Fogão.
* **Conta da VPS.** Os comandos da VPS rodam na sua conta de administrador, com `sudo`. Ela e o endereço não ficam neste repositório: nos comandos aparecem como `<conta>@<endereço da VPS>`.
* **Ordem da promoção.** Sempre a API primeiro e, só com o fluxo dela verde, o app. Cada promoção para a `main` da API ou do app publica a produção sozinha.

## 1. Chaves (T048 e T051)

**Situação: JÁ FEITO.** Os dois pares estão na sua máquina: `~/bendito-copia.key` (`age`, cuja pública já está em `producao/chave-publica.age.txt`) e `~/bendito-publicacao` com `~/bendito-publicacao.pub` (SSH ed25519, sem senha).

* **Onde:** seu computador.
* **Falta:** guardar as duas privadas no cofre, na pasta do Bendito Fogão, junto da senha do banco da produção, da senha da conta inicial e do resumo BCrypt dela (todos diferentes dos da homologação). Use a forma de inserir do seu cofre que lê do arquivo, sem mostrar o conteúdo.
* **Esperado:** o cofre lista as entradas pelo nome. Confira pela impressão digital, sem abrir a privada:

  ```bash
  ssh-keygen -lf ~/bendito-publicacao.pub    # SHA256:ndPYTBYgZlAtJXhjN0sFMPFAguPVO5jm3UBYzePLQsQ bendito-publicacao
  ```

* **Não apague ainda:** `~/bendito-publicacao` sai da máquina só no item 6.5, depois de cadastrada no GitHub (item 7.2). A `~/bendito-copia.key` pode sair com `shred -u ~/bendito-copia.key` quando você tiver conferido que o cofre a devolve inteira; o `restaurar-teste.sh` a pede sem eco, colada do cofre.
* **Volta:** se uma privada vazar, gere um par novo e refaça os itens que usam a pública: a `age` vai para `producao/chave-publica.age.txt` por pedido de merge; a SSH volta ao item 6.

## 2. GitLab do Infra_vps: mesclar !154 e depois !155 (T049)

* **Onde:** GitLab.
* **Comando:** mesclar, nessa ordem, https://gitlab.com/ramonsillvagit/infra/-/merge_requests/154 e depois https://gitlab.com/ramonsillvagit/infra/-/merge_requests/155. Depois, no clone do `Infra_vps` na sua máquina:

  ```bash
  git switch main && git pull
  ```

* **Decisão D1:** decidida. O SSH da VPS fica como está; nada a mudar no firewall para os executores do GitHub Actions.
* **Esperado:** os dois pedidos mesclados, esteira verde, e `docs/runbook-sistemas-hospedados.md` e `scripts/conferir-fisioclinic.sh` na `main` local.
* **Volta:** botão Revert de cada pedido no GitLab, na ordem inversa (!155 e depois !154). Nada foi feito na VPS ainda.

## 3. Parte comum na VPS: passos 0 a 5 do runbook do Infra_vps (T049)

* **Onde:** VPS (passos 0 a 4) e seu computador (passos 3 e 5). Os comandos e as voltas estão no runbook do `Infra_vps`; não são copiados aqui.
* **Antes e depois de cada passo:** `scripts/conferir-fisioclinic.sh` com `FISIOCLINIC OK`.

| Passo do runbook | O que faz | Esperado |
|---|---|---|
| 0 | Linha de base: memória, contêineres, redes e chaves do `deploy` | Nenhuma rede `bendito_*`; duas chaves no `deploy` |
| 1 | Cria a rede `bendito_borda` | `bridge internal=false` |
| 2 | Liga o Caddy à rede, sem recriar o contêiner | `bendito_borda` na lista de redes do `caddy`, sem queda |
| 3 | Sincroniza a plataforma (`plataforma/sincronizar.sh`, primeiro com `--seco`) | Mudam só `proxy/Caddyfile` e `proxy/compose.yaml`; o bloco `sslip` aparece no `Caddyfile` da VPS |
| 4 | Valida e recarrega o Caddy | `Valid configuration`; se o `validate` falhar, não recarregar |
| 5 | Confere o endereço novo e o certificado do `sslip.io` | `308` para `https`; `502` em `https://91-90-80-167.sslip.io/` até a API existir, sem erro de certificado; emissor Let's Encrypt ou ZeroSSL |

* **Volta:** a de cada passo, no runbook, na ordem inversa.

## 4. Promover a infra do Bendito e levar a main para a VPS (T056)

* **Onde:** GitHub, depois seu computador.
* **Comando (GitHub):** com os pedidos de merge da infra mesclados na `dev` (o PR #11, dos atalhos do balcão, fica aberto até a janela):

  ```bash
  gh pr create -R ramons02/bendito-delivary-infra --base main --head dev --title "Promove a dev para a main" --body "Promoção da infra da spec 025."
  gh pr checks <número> -R ramons02/bendito-delivary-infra --watch
  gh pr merge <número> -R ramons02/bendito-delivary-infra --merge
  ```

  A infra não publica nada sozinha: a promoção só muda o repositório.

* **Comando (seu computador):** leva uma cópia da `main` para a sua conta na VPS, sem depender de Git lá:

  ```bash
  git -C <clone do bendito-delivary-infra> fetch origin
  git -C <clone do bendito-delivary-infra> archive --format=tar --prefix=bendito-infra/ origin/main \
    | ssh <conta>@<endereço da VPS> 'rm -rf ~/bendito-infra && tar -x -C ~'
  ssh <conta>@<endereço da VPS> 'ls ~/bendito-infra/producao/instalar.sh'
  ```

* **Esperado:** "Testes da infra" verde, pedido mesclado e `~/bendito-infra/producao/instalar.sh` na VPS.
* **Volta:** no GitHub, `gh pr revert <número> -R ramons02/bendito-delivary-infra` (ou o botão Revert) e mesclar a reversão; na VPS, `rm -rf ~/bendito-infra`.

## 5. Espaço do Bendito na VPS: instalar, conferir, .env e banco (T057, passos 6 e 9 do runbook)

* **Onde:** VPS. FisioClinic conferido antes e depois.
* **Comandos**, na ordem (detalhes em [`producao/README.md`](../producao/README.md), "Montagem", passos 2 a 5):

  ```bash
  cd ~/bendito-infra && sudo producao/instalar.sh
  sudoedit /opt/bendito/prod/conferencias.env
  sudo /opt/bendito/bin/gravar-env.sh
  sudo docker compose -p bendito-prod --env-file /opt/bendito/prod/imagem.env -f /opt/bendito/prod/compose.yaml up -d bendito-banco
  ```

* **Esperado:**
  * `instalar.sh`: `Instalado. Arquivos preservados: <lista>.`
  * `conferencias.env`: `CONFERIR_API=https://91-90-80-167.sslip.io/api/v1/marca` e, em `CONFERIR_OUTRO_SISTEMA`, a lista do passo 6 do runbook (tela e saúde da API do FisioClinic, produção e homologação).
  * `gravar-env.sh`: pede sem eco a senha do banco (duas vezes) e o resumo BCrypt da conta inicial, colados do cofre, e mostra `Gravado /opt/bendito/prod/.env (600) com: <nomes>.` O resumo sai de `htpasswd -nBC 12 ""`, digitando a senha quando pedida e tirando o `:` do começo (`variaveis.md`).
  * Banco: `bendito-banco` em pé (`sudo docker ps --filter name=bendito-banco`), sem porta publicada.
  * Donos e modos: passo 9 do runbook, com `ok: deploy não escreve no publicar.sh` e `ok: deploy não escreve em bin/`.
* **Volta:**
  * `instalar.sh` e donos: rodar `instalar.sh` de novo, que corrige donos e modos e não apaga nada.
  * `.env`: rodar `gravar-env.sh` de novo, que regrava o arquivo inteiro.
  * Banco, ainda vazio: `sudo docker compose -p bendito-prod --env-file /opt/bendito/prod/imagem.env -f /opt/bendito/prod/compose.yaml down`. Se a senha do banco tiver mudado depois da primeira subida, só com o banco vazio: o mesmo comando com `down -v`, que apaga o volume `bendito_prod_banco`.

## 6. Chave de publicação na conta deploy (T049 e T054, passos 7, 8 e 10 do runbook)

* **Onde:** VPS (passo 7 e a impressão digital do servidor no passo 8) e seu computador (`known_hosts` do passo 8 e provas do passo 10). FisioClinic conferido antes e depois. Mantenha a sessão atual da VPS aberta enquanto mexe no `authorized_keys`.

| Subpasso | Passo do runbook | O que faz | Esperado |
|---|---|---|---|
| 6.1 | 7 | Guarda uma cópia do `authorized_keys` do `deploy` e acrescenta a linha `command="/opt/bendito/bin/publicar.sh",restrict ... bendito-publicacao` | `diff` mostra só a linha nova; 3 chaves, a nova com `SHA256:ndPYTBYgZlAtJXhjN0sFMPFAguPVO5jm3UBYzePLQsQ bendito-publicacao`; `600 deploy deploy` |
| 6.2 | 8 | Impressão digital da chave do servidor na VPS e `ssh-keyscan` na sua máquina, gravando `~/bendito-known-hosts` | As duas impressões digitais iguais |
| 6.3 | 10 | Provas da chave, da sua máquina, com `~/bendito-publicacao` | `Informe a imagem pelo resumo sha256.` e código 2 no `ls`; código 2 na forma do `deploy-gate`; sem terminal e código 2 no `ssh -t` |
| 6.4 | | Item 7 inteiro (environment e segredos no GitHub) | `VPS_CHAVE_PUBLICACAO` cadastrado |
| 6.5 | 10 | Só DEPOIS do 7.2: `shred -u ~/bendito-publicacao` | A privada fica só no cofre e no GitHub |

* **Volta:** a do passo 7 do runbook (`sed` que tira a linha ` bendito-publicacao` e `stat` com `600 deploy deploy`). Depois do 6.5, uma chave nova exige gerar outro par e refazer 6.1 a 6.5 e o segredo do item 7.2.

## 7. GitHub: environment producao e segredos (T050, T053, T054 e T055)

* **Onde:** GitHub e Vercel, pelo navegador ou pelo `gh` no seu computador.

**7.1. Environment `producao` nos dois repositórios** (`bendito-delivary-api` e `bendito-delivary-app`).

* No navegador: Settings, Environments, New environment, nome `producao`. Em Deployment branches and tags, Selected branches and tags, Add deployment branch or tag rule, `main`. Required reviewers desmarcado e Wait timer em 0.
* Pelo `gh`, para cada repositório (`R=ramons02/bendito-delivary-api` e depois `R=ramons02/bendito-delivary-app`):

  ```bash
  gh api -X PUT repos/$R/environments/producao -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
  gh api -X POST repos/$R/environments/producao/deployment-branch-policies -f name=main -f type=branch
  gh api repos/$R/environments/producao --jq '{nome: .name, regras: .protection_rules, ramos: .deployment_branch_policy}'
  ```

* **Esperado:** `producao` nos dois, sem regra de revisor nem espera, só com a `main`.

**7.2. Segredos da API** (`bendito-delivary-api`, environment `producao`). Cada valor entra pela entrada padrão ou pelo pedido sem eco do `gh`, nunca na linha de comando:

```bash
R=ramons02/bendito-delivary-api
gh secret set VPS_CHAVE_PUBLICACAO --env producao -R $R < ~/bendito-publicacao
gh secret set VPS_KNOWN_HOSTS --env producao -R $R < ~/bendito-known-hosts
gh secret set VPS_HOST --env producao -R $R          # pede o valor: o endereço da VPS do passo 8 do runbook
gh secret list --env producao -R $R
```

* `VPS_CHAVE_PUBLICACAO`: a privada do item 1. `VPS_KNOWN_HOSTS`: a linha conferida no 6.2. `VPS_HOST`: o endereço da VPS.
* **Esperado:** `gh secret list` mostra os três nomes, sem valores. Agora o 6.5.

**7.3. Valores do Vercel** (projeto `bendito-fogao`, já criado, sem ligação ao GitHub):

* `VERCEL_TOKEN`: no Vercel, Account Settings, Tokens, Create, com nome `bendito-publicacao-producao`. O valor aparece uma vez: guarde no cofre e cole direto no `gh secret set`.
* `VERCEL_ORG_ID`: Settings da conta (ou do time) no Vercel, General, campo do ID (`team_...`; numa conta pessoal, o ID da conta em Account Settings).
* `VERCEL_PROJECT_ID`: projeto `bendito-fogao`, Settings, General, Project ID (`prj_...`).
* Outra forma para os dois IDs: numa pasta vazia fora dos repositórios, `npx vercel link --project bendito-fogao` e ler `.vercel/project.json` (`orgId` e `projectId`); apague a pasta depois.

**7.4. Segredos do app** (`bendito-delivary-app`, environment `producao`):

```bash
R=ramons02/bendito-delivary-app
gh secret set VERCEL_TOKEN --env producao -R $R          # pede o valor sem eco
gh secret set VERCEL_ORG_ID --env producao -R $R
gh secret set VERCEL_PROJECT_ID --env producao -R $R
gh secret list --env producao -R $R
```

* **Esperado:** os três nomes listados.
* **Volta (item inteiro):** `gh secret delete <NOME> --env producao -R $R` para cada segredo; `gh api -X DELETE repos/$R/environments/producao` apaga o environment; o token do Vercel é revogado em Account Settings, Tokens.

## 8. Promover a API: publica sozinha (T058, passo 14 do runbook)

* **Onde:** GitHub. FisioClinic conferido antes e depois.
* **Comando:**

  ```bash
  R=ramons02/bendito-delivary-api
  gh pr create -R $R --base main --head dev --title "Promove a dev para a main" --body "Primeira publicação da produção (spec 025)."
  gh pr checks <número> -R $R --watch
  gh pr merge <número> -R $R --merge
  gh run list -R $R --workflow publicar-producao.yml -L 1
  gh run watch <id da execução> -R $R
  ```

* **Primeira vez:** o pacote `ghcr.io/ramons02/bendito-delivary-api` nasce privado e o job `publicacao` fica vermelho com `A imagem não baixou. Nada foi trocado.` (código 1). No GitHub, Packages, `bendito-delivary-api`, Package settings, Danger Zone, Change visibility, Public. Depois repita só o job que falhou: `gh run rerun <id da execução> --failed -R $R`.
* **Esperado:** no registro do job `publicacao`, `Publicado: <resumo> (commit <commit>).` e:

  ```bash
  curl -s -o /dev/null -w '%{http_code}\n' https://91-90-80-167.sslip.io/api/v1/marca     # 200
  ```

* **Volta:** o `publicar.sh` volta sozinho à imagem anterior quando a nova não responde (códigos 4 e 5; na primeira publicação, sem anterior, a API fica parada). Para tirar uma versão já publicada, reverta o pedido na `main` da API: a reversão publica a versão anterior. Códigos e mensagens na tabela de "Publicação" de [`producao/README.md`](../producao/README.md).

## 9. Promover o app: publica a tela (T059)

* **Onde:** GitHub, só com o item 8 verde.
* **Comando:**

  ```bash
  R=ramons02/bendito-delivary-app
  gh pr create -R $R --base main --head dev --title "Promove a dev para a main" --body "Primeira publicação da tela da produção (spec 025)."
  gh pr checks <número> -R $R --watch
  gh pr merge <número> -R $R --merge
  gh run list -R $R --workflow publicar-producao.yml -L 1
  gh run watch <id da execução> -R $R
  ```

* **Esperado:** resumo da execução com `Ambiente: producao`, `Projeto: bendito-fogao` e o commit; https://bendito-fogao.vercel.app abre com HTTPS (cenário 1). Se o Vercel der outro endereço, pare: trocam `CORS_ORIGENS`, os atalhos do balcão e a documentação.
* **Volta:** reverter o pedido na `main` do app (publica a tela anterior) ou, no Vercel, Deployments, a publicação anterior, Promote to Production. Reserva manual: `node scripts/publicar-tela.js producao` no app, com a `main` e a árvore limpa.

## 10. Provas de isolamento e de recursos (T060, passos 11 a 13 do runbook)

* **Onde:** VPS (passos 11 e 12) e seu computador (passo 13 e cenários).

| Passo do runbook | O que prova | Esperado |
|---|---|---|
| 11 | Isolamento das redes `bendito_borda` e `bendito_interna` | Na borda só `caddy` e `bendito-api`; `internal=true` na interna; nenhum nome do FisioClinic resolve; `banco_prod` inalcançável pelo IP |
| 12 | Recursos e limites depois da montagem | `bendito-api` com 1 GB e 1 CPU, `bendito-banco` com 512 MB e 0,5 CPU, sem portas; uso total abaixo de 50% da RAM |
| 13 | Portas de fora, IPv4 e IPv6 (`scripts/verificar-portas.sh ... --fase2`) | Só 22, 80 e 443 abertas; 5432 e 8080 fechadas |

* Em seguida, os cenários 2, 3, 4 e 6 do guia rápido.
* **Volta:** estas provas só leem. Se uma falhar, pare e trate pela esteira de quem é dono da parte (o `Infra_vps` para rede, Caddy e portas; este repositório para a composição).

## 11. Antes de 27/12: cópia, restauração, ensaio e volta provocada (T061 a T064)

* **Onde:** seu computador e VPS.

| Subpasso | Cenário | Onde | Comando | Esperado |
|---|---|---|---|---|
| 11.1 | 7 | Seu computador | `BENDITO_VPS_SSH=<conta>@<endereço da VPS> producao/baixar-copia.sh <pasta>` | `Cópia baixada: bendito-prod-<data> (<bytes> bytes).` e os dois `.age` com `600` |
| 11.2 | 8 | Seu computador, com Docker | `producao/restaurar-teste.sh <pasta>/bendito-prod-<data>.dump.age <pasta>/bendito-prod-<data>.conferencia.age`, colando a chave `age` do cofre | `Restauração conferida: igual.` e o tempo |
| 11.3 | 15 | VPS e GitHub | `CONFERIR_API` apontado para `/api/v1/inexistente` em `conferencias.env`, e `gh run rerun <id da última execução verde> --job <id do job publicacao> -R ramons02/bendito-delivary-api` | Job vermelho com `A versão nova não respondeu. A anterior voltou.`; `IMAGEM_ATUAL` igual à anterior; cópia local nova |
| 11.4 | 15 | VPS e GitHub | Devolver o `CONFERIR_API` certo e repetir o job | Verde, `Publicado: ...`; FisioClinic responde |
| 11.5 | 9 | VPS | `sudo ls -l /opt/bendito/copias-locais/` depois de quatro publicações | 3 cópias, `600`, dono `deploy` |
| 11.6 | 10 | Seu computador e VPS | `producao/copiar-homologacao.sh <pasta do ensaio>`, levar os dois arquivos para a VPS, `restaurar-teste.sh --arquivo-local homologacao.dump homologacao-conferencia.txt`, depois `restaurar-producao.sh --esvaziar` e repetir o job `publicacao` | `Restauração conferida: igual.` com o tempo anotado; `Banco da produção esvaziado. API parada.`; API de volta com a conta inicial |
| 11.7 | | Cliente | Confirmar 27/12/2026 fora do horário de vendas e a reserva de 03/01/2027; pedir o CSV dos fechamentos (HU-011) | Portões P1 a P8 do roteiro da troca verdes |

* O `--job` do 11.3 sai de `gh run view <id> -R ramons02/bendito-delivary-api --json jobs --jq '.jobs[] | select(.name=="publicacao") | .databaseId'`; pelo navegador, é o botão de repetir só o job `publicacao`.
* Apague os arquivos do ensaio (11.6) da VPS e da sua máquina ao terminar.
* **Volta:** a produção ainda está vazia; cada subpasso se desfaz repetindo o job `publicacao` da última execução verde, com o `CONFERIR_API` certo. A homologação não muda: a cópia dela é só de leitura.

## 12. Noite de 27/12/2026: a troca (T065 e T066)

* **Onde:** seu computador, VPS, GitHub e o computador do balcão.
* **Comando:** seguir o [roteiro da troca](../producao/roteiro-da-troca.md), passos 1 a 11 da janela, com os portões verdes antes. Desde a conferência do portão P1 até o fim da janela, nenhuma promoção para a `main` da API nem do app.
* **Passo 8 da janela:** mesclar o PR #11 (atalhos do balcão) na `dev`:

  ```bash
  gh pr merge 11 -R ramons02/bendito-delivary-infra --merge
  ```

  Depois, no computador do balcão: copiar `balcao/caixa-bendito-fogao.bat` e `balcao/configurar-impressao.bat` da `dev` atualizada, retirar os favoritos da homologação, abrir `configurar-impressao.bat` e confirmar a impressora.
* **Esperado:** `Produção restaurada e conferida.`, o cliente entra com o usuário de sempre, o atalho abre a produção, o cupom sai como antes e `Cópia baixada: ...` no passo 10. Depois da janela, a seção "Depois da janela" do roteiro e os dados do registro (data, horas, tempo, resultado) entregues para o pedido de merge do registro.
* **Volta:** antes do passo 11 da janela, a "Volta" do roteiro da troca: não mesclar o PR #11 (ou devolver os `.bat` anteriores ao balcão) e `sudo /opt/bendito/bin/restaurar-producao.sh --esvaziar`. O cliente segue na homologação, sem perda. Depois do primeiro lançamento real não há volta.

## 13. Reserva: domingo 03/01/2027

* **Onde:** os mesmos do item 12.
* **Quando:** só se a janela de 27/12 for desfeita. Começar antes do horário de expiração do banco gratuito da homologação mostrado no painel do Render.
* **Comando:** o mesmo roteiro da troca, de novo com os portões; se o passo 6 já tinha sido feito em 27/12, gravar de novo as contas iniciais com `gravar-env.sh` antes, porque a API não sobe com o banco vazio sem elas.
* **Volta:** se a reserva falhar ou não puder começar a tempo, o banco da homologação fica inacessível: você decide se recupera o acesso no Render dentro dos 14 dias antes da exclusão; o CSV do cliente é o último recurso, só com os fechamentos.

## Depois da troca

* Cópias sob demanda e antes de cada mudança de infraestrutura na VPS (item 11.1), com a restauração de teste depois (item 11.2).
* Busca de segredos nos quatro repositórios e no registro dos fluxos (cenário 13).
* Daí em diante, toda promoção para a `main` publica sozinha, sempre a API primeiro (cenário 14).
