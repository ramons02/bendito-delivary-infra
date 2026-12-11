# Estado do roteiro da VPS

Marque a data na coluna "Feito em" ao terminar cada item do [roteiro](README.md). Sem valor secreto nesta tabela: só datas e observações curtas.

| Item | O quê | Onde | Tarefas | Feito em |
|---|---|---|---|---|
| 1 | Chaves `age` e de publicação geradas; privadas no cofre | Seu computador | T048, T051 | Geradas; falta conferir o cofre |
| 2 | Dependência externa (!156 do Infra_vps): `/opt/caddy-sites` criada, rede `sites_hospedados` criada, Caddy recriado numa janela calma, `recarregar-caddy.sh --so-conferir` verde | Repositório da VPS e VPS | T049 | |
| 3 | Promover a infra (dev para main) e levar a main para a VPS, com a chave pública `age` e a linha do `authorized_keys` geradas no seu computador | GitHub e seu computador | T056 | |
| 4 | Linha de base, `rede.sh` (só confere a `sites_hospedados`), `caddy.sh` e certificado (`provas.sh --de-fora`) | VPS e seu computador | T049 | |
| 5 | `instalar.sh --chave-publica`, `conferencias.env`, `gravar-env.sh`, banco no ar, donos conferidos | VPS | T057 | |
| 6 | Linha gerada pelo `linha-authorized-keys.sh` no `deploy`, `known_hosts`, provas; `shred` depois do 7.2 | VPS e seu computador | T049, T054 | |
| 7 | Environment `producao` na API e no app; segredos da VPS e do Vercel | GitHub e Vercel | T050, T053, T054, T055 | |
| 8 | Promover a API; pacote público na primeira vez; `/api/v1/marca` com 200 | GitHub | T058 | |
| 9 | Promover o app; tela em https://bendito-fogao.vercel.app | GitHub e Vercel | T059 | |
| 10 | `provas.sh --na-vps` e `--de-fora`, cenários 2, 3, 4 e 6 | VPS e seu computador | T060 | |
| 11 | Cópia, restauração de teste, volta provocada, ensaio, data confirmada | Seu computador, VPS, GitHub e cliente | T061 a T064 | |
| 12 | Janela de 27/12/2026, com o PR #11 no passo 8 e os atalhos do balcão | Todos | T065, T066 | |
| 13 | Reserva de 03/01/2027, só se a janela for desfeita | Todos | T065 | |
