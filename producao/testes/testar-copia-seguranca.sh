#!/usr/bin/env bash
# Teste do copia-seguranca.sh e do baixar-copia.sh (spec 025, T034), com docker, age, ssh e systemd-cat falsos.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../copia-seguranca.sh"
B="$AQUI/../baixar-copia.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; falsos_limpar' EXIT
export BENDITO_RAIZ="$tmp/raiz" BENDITO_TMP="$tmp/shm"
mkdir -p "$BENDITO_RAIZ/prod" "$BENDITO_RAIZ/copia" "$BENDITO_TMP"
echo "age1chavepublicafalsa" > "$BENDITO_RAIZ/copia/chave-publica.age.txt"
L="$BENDITO_RAIZ/copias-locais"

preparar() {
  falsos_zerar
  falso_real tar
  falso_regra docker '*pg_dump*' 0 'DADOS-DO-BANCO-linha-1\n'
  falso_regra docker '*psql*' 0 'tabela;dia;3\n'
}
diario_tem() { grep -qF -- "systemd-cat: $1" "$FALSOS_REGISTRO"; }
shm_vazio() { [ -z "$(ls -A "$BENDITO_TMP")" ]; }

# 1. Cópia de segurança com sucesso.
preparar
bash "$S" > "$tmp/copia.tar" 2> "$tmp/erro"
rc=$?
confere "cópia: código 0" test "$rc" = 0
nomes=$(tar -t -f "$tmp/copia.tar" 2>/dev/null | sort)
confere "cópia: tar com o .conferencia.age e o .dump.age" bash -c "grep -qE '^bendito-prod-[0-9]{8}-[0-9]{6}\.conferencia\.age$' <<<'$nomes' && grep -qE '^bendito-prod-[0-9]{8}-[0-9]{6}\.dump\.age$' <<<'$nomes' && test \$(wc -l <<<'$nomes') = 2"
mkdir -p "$tmp/x"
tar -x -f "$tmp/copia.tar" -C "$tmp/x"
confere "cópia: os dois arquivos cifrados pelo age" bash -c "head -n1 '$tmp'/x/*.dump.age | grep -qx age-falso && head -n1 '$tmp'/x/*.conferencia.age | grep -qx age-falso"
confere "cópia: o dump vai direto do pg_dump para o age" grep -q 'despejo | age -R' "$S"
confere "cópia: a conferência vai direto para o age" grep -q 'conferencia | age -R' "$S"
confere "cópia: age com a chave pública" registro_tem "age -R $BENDITO_RAIZ/copia/chave-publica.age.txt -o"
confere "cópia: pg_dump dentro do bendito-banco" registro_tem "exec -T bendito-banco pg_dump --format=custom"
confere "cópia: pasta temporária vazia ao fim" shm_vazio
confere "cópia: diário com Cópia feita" bash -c "grep -qE 'systemd-cat: Cópia feita: bendito-prod-[0-9]{8}-[0-9]{6} \([0-9]+ bytes\)\.' '$FALSOS_REGISTRO'"
confere "cópia: nenhum dado do banco no diário" registro_nao_tem "DADOS-DO-BANCO"
confere "cópia: nada da cópia fica na raiz" test -z "$(find "$BENDITO_RAIZ" -name '*.age' ! -name 'chave-publica.age.txt')"

# 2. Falhas: escrevem a etapa, não escrevem tar e limpam a pasta temporária.
falha_em() {  # <etapa> <comando falso> <padrão>
  preparar
  local etapa=$1
  rm -f "$FALSOS_DIR/regras/$2"
  falso_regra "$2" "$3" 1
  [ "$2" = docker ] && falso_regra docker '*' 0 'DADOS-DO-BANCO\n'
  bash "$S" > "$tmp/saida.tar" 2> "$tmp/erro"
  local rc=$?
  confere "falha em $etapa: código 1" test "$rc" = 1
  confere "falha em $etapa: diário com a etapa" diario_tem "Cópia falhou: $etapa."
  confere "falha em $etapa: nenhum tar na saída" test ! -s "$tmp/saida.tar"
  confere "falha em $etapa: pasta temporária vazia" shm_vazio
  confere "falha em $etapa: nenhum dado do banco no diário" registro_nao_tem "systemd-cat: DADOS"
}
falha_em pg_dump docker '*pg_dump*'
falha_em conferencia docker '*psql*'
falha_em age age '*'

# 3. --local: quatro cópias viram três.
preparar
mkdir -p "$L"
for d in 20261201-100000 20261202-100000 20261203-100000; do
  echo velho > "$L/bendito-prod-$d.dump"
