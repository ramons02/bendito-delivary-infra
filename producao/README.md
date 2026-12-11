# Produção do Bendito Fogão

Guia da produção (spec 025). A produção sai da `main`: a tela no Vercel e a API e o banco numa composição Docker própria na VPS Contabo, atrás do Caddy administrado pelo `Infra_vps`. Os roteiros desta pasta são rodados pelo responsável (ou, no caso do `publicar.sh`, pelo fluxo de publicação da API); nenhum deles mostra valor secreto, e nenhum valor secreto fica neste repositório.

## Arquitetura

| Parte | Onde | Endereço |
|---|---|---|
| Tela | Vercel, projeto `bendito-fogao`, publicado da `main` pelo fluxo do `bendito-delivary-app` | https://bendito-fogao.vercel.app |
| Repasse | `vercel.producao.json` do app: `/api/:path*` vai para o endereço interno da API | mesmo domínio da tela |
| Endereço interno da API | Caddy da VPS (bloco próprio, fora do domínio do FisioClinic), HTTPS com certificado próprio | https://91-90-80-167.sslip.io |
| API | Composição `bendito-prod`, serviço `bendito-api`, imagem `ghcr.io/ramons02/bendito-delivary-api@sha256:...` | só pela rede externa `sites_hospedados`, do Infra_vps, onde está o Caddy; o banco nunca entra nela |
| Banco | Composição `bendito-prod`, serviço `bendito-banco`, PostgreSQL 17, volume `bendito_prod_banco` | só pela rede `bendito_interna`, sem saída e sem porta |
| Cópia de segurança | Manual, sob demanda, cifrada com `age` e baixada para a máquina do responsável | sem serviço pago |

O navegador fala só com o domínio do Vercel; o cookie `bf_sessao` (`SameSite=Strict`) funciona sem mudança. `CORS_ORIGENS` da produção é só `https://bendito-fogao.vercel.app`. O endereço interno mostra o IP da VPS: se o IP mudar, trocam o `vercel.producao.json` do app, o bloco do Caddy, o `CONFERIR_API` do `conferencias.env` e os segredos `VPS_HOST` e `VPS_KNOWN_HOSTS` do environment `producao` da API.

## O que é de cada repositório

| Repositório | O que guarda |
|---|---|
| `Infra_vps` (esteira de lá) | O que é comum à VPS: Caddy, a pasta `/opt/caddy-sites` que ele importa e o roteiro `recarregar-caddy.sh` (!156), a rede genérica `sites_hospedados` com o Caddy nela (decisão D4), firewall, usuário `deploy` e o SSH alcançável pelos executores do GitHub Actions |
| `bendito-delivary-infra` (este) | Tudo o que é só do Bendito Fogão na VPS, nesta pasta, copiado para `/opt/bendito/` pelo `instalar.sh` |
| `bendito-delivary-api` | O fluxo `publicar-producao.yml`, que testa, publica a imagem no `ghcr.io` e chama o `publicar.sh` |
| `bendito-delivary-app` | O fluxo `publicar-producao.yml` da tela e o `scripts/publicar-tela.js` de reserva |

O site do endereço interno no Caddy é o `vps/caddy/bendito.caddy`, gravado em `/opt/caddy-sites/` pelo `vps/caddy.sh`, que recarrega pelo roteiro do Infra_vps. Ele traz os próprios cabeçalhos de segurança, sem depender de trecho do Caddyfile comum.

A linha da chave da publicação no `authorized_keys` do `deploy` tem esta forma e sai do `vps/linha-authorized-keys.sh`, no computador do responsável (nenhuma chave fica neste repositório, que é público):

```
command="/opt/bendito/bin/publicar.sh",restrict ssh-ed25519 AAAA... bendito-publicacao
```

A conta `deploy` precisa usar o Docker da VPS, como já usa para o FisioClinic.

## Pastas na VPS

