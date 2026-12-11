# Roteiro da troca de domingo

Feito pelo responsável, no domingo 27/12/2026, com reserva no domingo 03/01/2027. Os roteiros citados estão em `producao/` e descritos no [guia da produção](README.md).

Revisão de 11/12/2026, por decisão do responsável: a produção começa do zero e leva da homologação só o cardápio (nome, preço e situação de cada item), pelo `levar-cardapio.sh`, que usa a API dos dois ambientes com a conta do responsável. Contas, marca, pedidos, vendas e dias não vão; o histórico antigo fica no CSV do cliente. A cópia completa da homologação e a restauração na produção saíram da troca.

Até a troca, a homologação continua sendo o ambiente do cliente; nenhum teste grava nela. O roteiro só lê a homologação: a única escrita nela é a sessão do login do responsável, encerrada no fim.

## `levar-cardapio.sh`

Roda na máquina do responsável, com `bash`, `curl` e `python3`:

```bash
producao/levar-cardapio.sh
```

* Pede o usuário e, sem eco, a senha da homologação e os da produção. A senha nunca aparece na saída nem na linha de comando.
* Endereços padrão: `https://bendito-fogao-homolog.vercel.app` e `https://bendito-fogao.vercel.app`, sobrescrevíveis por `BENDITO_HOMOLOGACAO` e `BENDITO_PRODUCAO`.
* Lê os itens dos dois (`GET /api/v1/itens-cardapio?inativos=true`), compara pelo nome sem diferenciar maiúsculas de minúsculas e, na produção, cria o que falta, ajusta o preço e acerta a situação. Não apaga nem inativa item que exista só na produção.
* Lê de novo os dois e confere. Encerra as duas sessões e apaga a pasta temporária em qualquer saída.

| Código | Saída | Situação |
|---|---|---|
| `0` | `Cardápio conferido: N itens iguais.` | Produção com o cardápio da homologação |
| `1` | erro de rede ou resposta inesperada, com a etapa | O que já foi gravado fica; rodar de novo grava só o que falta |
| `2` | `Uso: levar-cardapio.sh` | Nada feito |
| `3` | `A entrada na homologação foi recusada.` ou `A entrada na produção foi recusada.` | Nada gravado |
| `4` | `O cardápio ficou diferente:` e as linhas que diferem | Conferir pela tela e rodar de novo |

## Antes da janela (portões)

Todos verdes, senão a data é remarcada :

| Portão | Como se confere |
|---|---|
| P1. Versões publicadas | A API e a tela da `main` publicadas e conferidas. Desde a conferência deste portão até o fim da janela, nenhuma promoção para a `main` da API nem do app, porque cada promoção publica a produção sozinha |
| P2. Produção no ar | Guia rápido, cenários 1 a 4 |
| P3. Convivência e publicação automática | Guia rápido, cenários 5, 6 e 15 |
| P4. Cópia e restauração | Guia rápido, cenários 7 a 9: uma cópia feita por `baixar-copia.sh` e restaurada com `restaurar-teste.sh`, antes da troca |
| P5. Ensaio feito | Guia rápido, cenário 10: `levar-cardapio.sh` com `Cardápio conferido`, com o tempo medido |
| P6. Data confirmada | Domingo 27/12/2026 confirmado com o cliente, fora do horário de vendas, com a reserva no domingo 03/01/2027, antes do horário de expiração do banco da homologação mostrado no painel do Render |
| P7. Atalhos prontos | Os dois `.bat` com o endereço da produção conferidos, ainda sem copiar para o balcão |
| P8. Cópia própria do cliente | O cliente fechou o caixa do dia na homologação e baixou o CSV dos fechamentos (HU-011) |
| P9. Contas do cliente | Lista das pessoas do cliente que usam o sistema, com o usuário de cada uma, combinada com o cliente |

## Na janela

| Passo | Ação | Resultado esperado |
|---|---|---|
| 1. Congelar | Avisar o cliente que o sistema para; anotar a hora | Ninguém usa a homologação |
| 2. Conferir o outro sistema | Abrir os endereços de `CONFERIR_OUTRO_SISTEMA` | Respondem |
| 3. Levar o cardápio | `producao/levar-cardapio.sh` na máquina do responsável, no clone do `bendito-delivary-infra` | `Cardápio conferido: N itens iguais.` |
| 4. Contas e marca | Na produção, tela Contas: criar uma conta para cada pessoa da lista do P9, com senha provisória. Se a marca da homologação foi trocada (logo, contatos ou cor), repetir pela tela de configuração | Contas ativas na lista; marca igual à da homologação |
| 5. Entrada do cliente | O cliente entra em `https://bendito-fogao.vercel.app` com a conta dele e troca a senha em Minha conta | Sessão aberta, cardápio igual ao da homologação |
| 6. Atalhos | Copiar os dois `.bat` para o balcão, retirar os favoritos da homologação, abrir `configurar-impressao.bat` e confirmar a impressora | O atalho abre a produção |
| 7. Cópia da produção | `BENDITO_VPS_SSH=<conta>@<endereço> producao/baixar-copia.sh <pasta>` na máquina do responsável  | `Cópia baixada:...` |
| 8. Liberar | Avisar o cliente que pode usar a produção; o primeiro pedido do dia confere a impressão  | Primeiro lançamento real: ponto sem volta |

## Volta (antes do passo 8)

Se o passo 3, 5 ou 6 falhar :

1. Se os `.bat` novos já foram copiados, copiar de volta para o balcão a versão anterior, que abre a homologação.
2. Avisar o cliente que segue na homologação, sem perda de dados: nada foi gravado nela além da sessão do responsável.
3. Corrigir e rodar o `levar-cardapio.sh` de novo, que grava só o que falta, ou marcar a reserva de 03/01/2027, antes da expiração do banco da homologação. Se a homologação expirar antes, vale o cardápio que o ensaio já levou, e o cliente completa pela tela.

Depois do primeiro lançamento real na produção, não há volta para a homologação: correções seguem na produção, e desfazer dados só pela restauração de uma cópia, por decisão do responsável.

## Depois da janela

1. Fim do primeiro dia de uso: o responsável abre a homologação pela tela e confere que não há lançamento feito depois da troca.
2. Sete dias de produção estável: decidir o destino da homologação (A confirmar: apagar os dados reais e voltar a ser ambiente de teste). O banco gratuito dela expira em 03/01/2027.

## Registro da janela

Preenchido depois da janela com os dados entregues pelo responsável, sem nenhum dado do cliente.

| Campo | Valor |
|---|---|
| Data | (a preencher) |
| Hora do congelamento | (a preencher) |
| Hora do roteiro do cardápio | (a preencher) |
| Itens conferidos | (a preencher) |
| Tempo total | (a preencher) |
| Resultado (`aceita` ou `desfeita`) | (a preencher) |
| Motivo, se desfeita | (a preencher) |
| Data de reserva, se desfeita | (a preencher) |
