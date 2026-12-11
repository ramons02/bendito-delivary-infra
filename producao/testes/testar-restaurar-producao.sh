#!/usr/bin/env bash
# Teste do restaurar-producao.sh (spec 025, T040), com docker e curl falsos e uma raiz temporária.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../restaurar-producao.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; falsos_limpar' EXIT
export BENDITO_RAIZ="$tmp/raiz" BENDITO_ESPERA_API=0 BENDITO_INTERVALO=0
P="$BENDITO_RAIZ/prod"
mkdir -p "$P"
printf 'CONFERIR_API=https://teste.invalid/api/v1/marca\nCONFERIR_OUTRO_SISTEMA=https://outro.invalid\n' > "$P/conferencias.env"
printf 'dump-falso\n' > "$tmp/homologacao.dump"
printf 'tabela;dia;3\n' > "$tmp/homologacao-conferencia.txt"

preparar() {  # <conferência que o banco da produção devolve depois da restauração>
  falsos_zerar
  falso_regra docker "*exec -T bendito-banco psql -X -q -U bendito -d bendito_fogao" 0 "$1"
  falso_regra curl '*' 0 200
}
roda() { bash "$S" "$@" > "$tmp/saida" 2>&1; RC=$?; }
saida_tem() { grep -qF -- "$1" "$tmp/saida"; }

# 1. Restauração conferida: ordem parar, recriar, restaurar, conferir, subir.
preparar 'tabela;dia;3\n'
roda "$tmp/homologacao.dump" "$tmp/homologacao-conferencia.txt"
confere "restaurada: código 0 (rc=$RC)" test "$RC" = 0
confere "restaurada: mensagem" saida_tem "Produção restaurada e conferida."
parar=$(linha_de "stop bendito-api")
recriar=$(linha_de "DROP DATABASE IF EXISTS bendito_fogao WITH (FORCE) -c CREATE DATABASE bendito_fogao OWNER bendito")
restaurar=$(linha_de "pg_restore --no-owner --no-acl --role=bendito -U bendito -d bendito_fogao")
conferir=$(linha_de "exec -T bendito-banco psql -X -q -U bendito -d bendito_fogao")
subir=$(linha_de "up -d bendito-api")
confere "restaurada: ordem parar, recriar, restaurar, conferir, subir ($parar $recriar $restaurar $conferir $subir)" \
  test "$parar" -gt 0 -a "$recriar" -gt "$parar" -a "$restaurar" -gt "$recriar" -a "$conferir" -gt "$restaurar" -a "$subir" -gt "$conferir"
confere "restaurada: API e outro sistema conferidos no fim" bash -c "test \$(grep -c 'outro.invalid' '$FALSOS_REGISTRO') = 2 && grep -q 'api/v1/marca' '$FALSOS_REGISTRO'"

# 2. --esvaziar: para depois de recriar, com a API parada.
preparar 'tabela;dia;3\n'
roda --esvaziar
confere "--esvaziar: código 0" test "$RC" = 0
confere "--esvaziar: mensagem" saida_tem "Banco da produção esvaziado. API parada."
confere "--esvaziar: banco recriado" registro_tem "CREATE DATABASE bendito_fogao OWNER bendito"
confere "--esvaziar: sem restauração" registro_nao_tem "pg_restore"
confere "--esvaziar: API não sobe" registro_nao_tem "up -d bendito-api"

# 3. Conferência diferente: API parada, código 4.
preparar 'tabela;dia;4\n'
roda "$tmp/homologacao.dump" "$tmp/homologacao-conferencia.txt"
confere "diferente: código 4" test "$RC" = 4
confere "diferente: mensagem" saida_tem "Conferência diferente da homologação."
confere "diferente: mostra o diff" saida_tem "> tabela;dia;4"
confere "diferente: API continua parada" registro_nao_tem "up -d bendito-api"

# 4. Outro sistema fora antes: nada chamado.
preparar 'tabela;dia;3\n'
rm -f "$FALSOS_DIR/regras/curl"
falso_regra curl '*' 0 000
roda "$tmp/homologacao.dump" "$tmp/homologacao-conferencia.txt"
confere "outro fora antes: código 3" test "$RC" = 3
confere "outro fora antes: docker não chamado" registro_nao_tem "docker"

# 5. Restauração que falha: API parada.
preparar 'tabela;dia;3\n'
# A regra de falha precisa vencer as gerais: entra primeiro.
mv "$FALSOS_DIR/regras/docker" "$tmp/regras"
falso_regra docker "*pg_restore*" 1
cat "$tmp/regras" >> "$FALSOS_DIR/regras/docker"
roda "$tmp/homologacao.dump" "$tmp/homologacao-conferencia.txt"
confere "pg_restore falha: código 1" test "$RC" = 1
confere "pg_restore falha: API não sobe" registro_nao_tem "up -d bendito-api"

# 6. Uso inválido.
preparar 'tabela;dia;3\n'
roda "$tmp/homologacao.dump"
confere "um argumento só: código 2" test "$RC" = 2
confere "um argumento só: nada chamado" registro_nao_tem "docker"

terminar