| Caminho | Conteúdo | Dono e permissão |
|---|---|---|
| `/opt/bendito/prod/compose.yaml` | Composição `bendito-prod` | `root`, `644` |
| `/opt/bendito/prod/producao.env.example` | Modelo do `.env`, sem segredo, lido pelo `gravar-env.sh` | `root`, `644` |
| `/opt/bendito/prod/.env` | Variáveis da API e do banco, com os segredos | `deploy`, `600` |
| `/opt/bendito/prod/conferencias.env` | `CONFERIR_API` e `CONFERIR_OUTRO_SISTEMA`, sem segredo | `root`, `644` |
| `/opt/bendito/prod/imagem.env` | `IMAGEM_ATUAL` e `IMAGEM_ANTERIOR`, por resumo | `deploy`, `644` |
| `/opt/bendito/prod/.trava` | Trava do `publicar.sh` | `deploy`, `644` |
| `/opt/bendito/bin/` | Roteiros e `conferir-contagens.sql` | `root`, `755` |
| `/opt/bendito/copia/chave-publica.age.txt` | Chave pública `age` da produção, entregue por `instalar.sh --chave-publica` (fora do repositório) | `root`, `644` |
| `/opt/bendito/copias-locais/` | As 3 cópias locais mais recentes de antes da publicação, sem cifra | `deploy`, `700` na pasta e `600` nos arquivos |

Toda chamada à composição usa a mesma forma: `docker compose -p bendito-prod --env-file /opt/bendito/prod/imagem.env -f /opt/bendito/prod/compose.yaml`. Assim `IMAGEM_ATUAL` vem do `imagem.env` e o `.env` com os segredos entra só nos contêineres. A função `compor` do `comum.sh` faz isso nos roteiros.

## Montagem

Pela ordem, depois da esteira do `Infra_vps` (pasta `/opt/caddy-sites`, rede `sites_hospedados` e Caddy recriado nela; detalhes no item 2 de [`vps/README.md`](../vps/README.md)):

1. Promover a `dev` para a `main` deste repositório e baixar a `main` na VPS, levando junto a chave pública `age`, gerada no computador do responsável com `age-keygen -y ~/bendito-copia.key > /tmp/chave-publica.age.txt` (item 3 de [`vps/README.md`](../vps/README.md)).
2. `sudo producao/instalar.sh --chave-publica <arquivo>`: copia tudo para `/opt/bendito/`, com os donos e as permissões acima. Cria `conferencias.env` e `imagem.env` só se não existirem; nunca sobrescreve `.env`, `conferencias.env` nem `imagem.env`, e nunca apaga as cópias locais. Mostra `Instalado. Arquivos preservados: <lista>.`. Recusa, sem instalar nada, uma chave que não seja uma única linha começando com `age1`; sem a opção, mantém a chave que já está na VPS ou, se não houver, avisa. Pode ser rodado de novo a cada mudança desta pasta.
3. Conferir `/opt/bendito/prod/conferencias.env`: `CONFERIR_API` e a lista de endereços do outro sistema.
4. `sudo /opt/bendito/bin/gravar-env.sh`: pede sem eco a senha do banco (duas vezes) e o resumo BCrypt da senha da conta inicial, recusa resumo fora do formato (`O resumo precisa ser BCrypt, com 60 caracteres.`) e grava o `.env` com `600`, mostrando só os nomes. Os valores ficam no cofre do responsável, na pasta do Bendito Fogão, diferentes dos da homologação.
5. Subir só o banco: `sudo docker compose -p bendito-prod --env-file /opt/bendito/prod/imagem.env -f /opt/bendito/prod/compose.yaml up -d bendito-banco`. A VPS fica pronta para a primeira publicação.

## Publicação

A cada envio para a `main`, a produção se publica sozinha, sem passo manual. A ordem da promoção é obrigatória: **primeiro a API, e só com o fluxo dela verde, o app**.

