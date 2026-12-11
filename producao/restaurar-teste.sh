#!/usr/bin/env bash
# Restauração de teste de uma cópia do banco (spec 025, contrato da VPS), num PostgreSQL 17 descartável, sem tocar o
# banco da produção.
#
# Uso:  restaurar-teste.sh <cópia.dump.age> <cópia.conferencia.age>
#           na máquina do responsável, com Docker: pede a chave privada age sem eco, guarda-a numa pasta temporária em
#           /dev/shm e decifra as duas ali.
#       restaurar-teste.sh --arquivo-local <cópia.dump> <conferência esperada>
#           sem cifra e sem chave, no ensaio da troca na VPS (cópia da homologação).
#
# Sobe o contêiner bendito-restauro-teste numa rede própria internal, com os limites de memória e de processador do
# bendito-banco (512 MB e 0,5 CPU), restaura, roda conferir-contagens.sql e compara
# com a conferência que veio junto da cópia. Remove o contêiner, a rede, a chave e os arquivos decifrados em qualquer
# saída.
#
# Códigos: 0 igual; 1 falha de execução; 2 uso inválido; 4 restauração diferente da origem (com o diff).
# Variáveis para os testes: BENDITO_TMP (padrão /dev/shm), BENDITO_IMAGEM_POSTGRES, BENDITO_ESPERA_BANCO (padrão 60).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
SQL="$AQUI/conferir-contagens.sql"
NOME=bendito-restauro-teste
INICIO=$SECONDS

uso() {
  echo "Uso: restaurar-teste.sh <cópia.dump.age> <cópia.conferencia.age>" >&2
  echo "     restaurar-teste.sh --arquivo-local <cópia.dump> <conferência esperada>" >&2
  exit 2
}

imagem_postgres() {
  local arquivo
  for arquivo in "$AQUI/compose.yaml" "$AQUI/../prod/compose.yaml"; do
    if [ -f "$arquivo" ]; then
      grep -o 'postgres:17@sha256:[0-9a-f]\{64\}' "$arquivo" | head -n 1
      return 0
    fi
  done
  echo postgres:17
}

local_=0
if [ "${1:-}" = --arquivo-local ]; then
  local_=1
  shift
fi
[ "$#" -eq 2 ] || uso
copia=$1
esperada=$2
[ -r "$copia" ] && [ -r "$esperada" ] || {
  echo "Arquivo não encontrado: confira os dois caminhos." >&2
  exit 2
}
IMAGEM=${BENDITO_IMAGEM_POSTGRES:-$(imagem_postgres)}

TMP=$(mktemp -d -p "${BENDITO_TMP:-/dev/shm}" bendito-restauro.XXXXXX)
chmod 700 "$TMP"
# shellcheck disable=SC2329  # chamada pelo trap
limpar() {
  docker rm -f "$NOME" > /dev/null 2>&1 || true
  docker network rm "$NOME" > /dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap limpar EXIT

if [ "$local_" = 1 ]; then
  dump=$copia
  conferencia_origem=$esperada
else
  read -rsp "Chave privada age da produção (AGE-SECRET-KEY-..., não aparece): " chave || true
  echo >&2
  ( umask 077; printf '%s\n' "$chave" > "$TMP/chave.txt" )
  unset chave
  dump="$TMP/copia.dump"
  conferencia_origem="$TMP/conferencia-origem.txt"
  if ! age -d -i "$TMP/chave.txt" -o "$dump" "$copia" || ! age -d -i "$TMP/chave.txt" -o "$conferencia_origem" "$esperada"; then
    rm -f "$TMP/chave.txt"
    echo "A cópia não decifrou com essa chave." >&2
    exit 1
  fi
  rm -f "$TMP/chave.txt"
fi

docker rm -f "$NOME" > /dev/null 2>&1 || true
docker network rm "$NOME" > /dev/null 2>&1 || true
docker network create --internal "$NOME" > /dev/null
# Limites iguais aos do bendito-banco no compose.yaml: o ensaio roda na VPS ao lado dos outros sistemas.
docker run -d --name "$NOME" --network "$NOME" --memory 512m --cpus 0.5 \
  -e POSTGRES_USER=bendito -e POSTGRES_DB=bendito_fogao -e POSTGRES_HOST_AUTH_METHOD=trust \
  "$IMAGEM" > /dev/null

# Espera o banco aceitar conexão TCP (a subida inicial do PostgreSQL só escuta no soquete local).
espera=${BENDITO_ESPERA_BANCO:-60}
passou=0
until docker exec "$NOME" psql -h 127.0.0.1 -U bendito -d bendito_fogao -X -q -c 'SELECT 1' > /dev/null 2>&1; do
  if [ "$passou" -ge "$espera" ]; then
    echo "O banco de teste não subiu." >&2
    exit 1
  fi
  sleep 1
  passou=$((passou + 1))
done

if ! docker exec -i "$NOME" pg_restore --no-owner --no-acl --role=bendito -U bendito -d bendito_fogao < "$dump"; then
  echo "A restauração falhou." >&2
  exit 1
fi
docker exec -i "$NOME" psql -X -q -U bendito -d bendito_fogao < "$SQL" > "$TMP/conferencia-restaurada.txt"

if diff "$conferencia_origem" "$TMP/conferencia-restaurada.txt" > "$TMP/diferenca.txt"; then
  echo "Restauração conferida: igual."
  echo "Tempo total: $((SECONDS - INICIO)) segundos."
  exit 0
fi
echo "Restauração diferente da origem."
cat "$TMP/diferenca.txt"
echo "Tempo total: $((SECONDS - INICIO)) segundos."
exit 4
