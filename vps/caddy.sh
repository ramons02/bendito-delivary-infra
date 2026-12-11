#!/usr/bin/env bash
# Site do Bendito Fogão no Caddy comum da VPS (spec 025). Rodado pelo responsável na VPS, como administrador (sudo).
#
# Uso:  sudo vps/caddy.sh              grava vps/caddy/bendito.caddy em /opt/caddy-sites/bendito.caddy (644), valida a
#                                      configuração do Caddy e recarrega, sem queda
#       sudo vps/caddy.sh --desfazer   retira o arquivo, valida e recarrega
#
# Depende de o Caddy comum importar /opt/caddy-sites/*.caddy. Se a validação ou a recarga falhar, o arquivo anterior volta
# e o Caddy segue com a configuração que tinha.
#
# Variáveis: BENDITO_CADDY_SITES (pasta na VPS, padrão /opt/caddy-sites), BENDITO_CADDY (contêiner, padrão caddy) e
# BENDITO_CADDYFILE (dentro do contêiner, padrão /etc/caddy/Caddyfile).
# Códigos: 0 feito; 1 validação ou recarga recusada, arquivo anterior de volta; 2 uso inválido ou falta a pasta.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
SITES=${BENDITO_CADDY_SITES:-/opt/caddy-sites}
CADDY=${BENDITO_CADDY:-caddy}
CADDYFILE=${BENDITO_CADDYFILE:-/etc/caddy/Caddyfile}
ORIGEM="$AQUI/caddy/bendito.caddy"
ALVO="$SITES/bendito.caddy"

case "${1:-}" in
  "") acao=instalar ;;
  --desfazer) acao=retirar ;;
  *) echo "Uso: vps/caddy.sh [--desfazer]" >&2; exit 2 ;;
esac
if [ ! -d "$SITES" ]; then
  echo "Falta a pasta $SITES: o Caddy comum ainda não importa os sites hospedados. Nada foi feito." >&2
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

if ! docker exec "$CADDY" caddy validate --config "$CADDYFILE" --adapter caddyfile; then
  devolver
  echo "Configuração recusada pelo Caddy. O arquivo anterior voltou e o Caddy segue como estava." >&2
  exit 1
fi
if ! docker exec "$CADDY" caddy reload --config "$CADDYFILE" --adapter caddyfile; then
  devolver
  echo "O Caddy não recarregou. O arquivo anterior voltou e o Caddy segue como estava." >&2
  exit 1
fi
if [ "$acao" = instalar ]; then
  echo "Site do Bendito Fogão gravado em $ALVO e Caddy recarregado."
else
  echo "Site do Bendito Fogão retirado e Caddy recarregado."
fi
