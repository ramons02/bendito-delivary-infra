#!/usr/bin/env bash
# Restaura a cópia da homologação no banco da produção, na janela da troca (spec 025, contrato da VPS). Rodado pelo
# responsável na VPS, como administrador (sudo), com os dois arquivos numa pasta de administrador com 600.
#
# Uso:  restaurar-producao.sh <homologacao.dump> <homologacao-conferencia.txt>
#       restaurar-producao.sh --esvaziar     recria o banco vazio e deixa a API parada (volta da troca)
#
# Passos: confere o outro sistema; para a bendito-api; recria o banco vazio; restaura com pg_restore; compara a
# conferência com a da homologação; sobe a API e confere a API e o outro sistema.
#
# Códigos: 0 restaurada e conferida; 1 falha de execução, API parada; 2 uso inválido; 3 outro sistema fora antes, nada
# feito; 4 conferência diferente da homologação ou API sem resposta, API parada; 5 o outro sistema não respondeu depois.
# Variáveis para os testes: as do comum.sh.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/comum.sh
. "$AQUI/comum.sh"
SQL="$AQUI/conferir-contagens.sql"

uso() {
  echo "Uso: restaurar-producao.sh <homologacao.dump> <homologacao-conferencia.txt> | --esvaziar" >&2
  exit 2
}

esvaziar=0
if [ "${1:-}" = --esvaziar ]; then
  [ "$#" -eq 1 ] || uso
  esvaziar=1
else
  [ "$#" -eq 2 ] || uso
  dump=$1
  esperada=$2
  [ -r "$dump" ] && [ -r "$esperada" ] || {
    echo "Arquivo não encontrado: confira os dois caminhos." >&2
    exit 2
  }
fi
carregar_conferencias

# 1. O outro sistema responde antes de qualquer mudança.
if ! outro_sistema_responde; then
  echo "O outro sistema não respondeu. Nada foi feito." >&2
  exit 3
fi

# 2. Para a API.
compor stop bendito-api > /dev/null

# 3. Recria o banco vazio.
compor up -d --wait bendito-banco > /dev/null
compor exec -T bendito-banco psql -X -q -v ON_ERROR_STOP=1 -U "$BANCO_DONO" -d postgres \
  -c "DROP DATABASE IF EXISTS $BANCO_NOME WITH (FORCE)" \
  -c "CREATE DATABASE $BANCO_NOME OWNER $BANCO_DONO" > /dev/null

# 4. Volta da troca: para aqui.
if [ "$esvaziar" = 1 ]; then
  echo "Banco da produção esvaziado. API parada."
  exit 0
fi

# 5. Restaura.
if ! compor exec -T bendito-banco pg_restore --no-owner --no-acl --role="$BANCO_DONO" -U "$BANCO_DONO" -d "$BANCO_NOME" < "$dump"; then
  echo "A restauração falhou. API parada." >&2
  exit 1
fi

# 6. Confere com a homologação.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
compor exec -T bendito-banco psql -X -q -U "$BANCO_DONO" -d "$BANCO_NOME" < "$SQL" > "$TMP/conferencia-producao.txt"
if ! diff "$esperada" "$TMP/conferencia-producao.txt" > "$TMP/diferenca.txt"; then
  echo "Conferência diferente da homologação."
  cat "$TMP/diferenca.txt"
  echo "A API continua parada."
  exit 4
fi

# 7. Sobe a API e confere.
compor up -d bendito-api > /dev/null
if ! api_responde; then
  echo "A API não respondeu depois da restauração. Confira o diário da bendito-api." >&2
  exit 4
fi
if ! outro_sistema_responde; then
  echo "O outro sistema não respondeu depois da restauração. Confira antes de liberar o cliente." >&2
  exit 5
fi
echo "Produção restaurada e conferida."
