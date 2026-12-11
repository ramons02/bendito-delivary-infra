# Estado do roteiro da VPS

Marque a data na coluna "Feito em" ao terminar cada item do [roteiro](README.md). Sem valor secreto nesta tabela: só datas e observações curtas.

| Item | O quê | Onde | Tarefas | Feito em |
|---|---|---|---|---|
| 1 | Chaves `age` e de publicação geradas; privadas no cofre | Seu computador | T048, T051 | 11/12/2026. A privada de publicação existe só no segredo do GitHub (não há cópia: se precisar, gerar par novo, item 6). A privada `age` está em `~/bendito-copia.key` no computador do Ramon e vai para o cofre |
| 2 | Dependência externa (!156 do Infra_vps): `/opt/caddy-sites` criada, rede `sites_hospedados` criada, Caddy recriado numa janela calma, `recarregar-caddy.sh --so-conferir` verde | Repositório da VPS e VPS | T049 | 11/12/2026 (!157 do Infra_vps mesclado; Caddy em `sites_hospedados`, pasta `rw=false`) |
| 3 | Promover a infra (dev para main) e levar a main para a VPS, com a chave pública `age` e a linha do `authorized_keys` geradas no seu computador | GitHub e seu computador | T056 | 11/12/2026 (PR #17) |
| 4 | Linha de base, `rede.sh` (só confere a `sites_hospedados`), `caddy.sh` e certificado (`provas.sh --de-fora`) | VPS e seu computador | T049 | 11/12/2026 (certificado Let's Encrypt até 11/03/2027) |
| 5 | `instalar.sh --chave-publica`, `conferencias.env`, `gravar-env.sh`, banco no ar, donos conferidos | VPS | T057 | 11/12/2026 (banco limpo, porta 5432 fechada) |
| 6 | Linha gerada pelo `linha-authorized-keys.sh` no `deploy`, `known_hosts`, provas; `shred` depois do 7.2 | VPS e seu computador | T049, T054 | 11/12/2026 (chave sem senha; só `publicar`, código 2 no resto; `known_hosts` conferido) |
| 7 | Environment `producao` na API e no app; segredos da VPS e do Vercel | GitHub e Vercel | T050, T053, T054, T055 | 11/12/2026 (os 6 segredos cadastrados) |
| 8 | Promover a API; pacote público na primeira vez; `/api/v1/marca` com 200 | GitHub | T058 | 11/12/2026 (PR #55; o pacote já estava público) |
| 9 | Promover o app; tela em https://bendito-fogao.vercel.app | GitHub e Vercel | T059 | 11/12/2026 (PR #40; login do `admin` conferido pelo Ramon) |
| 10 | `provas.sh --na-vps` e `--de-fora`, cenários 2, 3, 4 e 6 | VPS e seu computador | T060 | |
| 11 | Cópia, restauração de teste, volta provocada, ensaio (`levar-cardapio.sh`), data confirmada | Seu computador, VPS, GitHub e cliente | T061 a T064 | Cópia e restauração de teste: 11/12/2026, `Restauração conferida: igual.` Volta automática provada em 11/12/2026 (versão `ce4825` com a `804dec` de anterior). Falta o ensaio com o `levar-cardapio.sh` |
| 12 | Janela de 27/12/2026: cardápio pelo `levar-cardapio.sh`, contas do cliente pela tela Contas, atalhos do balcão | Todos | T065, T066 | |
| 13 | Reserva de 03/01/2027, só se a janela for desfeita | Todos | T065 | |

## Situação em 11/12/2026

A produção está no ar, com o banco limpo, e só a conta `admin` (senha nova, no cofre do Ramon). O cliente continua na homologação até a troca. Nada novo é publicado na produção até lá sem combinar, porque toda promoção para a `main` publica sozinha.

O PR #11 (atalhos do balcão com `bendito-fogao.vercel.app`) **já foi mesclado na `main`** antes da hora. Os `.bat` do repositório já apontam para a produção: **não copiar para o computador do balcão antes do passo 8 da troca**. O portão P7 do roteiro passa a ser só "conferir os dois `.bat`".

**Revisão de 11/12/2026 (decisão do responsável):** a produção começa do zero e a troca leva da homologação só o cardápio, pelo `producao/levar-cardapio.sh`, que usa a API dos dois ambientes com a sua conta. Contas, pedidos, vendas e dias não vão; o histórico fica no CSV do cliente. O banco da homologação não precisa de acesso externo.

Falta, antes de 27/12: o ensaio (cenário 10 do guia rápido: rodar `producao/levar-cardapio.sh`, que já deixa o cardápio na produção), o CSV do cliente com o caixa fechado (P8) e a lista de contas do cliente (P9). Na janela, seguir o [roteiro da troca](../producao/roteiro-da-troca.md).

## Fazer a troca de outro computador

O que precisa estar no computador novo, antes do domingo:

1. **Acesso à VPS como `master`**: a chave SSH do computador novo autorizada no `master` (`ssh master@91.90.80.167` entra), ou a chave do computador antigo copiada para ele. A senha do `sudo` do `master` à mão.
2. **Os repositórios**: `git clone https://github.com/ramons02/bendito-delivary-infra.git` e `gh auth login` (para mesclar o PR dos atalhos e ver os fluxos).
3. **Programas**: `curl` e `python3` (para o `levar-cardapio.sh`), `age` e `docker` (cópia e restauração de teste), `ssh`, `scp`.
4. **A chave privada `age`**: tirada do cofre e gravada como `~/bendito-copia.key` com `chmod 600`. Sem ela não se abre nenhuma cópia de segurança. Os roteiros a leem por pipe, sem colar: `grep '^AGE-SECRET-KEY-' ~/bendito-copia.key | producao/restaurar-teste.sh <cópia.dump.age> <cópia.conferencia.age>`.
5. **O usuário e a senha** da sua conta na homologação e na produção, pedidos pelo `levar-cardapio.sh` (a senha sem eco). O endereço do banco da homologação não é mais necessário.

Conferência rápida do computador novo, sem gravar nada:

```bash
ssh master@91.90.80.167 'echo ok'
age --version && docker info >/dev/null && echo docker ok
python3 --version && curl --version | head -n 1
curl -s -o /dev/null -w "%{http_code}\n" https://bendito-fogao.vercel.app/api/v1/marca   # 200
```

A chave privada de publicação não é necessária: ela vive só no GitHub e é usada pelo fluxo de publicação.
