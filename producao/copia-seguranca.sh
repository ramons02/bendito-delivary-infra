#!/usr/bin/env bash
# Cópia do banco da produção (spec 025, contrato da VPS). Roda na VPS, como deploy. Dois modos:
#
#   copia-seguranca.sh           cópia de segurança, chamada pelo baixar-copia.sh do responsável por SSH. Numa pasta
#                                temporária em /dev/shm, roda pg_dump dentro do bendito-banco direto para age (chave
#                                pública da produção) e, logo depois, a conferência, também cifrada. Escreve na saída
#                                padrão um tar com os dois arquivos cifrados e apaga a pasta temporária em qualquer saída.
#                                Nada sem cifra toca o disco e nada da cópia fica na VPS.
#   copia-seguranca.sh --local   cópia local de antes da publicação, chamada pelo publicar.sh: pg_dump em
#                                /opt/bendito/copias-locais/ (600), por um arquivo temporário renomeado no fim; depois
#                                apaga as cópias locais além das 3 mais recentes. Falha não apaga nenhuma cópia antiga.
#
# Variáveis para os testes: as do comum.sh, BENDITO_TMP (padrão /dev/shm), BENDITO_CHAVE_PUBLICA e BENDITO_SQL.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/comum.sh
. "$AQUI/comum.sh"
CHAVE=${BENDITO_CHAVE_PUBLICA:-$BENDITO_RAIZ/copia/chave-publica.age.txt}
SQL=${BENDITO_SQL:-$AQUI/conferir-contagens.sql}
LOCAIS="$BENDITO_RAIZ/copias-locais"
GUARDAR=3
nome="bendito-prod-$(TZ=America/Sao_Paulo date +%Y%m%d-%H%M%S)"

despejo() {
  compor exec -T bendito-banco pg_dump --format=custom -U "$BANCO_DONO" -d "$BANCO_NOME"
}
conferencia() {
  compor exec -T bendito-banco psql -X -q -U "$BANCO_DONO" -d "$BANCO_NOME" < "$SQL"
}

copia_local() {
  mkdir -p "$LOCAIS"
  local final="$LOCAIS/$nome.dump"
  TEMPORARIO="$LOCAIS/.$nome.dump.parcial"
  trap 'rm -f "$TEMPORARIO"' EXIT
  ( umask 077; : > "$TEMPORARIO" )
  if ! despejo > "$TEMPORARIO" || [ ! -s "$TEMPORARIO" ]; then
    diario "Cópia local falhou: pg_dump."
    echo "Cópia local falhou: pg_dump." >&2
    exit 1
  fi
  chmod 600 "$TEMPORARIO"
  mv "$TEMPORARIO" "$final"
  trap - EXIT
  # Só depois do sucesso: ficam as 3 mais recentes.
  find "$LOCAIS" -maxdepth 1 -type f -name 'bendito-prod-*.dump' -printf '%f\n' | sort -r | tail -n +$((GUARDAR + 1)) |
    while IFS= read -r velha; do
      rm -f "$LOCAIS/$velha"
    done
  diario "Cópia local feita: $nome.dump ($(stat -c %s "$final") bytes)."
}

falhou() {  # <etapa>
  diario "Cópia falhou: $1."
  echo "Cópia falhou: $1." >&2
  exit 1
}

copia_de_seguranca() {
  if [ ! -r "$CHAVE" ]; then
    diario "Cópia falhou: age."
    echo "Falta a chave pública age em $CHAVE." >&2
    exit 1
  fi
  PASTA_TMP=$(mktemp -d -p "${BENDITO_TMP:-/dev/shm}" bendito-copia.XXXXXX)
  trap 'rm -rf "$PASTA_TMP"' EXIT
  chmod 700 "$PASTA_TMP"
  local estados

  set +e
  despejo | age -R "$CHAVE" -o "$PASTA_TMP/$nome.dump.age"
  estados=("${PIPESTATUS[@]}")
  set -e
  # O age primeiro: se ele para, o lado de cá do pipe recebe SIGPIPE e também falha.
  [ "${estados[1]}" = 0 ] || falhou age
  [ "${estados[0]}" = 0 ] || falhou pg_dump

  set +e
  conferencia | age -R "$CHAVE" -o "$PASTA_TMP/$nome.conferencia.age"
  estados=("${PIPESTATUS[@]}")
  set -e
  # O age primeiro: se ele para, o lado de cá do pipe recebe SIGPIPE e também falha.
  [ "${estados[1]}" = 0 ] || falhou age
  [ "${estados[0]}" = 0 ] || falhou conferencia

  [ -s "$PASTA_TMP/$nome.dump.age" ] && [ -s "$PASTA_TMP/$nome.conferencia.age" ] || falhou age

  tar -c -C "$PASTA_TMP" "$nome.dump.age" "$nome.conferencia.age"
  diario "Cópia feita: $nome ($(stat -c %s "$PASTA_TMP/$nome.dump.age") bytes)."
}

case "${1:-}" in
  "") copia_de_seguranca ;;
  --local) copia_local ;;
  *)
    echo "Uso: copia-seguranca.sh [--local]" >&2
    exit 2
    ;;
esac