done
bash "$S" --local 2> "$tmp/erro"
rc=$?
confere "--local: código 0" test "$rc" = 0
confere "--local: ficam três cópias" test "$(find "$L" -name 'bendito-prod-*.dump' | wc -l)" = 3
confere "--local: a mais antiga saiu" test ! -e "$L/bendito-prod-20261201-100000.dump"
nova=$(find "$L" -name 'bendito-prod-*.dump' | sort -r | head -n1)
confere "--local: a nova não é uma das antigas" bash -c "! grep -q 2026120 <<<'$nova'"
confere "--local: a nova com 600" test "$(stat -c %a "$nova" 2>/dev/null)" = 600
confere "--local: a nova tem o dump" grep -q 'DADOS-DO-BANCO' "$nova"
confere "--local: nenhum arquivo temporário" test -z "$(find "$L" -name '*.parcial')"
confere "--local: não usa age" registro_nao_tem "age "

# 4. --local com falha: nenhuma cópia apagada.
preparar
rm -f "$FALSOS_DIR/regras/docker"
falso_regra docker '*pg_dump*' 1
antes=$(find "$L" -name 'bendito-prod-*.dump' | sort)
echo extra > "$L/bendito-prod-20261130-100000.dump"
bash "$S" --local 2> "$tmp/erro"
rc=$?
confere "--local com falha: código 1" test "$rc" = 1
confere "--local com falha: as cópias continuam" bash -c "for f in $(tr '\n' ' ' <<<"$antes") $L/bendito-prod-20261130-100000.dump; do test -e \"\$f\" || exit 1; done"
confere "--local com falha: nenhum arquivo temporário" test -z "$(find "$L" -name '*.parcial')"

# 5. baixar-copia.sh
mkdir -p "$tmp/origem"
base=bendito-prod-20261227-220000
echo age-falso > "$tmp/origem/$base.dump.age"
echo age-falso > "$tmp/origem/$base.conferencia.age"
tar -c -f "$tmp/inteira.tar" -C "$tmp/origem" "$base.dump.age" "$base.conferencia.age"
tar -c -f "$tmp/incompleta.tar" -C "$tmp/origem" "$base.dump.age"
export BENDITO_VPS_SSH=conta-falsa@vps.invalid

baixar() {  # <pasta>
  echo "senha-sudo-falsa" | bash "$B" "$1" > "$tmp/saida" 2>&1
  RC=$?
}

preparar
falso_regra ssh '*' 0 "@$tmp/inteira.tar"
baixar "$tmp/destino"
confere "baixar: código 0" test "$RC" = 0
confere "baixar: mensagem" grep -qE "^Cópia baixada: $base \([0-9]+ bytes\)\.$" "$tmp/saida"
confere "baixar: os dois arquivos com 600" bash -c "test \$(stat -c %a '$tmp/destino/$base.dump.age') = 600 && test \$(stat -c %a '$tmp/destino/$base.conferencia.age') = 600"
confere "baixar: ssh com o endereço da variável e sudo -u deploy" registro_tem "ssh conta-falsa@vps.invalid sudo -S -p '' -u deploy /opt/bendito/bin/copia-seguranca.sh"
confere "baixar: a senha do sudo não vai na linha de comando" registro_nao_tem "senha-sudo-falsa"
confere "baixar: a senha do sudo não aparece na saída" bash -c "! grep -q senha-sudo-falsa '$tmp/saida'"
confere "baixar: nenhum arquivo temporário na pasta" test -z "$(find "$tmp/destino" -name '.baixando*')"
confere "baixar: nenhum endereço de VPS no roteiro" bash -c "! grep -qE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+|master@' '$B'"

preparar
falso_regra ssh '*' 0 "@$tmp/inteira.tar"
baixar "$tmp/destino"
confere "baixar na pasta com a mesma cópia: código 2" test "$RC" = 2
confere "baixar na pasta com a mesma cópia: mensagem" grep -qxF "A pasta já tem essa cópia. Use outra pasta." "$tmp/saida"

preparar
falso_regra ssh '*' 0 "@$tmp/incompleta.tar"
baixar "$tmp/destino2"
confere "tar incompleto: código 1" test "$RC" = 1
confere "tar incompleto: mensagem" grep -qxF "A cópia não chegou inteira. Nada foi guardado." "$tmp/saida"
confere "tar incompleto: nada guardado" test -z "$(ls -A "$tmp/destino2")"

preparar
falso_regra ssh '*' 255
baixar "$tmp/destino3"
confere "ssh falhou: código 1" test "$RC" = 1
confere "ssh falhou: nada guardado" test -z "$(ls -A "$tmp/destino3")"

preparar
unset BENDITO_VPS_SSH
baixar "$tmp/destino4"
confere "sem BENDITO_VPS_SSH: código 2" test "$RC" = 2
confere "sem BENDITO_VPS_SSH: ssh não chamado" registro_nao_tem "ssh"

terminar
