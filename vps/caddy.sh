#!/usr/bin/env bash
# Site do Bendito Fogão no Caddy comum da VPS (spec 025). Rodado pelo responsável na VPS, como administrador (sudo).
#
# Uso:  sudo vps/caddy.sh              grava vps/caddy/bendito.caddy em /opt/caddy-sites/bendito.caddy (644) e recarrega o
#                                      Caddy pelo roteiro do Infra_vps, sem queda
#       sudo vps/caddy.sh --desfazer   retira o arquivo e recarrega pelo mesmo roteiro
#
# Depende do Caddy comum preparado pelo Infra_vps: a pasta /opt/caddy-sites, importada pelo Caddy, e o roteiro
# /opt/infra/bin/recarregar-caddy.sh. Sem os dois, nada é feito. Primeiro roda o roteiro com --so-conferir (confere os
# arquivos da pasta e valida a configuração, sem recarregar) e só então o roteiro sem opção (confere de novo, valida e
# recarrega). Se qualquer um recusar, o arquivo anterior volta e o Caddy segue com a configuração que tinha.
#
# Variáveis: BENDITO_CADDY_SITES (pasta na VPS, padrão /opt/caddy-sites) e BENDITO_RECARREGAR_CADDY (roteiro do
# Infra_vps, padrão /opt/infra/bin/recarregar-caddy.sh).
# Códigos: 0 feito; 1 conferência, validação ou recarga recusada, arquivo anterior de volta; 2 uso inválido ou Caddy comum
# ainda não preparado.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
SITES=${BENDITO_CADDY_SITES:-/opt/caddy-sites}
RECARREGAR=${BENDITO_RECARREGAR_CADDY:-/opt/infra/bin/recarregar-caddy.sh}
ORIGEM="$AQUI/caddy/bendito.caddy"
ALVO="$SITES/bendito.caddy"
PREPARO="O Caddy comum ainda não está preparado para sites hospedados (item 2 do vps/README.md). Nada foi feito."

case "${1:-}" in
  "") acao=instalar ;;
  --desfazer) acao=retirar ;;
  *) echo "Uso: vps/caddy.sh [--desfazer]" >&2; exit 2 ;;
esac
if [ ! -x "$RECARREGAR" ]; then
  echo "Falta o roteiro $RECARREGAR. $PREPARO" >&2
  exit 2
fi
if [ ! -d "$SITES" ]; then
  echo "Falta a pasta $SITES. $PREPARO" >&2
  exit 2
fi

anterior=$(mktemp)
trap 'rm -f "$anterior"' EXIT
tinha=0
if [ -f "$ALVO" ]; then
  cp -p "$ALVO" "$anterior"
  tinha=1
fi

devolver() {
  if [ "$tinha" = 1 ]; then cp -p "$anterior" "$ALVO"; else rm -f "$ALVO"; fi
}

if [ "$acao" = instalar ]; then
  install -m 644 "$ORIGEM" "$ALVO"
else
  rm -f "$ALVO"
fi

if ! "$RECARREGAR" --so-conferir; then
  devolver
  echo "Configuração recusada na conferência do Caddy comum. O arquivo anterior voltou e o Caddy segue como estava." >&2
  exit 1
fi
if ! "$RECARREGAR"; then
  devolver
  echo "O Caddy não recarregou. O arquivo anterior voltou e o Caddy segue como estava." >&2
  exit 1
fi
if [ "$acao" = instalar ]; then
  echo "Site do Bendito Fogão gravado em $ALVO e Caddy recarregado."
else
  echo "Site do Bendito Fogão retirado e Caddy recarregado."
fi
