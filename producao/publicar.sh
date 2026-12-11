#!/usr/bin/env bash
# Publica uma imagem da API na produção (spec 025, contrato da VPS). Chamado pelo job "publicacao" do fluxo
# publicar-producao.yml da API, pela chave exclusiva da conta deploy, cuja linha no authorized_keys é:
#   command="/opt/bendito/bin/publicar.sh",restrict ssh-ed25519 AAAA... bendito-publicacao
# O pedido chega por SSH_ORIGINAL_COMMAND e só pode ser "publicar <imagem>". Pode ser rodado também como deploy:
#   publicar.sh ghcr.io/ramons02/bendito-delivary-api@sha256:<64 hex>
#
# Códigos: 0 publicado; 1 falha de execução, nada trocado; 2 pedido inválido; 3 outro sistema fora antes, nada feito;
# 4 a versão nova não respondeu e a anterior voltou; 5 o outro sistema parou e a anterior voltou; 6 a cópia antes da
# publicação falhou, nada trocado.
#
# Depois de uma publicação bem-sucedida, remove só as imagens do repositório ghcr.io/ramons02/bendito-delivary-api que
# não sejam a IMAGEM_ATUAL nem a IMAGEM_ANTERIOR. Nunca limpa imagens de outros sistemas (Constituição do Infra_vps
# v3.8, seção 1.1) e uma falha nessa limpeza não muda o código de saída.
#
# Variáveis para os testes: as do comum.sh e BENDITO_COPIA_SEGURANCA (o roteiro da cópia local).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/comum.sh
. "$AQUI/comum.sh"
COPIA_SEGURANCA=${BENDITO_COPIA_SEGURANCA:-$AQUI/copia-seguranca.sh}
IMAGEM_ENV="$PROD/imagem.env"
REPOSITORIO=ghcr.io/ramons02/bendito-delivary-api
FORMATO='^ghcr\.io/ramons02/bendito-delivary-api@sha256:[0-9a-f]{64}$'

recusar() {
  echo "Informe a imagem pelo resumo sha256." >&2
  exit 2
}

# 1. O pedido: argumento ou SSH_ORIGINAL_COMMAND ("publicar <imagem>").
if [ "$#" -gt 1 ]; then
  recusar
elif [ "$#" -eq 1 ]; then
  imagem=$1
elif [ -n "${SSH_ORIGINAL_COMMAND:-}" ]; then
  if [[ "$SSH_ORIGINAL_COMMAND" =~ ^publicar\ ([^[:space:]]+)$ ]]; then
    imagem=${BASH_REMATCH[1]}
  else
    recusar
  fi
else
  recusar
fi
[[ "$imagem" =~ $FORMATO ]] || recusar
resumo=${imagem#*@}

carregar_conferencias
if [ ! -f "$IMAGEM_ENV" ]; then
  echo "Falta $IMAGEM_ENV. Rode o instalar.sh." >&2
  exit 2
fi

# Duas publicações não correm juntas: a segunda espera a primeira.
exec 9>>"$PROD/.trava"
flock 9

# 2. O outro sistema responde antes de qualquer mudança.
if ! outro_sistema_responde; then
  echo "O outro sistema não respondeu. Nada foi feito." >&2
  exit 3
fi

# 3. Baixa a imagem e lê o commit do rótulo.
if ! docker pull --quiet "$imagem" > /dev/null; then
  echo "A imagem não baixou. Nada foi trocado." >&2
  exit 1
fi
commit=$(docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$imagem" 2>/dev/null || true)
[ -n "$commit" ] || commit=desconhecido

# 4. Cópia local de antes da publicação.
if ! "$COPIA_SEGURANCA" --local; then
  echo "A cópia antes da publicação falhou. Nada foi trocado." >&2
  exit 6
fi

# 5. Troca a imagem e sobe a API. O Flyway da imagem nova aplica as migrations que faltam sobre os dados existentes;
# o banco não é recriado nem esvaziado.
original=$(cat "$IMAGEM_ENV")
atual=$(ler_variavel "$IMAGEM_ENV" IMAGEM_ATUAL)
anterior=$(ler_variavel "$IMAGEM_ENV" IMAGEM_ANTERIOR)
if [ "$atual" != "$imagem" ]; then
  # Imagem nova: a volta é para a que estava no ar.
  alvo_volta=$atual
  anterior=$atual
else
  # A mesma imagem de novo (job repetido): a volta é para a anterior dela.
  alvo_volta=$anterior
fi
printf 'IMAGEM_ATUAL=%s\nIMAGEM_ANTERIOR=%s\n' "$imagem" "$anterior" > "$IMAGEM_ENV"

voltar() {  # <mensagem> <código>
  if [ -z "$alvo_volta" ]; then
    # Sem versão anterior (primeira publicação, ou a mesma imagem repetida sem anterior): a API fica parada, e a
    # mensagem diz isso em vez de "A anterior voltou.".
    printf '%s\n' "$original" > "$IMAGEM_ENV"
    compor stop bendito-api > /dev/null 2>&1 || true
    echo "${1% A anterior voltou.} Não há versão anterior: a API ficou parada." >&2
    exit "$2"
  else
    if [ "$atual" != "$imagem" ]; then
      printf '%s\n' "$original" > "$IMAGEM_ENV"
    else
      printf 'IMAGEM_ATUAL=%s\nIMAGEM_ANTERIOR=\n' "$alvo_volta" > "$IMAGEM_ENV"
    fi
    compor up -d bendito-api > /dev/null 2>&1 || echo "A anterior não subiu. Confira a VPS." >&2
  fi
  echo "$1" >&2
  exit "$2"
}

if ! compor up -d bendito-api > /dev/null; then
  voltar "A versão nova não respondeu. A anterior voltou." 4
fi

# 6. A API responde.
if ! api_responde; then
  voltar "A versão nova não respondeu. A anterior voltou." 4
fi

# 7. O outro sistema continua respondendo.
if ! outro_sistema_responde; then
  voltar "O outro sistema parou de responder. A anterior voltou." 5
fi

echo "Publicado: $resumo (commit $commit)."

# 8. Limpa as imagens antigas da API: só as do próprio repositório, guardando a atual e a anterior. A remoção é por
# resumo e sem forçar, então uma imagem em uso por algum contêiner fica onde está.
limpar_imagens_antigas() {
  local manter_atual manter_anterior lista referencia
  manter_atual=$(ler_variavel "$IMAGEM_ENV" IMAGEM_ATUAL)
  manter_anterior=$(ler_variavel "$IMAGEM_ENV" IMAGEM_ANTERIOR)
  [ -n "$manter_atual" ] || return 1
  lista=$(docker image ls --digests --format '{{.Repository}}@{{.Digest}}' "$REPOSITORIO") || return 1
  while IFS= read -r referencia; do
    [[ "$referencia" =~ $FORMATO ]] || continue
    [ "$referencia" = "$manter_atual" ] && continue
    [ "$referencia" = "$manter_anterior" ] && continue
    docker image rm "$referencia" > /dev/null 2>&1 || echo "Imagem antiga não removida: $referencia." >&2
  done < <(printf '%s\n' "$lista" | sort -u)
  return 0
}
if ! limpar_imagens_antigas; then
  echo "A limpeza das imagens antigas falhou. A publicação vale." >&2
fi
exit 0