1. **API**: o fluxo `publicar-producao.yml` do `bendito-delivary-api` roda os testes, publica a imagem no `ghcr.io` e, no environment `producao`, entra por SSH na conta `deploy` com a chave exclusiva da publicação e pede `publicar <imagem>@sha256:<resumo>`.
2. **App**: o fluxo `publicar-producao.yml` do `bendito-delivary-app` roda os testes, confere que `CONFERIR_API` responde `200` e publica a tela no `bendito-fogao` com `vercel.producao.json`.

O `publicar.sh` confere o outro sistema, baixa a imagem, faz a cópia local de antes da publicação, troca a imagem (o Flyway da imagem nova aplica as migrations que faltam sobre os dados existentes; o banco não é recriado nem esvaziado), confere `CONFERIR_API` a cada 5 segundos por até 120 e volta sozinho à imagem anterior se algo falhar. Duas publicações não correm juntas. O que cada código deixa na VPS:

| Código | Mensagem | Estado da produção |
|---|---|---|
| `0` | `Publicado: <resumo> (commit <commit>).` | Versão nova no ar |
| `1` | `A imagem não baixou. Nada foi trocado.` (ou outro erro de execução) | Versão anterior, nada trocado |
| `2` | `Informe a imagem pelo resumo sha256.` | Nada feito |
| `3` | `O outro sistema não respondeu. Nada foi feito.` | Nada feito |
| `4` | `A versão nova não respondeu. A anterior voltou.` | Versão anterior no ar; migrations novas, se houver, continuam aplicadas. Na primeira publicação, sem anterior, a API fica parada |
| `4` | `A versão nova não respondeu. Não há versão anterior: a API ficou parada.` | Sem versão anterior para voltar (primeira publicação, ou a mesma imagem repetida sem anterior): a API fica parada até a próxima publicação verde |
| `5` | `O outro sistema parou de responder. A anterior voltou.` | Versão anterior no ar |
| `6` | `A cópia antes da publicação falhou. Nada foi trocado.` | Versão anterior, nada trocado |

Qualquer código diferente de `0` deixa o fluxo vermelho. A volta troca só a imagem: desfazer dados de uma migration já aplicada só pela restauração da cópia local de antes da publicação, por decisão do responsável.

Na primeira publicação o pacote `ghcr.io/ramons02/bendito-delivary-api` nasce privado e a VPS não o baixa (código 1): deixe o pacote público e repita o job `publicacao`.

**Publicação manual de reserva da tela**: no app, `node scripts/publicar-tela.js producao` publica a produção da `main` com a árvore limpa, e `node scripts/publicar-tela.js homologacao` publica a homologação da `dev`, como hoje.

## Cópias

| Tipo | Como | Onde fica |
|---|---|---|
| Cópia de segurança | `BENDITO_VPS_SSH=<conta>@<endereço> producao/baixar-copia.sh <pasta>`, na máquina do responsável, quando ele ou o cliente pedir, logo depois da troca e antes de cada mudança de infraestrutura na VPS | Na pasta escolhida, fora da VPS: `bendito-prod-AAAAMMDD-HHMMSS.dump.age` e `.conferencia.age`, com `600` |
| Cópia local de antes da publicação | Feita sozinha pelo `publicar.sh` (`copia-seguranca.sh --local`) | `/opt/bendito/copias-locais/`, as 3 mais recentes; é ponto de volta, não cópia de segurança |
| CSV do cliente | O cliente baixa o CSV do histórico (HU-011) todo mês e antes da troca | Com o cliente |

O `baixar-copia.sh` pede sem eco a senha do sudo na VPS (Enter vazio se o sudo não pedir senha), chama `sudo -u deploy /opt/bendito/bin/copia-seguranca.sh` por SSH e guarda os dois arquivos. Na VPS, o `copia-seguranca.sh` gera a cópia e a conferência numa pasta temporária em `/dev/shm`, já cifradas com a chave pública, manda um `tar` pela saída padrão e apaga a pasta: nada sem cifra toca o disco e nada da cópia fica na VPS. O diário do sistema mostra `Cópia feita: <nome> (<bytes> bytes).` ou `Cópia falhou: <etapa>.` (`journalctl -t bendito-prod`). A chave privada `age` fica só no cofre do responsável.

