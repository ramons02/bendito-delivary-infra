#!/usr/bin/env bash
# Apoio comum dos roteiros da produção na VPS (spec 025). Lido com "source" pelos roteiros; não roda sozinho.
#
# Variáveis para os testes (na VPS, ficam no padrão):
#   BENDITO_RAIZ        raiz da instalação, padrão /opt/bendito
#   BENDITO_ESPERA_API  segundos de espera da API, padrão 120
#   BENDITO_INTERVALO   segundos entre as tentativas, padrão 5

BENDITO_RAIZ=${BENDITO_RAIZ:-/opt/bendito}
PROD="$BENDITO_RAIZ/prod"
# shellcheck disable=SC2034  # usadas pelos roteiros que leem este arquivo
BANCO_NOME=bendito_fogao BANCO_DONO=bendito

# Forma única de chamar a composição bendito-prod.
compor() {
  docker compose -p bendito-prod --env-file "$PROD/imagem.env" -f "$PROD/compose.yaml" "$@"
}

# Lê uma variável de um arquivo NOME=valor sem executar o arquivo. Uso: ler_variavel <arquivo> <nome>
ler_variavel() {
  local linha
  linha=$(grep -E "^$2=" "$1" 2>/dev/null | tail -n 1) || true
  linha=${linha#*=}
  linha=${linha#\"}; linha=${linha%\"}
  linha=${linha#\'}; linha=${linha%\'}
  printf '%s' "$linha"
}

# Carrega CONFERIR_API e CONFERIR_OUTRO_SISTEMA do conferencias.env. Sai com código 2 se faltar algum.
carregar_conferencias() {
  local arquivo="$PROD/conferencias.env"
  if [ ! -r "$arquivo" ]; then
    echo "Falta o arquivo $arquivo. Rode o instalar.sh." >&2
    exit 2
  fi
  CONFERIR_API=$(ler_variavel "$arquivo" CONFERIR_API)
  CONFERIR_OUTRO_SISTEMA=$(ler_variavel "$arquivo" CONFERIR_OUTRO_SISTEMA)
  if [ -z "$CONFERIR_API" ] || [ -z "$CONFERIR_OUTRO_SISTEMA" ]; then
    echo "Preencha CONFERIR_API e CONFERIR_OUTRO_SISTEMA em $arquivo." >&2
    exit 2
  fi
}

# Código HTTP de um endereço, com o tempo máximo pedido.
codigo_http() {
  curl -s -o /dev/null -w '%{http_code}' --max-time "$2" "$1" 2>/dev/null || true
}

# Cada endereço de CONFERIR_OUTRO_SISTEMA responde 2xx ou 3xx em até 10 segundos.
outro_sistema_responde() {
  local endereco codigo
  for endereco in $CONFERIR_OUTRO_SISTEMA; do
    codigo=$(codigo_http "$endereco" 10)
    case "$codigo" in
      2??|3??) ;;
      *) return 1 ;;
    esac
  done
  return 0
}

# CONFERIR_API responde 200, tentando a cada BENDITO_INTERVALO segundos por até BENDITO_ESPERA_API segundos.
api_responde() {
  local espera=${BENDITO_ESPERA_API:-120} intervalo=${BENDITO_INTERVALO:-5} passou=0
  while :; do
    if [ "$(codigo_http "$CONFERIR_API" 10)" = 200 ]; then
      return 0
    fi
    if [ "$passou" -ge "$espera" ]; then
      return 1
    fi
    sleep "$intervalo"
    passou=$((passou + intervalo))
  done
}

# Escreve uma linha no diário do sistema, com a marca bendito-prod.
diario() {
  printf '%s\n' "$1" | systemd-cat -t bendito-prod 2>/dev/null || true
}
