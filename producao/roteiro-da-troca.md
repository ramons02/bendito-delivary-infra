# Roteiro da troca de domingo

Troca da homologação para a produção, feita pelo responsável no domingo 27/12/2026, com reserva no domingo 03/01/2027 (spec 025, contrato da troca). Os roteiros citados estão em `producao/` e descritos no [guia da produção](README.md).

Até a troca, a homologação continua sendo o ambiente do cliente, com os dados reais dele; nenhum teste grava nela. Os dados do cliente vão para a produção copiados da homologação, pelos passos abaixo.

## Antes da janela (portões)

Todos verdes, senão a data é remarcada.

| Portão | Como se confere |
|---|---|
| P1. Mesma versão nos dois lados | No Git da API, a `main` foi promovida da `dev` que está publicada na homologação, sem migration nova na `dev` depois disso, e o commit mostrado pelo `publicar.sh` no registro do fluxo de publicação da API é o dessa `main`. Desde a conferência deste portão até o fim da janela, nenhuma promoção para a `main` da API nem do app, porque cada promoção publica a produção sozinha |
| P2. Produção no ar | Guia rápido da spec 025, cenários 1 a 4 |
| P3. Convivência e publicação automática | Guia rápido, cenários 5, 6 e 15 |
| P4. Cópia e restauração | Guia rápido, cenários 7 a 9: uma cópia feita por `baixar-copia.sh` e restaurada com `restaurar-teste.sh`, antes da troca |
| P5. Ensaio feito | Guia rápido, cenário 10, com o tempo medido |
| P6. Data confirmada | Domingo 27/12/2026 confirmado com o cliente, fora do horário de vendas, com a reserva no domingo 03/01/2027. A reserva é o dia em que o banco gratuito da homologação expira: pela regra do Render, o banco expirado fica inacessível e só é apagado 14 dias depois, então a janela de reserva precisa começar antes do horário de expiração mostrado no painel do Render |
| P7. Atalhos prontos | Pedido de merge dos `.bat` com o endereço da produção aberto e conferido, ainda sem mesclar |
| P8. Cópia própria do cliente | O cliente baixou da homologação o CSV dos fechamentos (HU-011) e o guardou; o download só lê, não grava nada |

## Na janela

| Passo | Ação | Resultado esperado |
|---|---|---|
| 1. Congelar | Avisar o cliente que o sistema para; anotar a hora do congelamento | Ninguém usa a homologação |
| 2. Conferir o outro sistema | Abrir os endereços de `CONFERIR_OUTRO_SISTEMA` (`/opt/bendito/prod/conferencias.env`) | Respondem |
| 3. Cópia só de leitura | `producao/copiar-homologacao.sh <pasta>` na máquina do responsável, colando o endereço externo do banco da homologação quando pedido | `homologacao.dump` e `homologacao-conferencia.txt`; anotar a hora da cópia |
| 4. Levar a cópia | Copiar os dois arquivos para a VPS, numa pasta de administrador com `600` (por exemplo `scp` para a pasta da conta de administrador) | Arquivos na VPS |
| 5. Restaurar | `sudo /opt/bendito/bin/restaurar-producao.sh <homologacao.dump> <homologacao-conferencia.txt>` | `Produção restaurada e conferida.` |
| 6. Retirar as contas iniciais | `sudo /opt/bendito/bin/gravar-env.sh --remover-contas-iniciais`, sem reiniciar a API: com contas no banco as variáveis já são ignoradas (spec 024) | `Contas iniciais retiradas do .env.` |
| 7. Entrada do cliente | O cliente entra em `https://bendito-fogao.vercel.app` com o usuário e a senha de sempre | Sessão aberta, vendas do dia com os lançamentos de antes |
| 8. Atalhos | Mesclar o pedido dos `.bat`, copiar os dois para o balcão, retirar os favoritos da homologação, abrir `configurar-impressao.bat` e confirmar a impressora | O atalho abre a produção |
| 9. Impressão | Reimprimir um pedido já existente (spec 016) | Cupom impresso como antes, nada gravado |
| 10. Cópia da produção | `BENDITO_VPS_SSH=<conta>@<endereço> producao/baixar-copia.sh <pasta>` na máquina do responsável | `Cópia baixada: ...` |
| 11. Liberar | Avisar o cliente que pode usar a produção | Primeiro lançamento real: ponto sem volta |

## Volta (antes do passo 11)

Se o passo 5, 7, 8 ou 9 falhar:

1. Não mesclar o pedido dos `.bat`; se já mesclado, copiar de volta a versão anterior para o balcão, que abre a homologação.
2. `sudo /opt/bendito/bin/restaurar-producao.sh --esvaziar`. A API fica parada até a data de reserva; antes dela, se o passo 6 já tiver sido feito, gravar de novo as contas iniciais com `gravar-env.sh`, porque a API não sobe com o banco vazio sem elas (spec 024).
3. Avisar o cliente que segue na homologação, sem perda de dados: nada foi gravado nela.
4. Registrar o motivo e confirmar a reserva de 03/01/2027, que precisa começar antes da expiração do banco da homologação. Se a reserva também falhar ou não puder começar a tempo, o banco da homologação fica inacessível: o responsável decide se recupera o acesso no Render dentro dos 14 dias antes da exclusão, e o CSV do cliente é o último recurso, só com os fechamentos.

## Ponto sem volta

Depois do primeiro lançamento real na produção, não há volta para a homologação: correções seguem na produção, e desfazer dados só pela restauração de uma cópia, por decisão do responsável.

## Depois da janela

1. Fim do primeiro dia de uso: `producao/copiar-homologacao.sh --so-conferencia <pasta nova>` e comparar com `diff` a conferência nova com a `homologacao-conferencia.txt` de domingo: sem diferença, a homologação não mudou depois da cópia.
2. Apagar `homologacao.dump` e `homologacao-conferencia.txt` da VPS e da máquina do responsável.
3. Sete dias de produção estável: decidir o destino da homologação (A confirmar: apagar os dados reais e voltar a ser ambiente de teste).

## Registro da janela

Preenchido depois da janela com os dados entregues pelo responsável, sem nenhum dado do cliente.

| Campo | Valor |
|---|---|
| Data | (a preencher) |
| Hora do congelamento | (a preencher) |
| Hora da cópia | (a preencher) |
| Tempo total | (a preencher) |
| Resultado (`aceita` ou `desfeita`) | (a preencher) |
| Motivo, se desfeita | (a preencher) |
| Data de reserva, se desfeita | (a preencher) |
