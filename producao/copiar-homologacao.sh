#!/usr/bin/env bash
# Cópia só de leitura do banco da homologação (spec 025, contrato da VPS). Roda na máquina do responsável, com pg_dump e
# psql 17.
#
# Uso:  copiar-homologacao.sh <pasta de saída>                    grava homologacao.dump e homologacao-conferencia.txt
#       copiar-homologacao.sh --so-conferencia <pasta de saída>   grava só homologacao-conferencia.txt
#
# Pede sem eco o endereço externo do banco da homologação (postgresql://usuario:senha@servidor:porta/banco, do painel
# do Render) e nunca o mostra nem o passa na linha de comando: ele vira as variáveis PG* do libpq. A sessão é só de
# leitura (PGOPTIONS com default_transaction_read_only=on): o banco recusa qualquer escrita por engano.
#
# Códigos: 0 gravado; 1 falha da cópia ou da conferência; 2 uso inválido ou a pasta já tem uma cópia.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
SQL="$AQUI/conferir-contagens.sql"

uso() {
  echo "Uso: copiar-homologacao.sh [--so-conferencia] <pasta de saída>" >&2
  exit 2
}

so_conferencia=0
if [ "${1:-}" = --so-conferencia ]; then
  so_conferencia=1
  shift
fi
[ "$#" -eq 1 ] || uso
pasta=$1
dump="$pasta/homologacao.dump"
conferencia="$pasta/homologacao-conferencia.txt"

if [ -e "$conferencia" ] || { [ "$so_conferencia" = 0 ] && [ -e "$dump" ]; }; then
  echo "A pasta já tem uma cópia. Use outra pasta." >&2
  exit 2
fi

read -rsp "Endereço externo do banco da homologação (não aparece): " endereco || true
echo >&2
padrao='^postgres(ql)?://([^:@/]+):([^@]*)@([^:/?]+)(:([0-9]+))?/([^?]+)(\?.*)?$'
if ! [[ "$endereco" =~ $padrao ]]; then
  echo "O endereço precisa ter o formato postgresql://usuario:senha@servidor:porta/banco." >&2
  exit 2
fi
export PGUSER="${BASH_REMATCH[2]}"
export PGPASSWORD="${BASH_REMATCH[3]}"
export PGHOST="${BASH_REMATCH[4]}"
export PGPORT="${BASH_REMATCH[6]:-5432}"
export PGDATABASE="${BASH_REMATCH[7]}"
export PGSSLMODE="${PGSSLMODE:-require}"
export PGOPTIONS='-c default_transaction_read_only=on'
unset endereco

mkdir -p "$pasta"
umask 077

if [ "$so_conferencia" = 0 ]; then
  if ! pg_dump --format=custom --no-owner --no-acl --file "$dump"; then
    rm -f "$dump"
    echo "A cópia da homologação falhou. Nada foi guardado." >&2
    exit 1
  fi
  chmod 600 "$dump"
fi

if ! psql -X -q -f "$SQL" > "$conferencia"; then
  rm -f "$conferencia"
  [ "$so_conferencia" = 1 ] || rm -f "$dump"
  echo "A conferência da homologação falhou. Nada foi guardado." >&2
  exit 1
fi
chmod 600 "$conferencia"

if [ "$so_conferencia" = 1 ]; then
  echo "Conferência da homologação gravada: $conferencia."
else
  echo "Cópia da homologação gravada: $dump ($(stat -c %s "$dump") bytes) e $conferencia."
fi