Mensagens do `baixar-copia.sh`: `Cópia baixada: <nome> (<bytes> bytes).`; `A cópia não chegou inteira. Nada foi guardado.` (código 1); `A pasta já tem essa cópia. Use outra pasta.` (código 2).

## Restauração de teste

Feita uma vez antes da troca de 27/12/2026 e de novo depois de cada mudança de infraestrutura na VPS, na máquina do responsável, com Docker:

```
producao/restaurar-teste.sh <pasta>/bendito-prod-<data>.dump.age <pasta>/bendito-prod-<data>.conferencia.age
```

Pede a chave privada `age` sem eco, sobe um PostgreSQL 17 descartável (`bendito-restauro-teste`) numa rede própria sem saída, restaura, roda `conferir-contagens.sql` e compara com a conferência que veio junto da cópia: `Restauração conferida: igual.` (código 0) ou `Restauração diferente da origem.` com o `diff` (código 4), e o tempo total. Remove o contêiner, a chave e os arquivos decifrados em qualquer saída. No ensaio da troca, na VPS, o modo `--arquivo-local <homologacao.dump> <homologacao-conferencia.txt>` faz o mesmo sem cifra e sem chave.

## Conferência

`conferir-contagens.sql` é só de leitura e escreve, em texto, a quantidade de linhas de sete tabelas, a última migration, o último lançamento e, por dia, lançamentos, vendas, despesas, sangrias e estornados pelas regras do Artigo VIII. Dois bancos são iguais quando o `diff` das duas saídas não mostra diferença nenhuma.

## Troca de domingo

A troca da homologação para a produção, com os portões, a janela, a volta e o registro, está no [roteiro da troca](roteiro-da-troca.md). Desde 11/12/2026 (decisão do responsável), a produção começa do zero e a troca leva da homologação só o cardápio, pelo `levar-cardapio.sh`, rodado na máquina do responsável:

```bash
producao/levar-cardapio.sh
```

Ele pede o usuário e a senha (a senha sem eco) da homologação e da produção, lê os itens pela API das duas, cria na produção o que falta, ajusta o preço e acerta a situação (ativo ou inativo), confere e encerra as duas sessões. Pode ser rodado de novo: grava só as diferenças. Não apaga nem inativa item que exista só na produção. Na homologação, a única escrita é a sessão do login. Endereços: `BENDITO_HOMOLOGACAO` e `BENDITO_PRODUCAO` (padrão, as duas telas).

| Código | Saída |
|---|---|
| `0` | `Cardápio conferido: N itens iguais.` |
| `1` | Falha de rede ou resposta inesperada, com a etapa (o que já foi gravado fica) |
| `2` | `Uso: levar-cardapio.sh` |
| `3` | `A entrada na homologação foi recusada.` ou `A entrada na produção foi recusada.` (nada gravado) |
| `4` | `O cardápio ficou diferente:` e as linhas que diferem |

`copiar-homologacao.sh` e `restaurar-producao.sh` saíram da troca e ficam guardados, com os testes. O `restaurar-producao.sh --esvaziar` continua sendo a forma de esvaziar a produção por decisão do responsável; com o banco vazio, a API só sobe com as contas iniciais no `.env` (`gravar-env.sh`).

## Testes

`producao/testes/rodar-testes.sh` roda todos os testes dos roteiros, desta pasta e de [`vps/`](../vps/README.md), com comandos falsos (`producao/testes/apoio/falsos.sh`) e, no `testar-conferencia.sh`, um PostgreSQL 17 de verdade em contêiner. A esteira `.github/workflows/testes-infra.yml` roda o `shellcheck` e os testes em todo pedido de merge para a `dev` e a `main`. Para rodar o teste da conferência com outra imagem local, use `BENDITO_TESTE_IMAGEM_POSTGRES`.
