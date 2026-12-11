#!/usr/bin/env bash
# Teste do restaurar-teste.sh (spec 025, T036), com docker e age falsos.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../restaurar-teste.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; falsos_limpar' EXIT
export BENDITO_TMP="$tmp/shm" BENDITO_ESPERA_BANCO=2 BENDITO_IMAGEM_POSTGRES=postgres:17
mkdir -p "$BENDITO_TMP"
C=bendito-restauro-teste
CHAVE_FALSA="AGE-SECRET-KEY-1FALSAFALSAFALSAFALSA"

printf 'age-falso\ndump-falso\n' > "$tmp/copia.dump.age"
printf 'age-falso\ntabela;dia;3\n' > "$tmp/copia.conferencia.age"
printf 'dump-falso\n' > "$tmp/homologacao.dump"
printf 'tabela;dia;3\n' > "$tmp/homologacao-conferencia.txt"

preparar() {  # <conferência que o banco de teste devolve>
  falsos_zerar
  falso_regra docker "exec $C psql -h 127.0.0.1*" 0
  falso_regra docker "exec -i $C pg_restore*" 0
  falso_regra docker "exec -i $C psql -X -q*" 0 "$1"
}
roda() { echo "$CHAVE_FALSA" | bash "$S" "$@" > "$tmp/saida" 2>&1; RC=$?; }
saida_tem() { grep -qF -- "$1" "$tmp/saida"; }
limpo() {
  registro_tem "docker rm -f $C" && registro_tem "docker network rm $C" && [ -z "$(ls -A "$BENDITO_TMP")" ]
}

# 1. Cópia cifrada igual à conferência que veio junto.
preparar 'tabela;dia;3\n'
roda "$tmp/copia.dump.age" "$tmp/copia.conferencia.age"
confere "igual: código 0 (rc=$RC)" test "$RC" = 0
confere "igual: mensagem" saida_tem "Restauração conferida: igual."
confere "igual: tempo total" saida_tem "Tempo total:"
confere "igual: rede própria internal" registro_tem "docker network create --internal $C"
confere "igual: contêiner na rede própria" registro_tem "docker run -d --name $C --network $C"
confere "igual: limites do bendito-banco (512 MB e 0,5 CPU)" registro_tem "docker run -d --name $C --network $C --memory 512m --cpus 0.5"
confere "igual: decifra com a chave da pasta temporária" registro_tem "age -d -i $BENDITO_TMP/"
confere "igual: a chave não vai em nenhum argumento" registro_nao_tem "AGE-SECRET-KEY"
confere "igual: a chave não aparece na saída" bash -c "! grep -q AGE-SECRET-KEY '$tmp/saida'"
confere "igual: restaura com pg_restore sem dono" registro_tem "pg_restore --no-owner --no-acl --role=bendito"
confere "igual: contêiner, rede, chave e arquivos decifrados removidos" limpo

# 2. Conferência diferente.
preparar 'tabela;dia;4\n'
roda "$tmp/copia.dump.age" "$tmp/copia.conferencia.age"
confere "diferente: código 4" test "$RC" = 4
confere "diferente: mensagem" saida_tem "Restauração diferente da origem."
confere "diferente: mostra o diff" saida_tem "> tabela;dia;4"
confere "diferente: limpeza também na falha" limpo

# 3. Restauração que falha.
preparar 'tabela;dia;3\n'
rm -f "$FALSOS_DIR/regras/docker"
falso_regra docker "exec $C psql -h 127.0.0.1*" 0
falso_regra docker "exec -i $C pg_restore*" 1
roda "$tmp/copia.dump.age" "$tmp/copia.conferencia.age"
confere "pg_restore falha: código 1" test "$RC" = 1
confere "pg_restore falha: limpeza" limpo

# 4. Chave errada.
preparar 'tabela;dia;3\n'
falso_regra age '-d*' 1
roda "$tmp/copia.dump.age" "$tmp/copia.conferencia.age"
confere "chave errada: código 1" test "$RC" = 1
confere "chave errada: nenhum contêiner criado" registro_nao_tem "docker run"
confere "chave errada: pasta temporária limpa" test -z "$(ls -A "$BENDITO_TMP")"

# 5. --arquivo-local, sem chave.
preparar 'tabela;dia;3\n'
bash "$S" --arquivo-local "$tmp/homologacao.dump" "$tmp/homologacao-conferencia.txt" < /dev/null > "$tmp/saida" 2>&1
RC=$?
confere "--arquivo-local: código 0" test "$RC" = 0
confere "--arquivo-local: não pede chave" bash -c "! grep -q 'Chave privada' '$tmp/saida'"
confere "--arquivo-local: não chama o age" registro_nao_tem "age "
confere "--arquivo-local: limites de memória e de processador" registro_tem "--memory 512m --cpus 0.5"
confere "--arquivo-local: limpeza" limpo

# 6. Nunca toca o banco da produção.
confere "nenhum comando sobre o bendito-banco" bash -c "! grep -rq 'bendito-banco' '$FALSOS_REGISTRO' && ! grep -v '^#' '$S' | grep -q 'bendito-banco'"

# 7. Uso inválido.
bash "$S" "$tmp/copia.dump.age" < /dev/null > /dev/null 2>&1
confere "um argumento só: código 2" test "$?" = 2

terminar
