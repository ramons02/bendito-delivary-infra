#!/usr/bin/env bash
# Teste do copiar-homologacao.sh (spec 025, T038), com pg_dump e psql falsos e um endereço FALSO.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../copiar-homologacao.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; falsos_limpar' EXIT
ENDERECO="postgresql://usuario_falso:senha-falsa-123@servidor-falso.invalid/banco_falso"
SOLEITURA="[PGOPTIONS=-c default_transaction_read_only=on]"

preparar() {
  falsos_zerar
  falso_regra psql '*' 0 'tabela;dia;3\n'
}
roda() { echo "$ENDERECO" | bash "$S" "$@" > "$tmp/saida" 2>&1; RC=$?; }
nada_do_endereco() {
  ! grep -qE 'senha-falsa|servidor-falso|usuario_falso|banco_falso' "$FALSOS_REGISTRO" "$tmp/saida"
}

# 1. Cópia completa.
preparar
roda "$tmp/a"
confere "cópia: código 0 (rc=$RC)" test "$RC" = 0
confere "cópia: pg_dump com as opções e só de leitura" registro_tem "pg_dump --format=custom --no-owner --no-acl --file $tmp/a/homologacao.dump $SOLEITURA"
confere "cópia: conferência só de leitura" registro_tem "psql -X -q -f $(cd "$AQUI/.." && pwd)/conferir-contagens.sql $SOLEITURA"
confere "cópia: o endereço fora da saída e do registro" nada_do_endereco
confere "cópia: homologacao.dump com 600" test "$(stat -c %a "$tmp/a/homologacao.dump")" = 600
confere "cópia: conferência com 600" test "$(stat -c %a "$tmp/a/homologacao-conferencia.txt")" = 600
confere "cópia: conferência gravada" grep -qx 'tabela;dia;3' "$tmp/a/homologacao-conferencia.txt"

# 2. Pasta que já tem a cópia.
preparar
roda "$tmp/a"
confere "pasta com cópia: código 2" test "$RC" = 2
confere "pasta com cópia: mensagem" grep -qxF "A pasta já tem uma cópia. Use outra pasta." "$tmp/saida"
confere "pasta com cópia: nada chamado" test ! -s "$FALSOS_REGISTRO"

# 3. --so-conferencia: sem pg_dump.
preparar
roda --so-conferencia "$tmp/b"
confere "--so-conferencia: código 0" test "$RC" = 0
confere "--so-conferencia: pg_dump não chamado" registro_nao_tem "pg_dump"
confere "--so-conferencia: só a conferência" bash -c "test -f '$tmp/b/homologacao-conferencia.txt' && test ! -e '$tmp/b/homologacao.dump'"
confere "--so-conferencia: só de leitura" registro_tem "$SOLEITURA"
confere "--so-conferencia: o endereço fora da saída e do registro" nada_do_endereco

# 4. Falha do pg_dump: nada guardado.
preparar
falso_regra pg_dump '*' 1
roda "$tmp/c"
confere "pg_dump falha: código 1" test "$RC" = 1
confere "pg_dump falha: nada guardado" test -z "$(ls -A "$tmp/c" 2>/dev/null)"

# 5. Endereço fora do formato.
preparar
echo "nao-e-endereco" | bash "$S" "$tmp/d" > "$tmp/saida" 2>&1
confere "endereço inválido: código 2" test "$?" = 2
confere "endereço inválido: nada chamado" test ! -s "$FALSOS_REGISTRO"

terminar
