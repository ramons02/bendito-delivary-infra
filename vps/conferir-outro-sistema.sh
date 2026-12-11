#!/usr/bin/env bash
# Confere o outro sistema da VPS antes e depois de cada passo do Bendito Fogão (spec 025). Somente leitura: sem login,
# sem segredo. Roda na máquina do responsável ou na VPS.
#
# Uso:  vps/conferir-outro-sistema.sh [arquivo conferencias.env]
#
# A lista vem, nesta ordem: da variável CONFERIR_OUTRO_SISTEMA; do arquivo informado; de /opt/bendito/prod/conferencias.env,
# se existir; do modelo producao/conferencias.env.example. Critério igual ao do publicar.sh: cada endereço responde 2xx ou
# 3xx em até 10 segundos.
#
# Saída: uma linha por endereço e "OUTRO SISTEMA OK" (código 0) ou "OUTRO SISTEMA FORA: <n> endereço(s)" (código 1).
# Código 2: lista vazia ou arquivo informado inexistente.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/comum.sh
. "$AQUI/../producao/comum.sh"

lista=${CONFERIR_OUTRO_SISTEMA:-}
if [ -z "$lista" ]; then
  if [ "$#" -ge 1 ]; then
    arquivo=$1
    if [ ! -r "$arquivo" ]; then
      echo "Não achei o arquivo $arquivo." >&2
      exit 2
    fi
  elif [ -r "$PROD/conferencias.env" ]; then
    arquivo="$PROD/conferencias.env"
  else
    arquivo="$AQUI/../producao/conferencias.env.example"
  fi
  lista=$(ler_variavel "$arquivo" CONFERIR_OUTRO_SISTEMA)
fi
if [ -z "$lista" ]; then
  echo "A lista CONFERIR_OUTRO_SISTEMA está vazia." >&2
  exit 2
fi

falhas=0
for endereco in $lista; do
  codigo=$(codigo_http "$endereco" 10)
  case "$codigo" in
    2??|3??) echo "OK    $codigo $endereco" ;;
    *) echo "FALHA ${codigo:-000} $endereco"; falhas=$((falhas + 1)) ;;
  esac
done
if [ "$falhas" = 0 ]; then
  echo "OUTRO SISTEMA OK"
else
  echo "OUTRO SISTEMA FORA: $falhas endereço(s)"
  exit 1
fi
