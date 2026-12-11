#!/usr/bin/env bash
# Teste do vps/rede.sh (spec 025), com docker falso.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/../../producao/testes/apoio/falsos.sh"
S="$AQUI/../rede.sh"
falsos_preparar
trap 'falsos_limpar' EXIT

# 1. Primeira vez: a rede não existe e o Caddy não está nela.
falso_regra docker 'network inspect bendito_borda' 1 '' 1
falso_regra docker 'inspect caddy --format*' 0 'rede_homol rede_prod ' 1
falso_regra docker 'inspect caddy --format*' 0 'bendito_borda rede_homol rede_prod '
falso_regra docker 'network inspect bendito_borda --format*' 0 'bridge internal=false'
saida=$(bash "$S" 2>&1)
rc=$?
confere "primeira vez: código 0" test "$rc" = 0
confere "cria a rede" registro_tem "docker network create bendito_borda"
confere "liga o caddy sem recriar" registro_tem "docker network connect bendito_borda caddy"
confere "não recria o caddy" registro_nao_tem "docker compose"
confere "não para o caddy" registro_nao_tem "docker stop"
confere "mostra a rede" grep -qxF "Rede: bridge internal=false" <<<"$saida"

# 2. De novo: nada muda.
falsos_zerar
falso_regra docker 'inspect caddy --format*' 0 'bendito_borda rede_homol '
falso_regra docker 'network inspect bendito_borda --format*' 0 'bridge internal=false'
saida=$(bash "$S" 2>&1)
rc=$?
confere "de novo: código 0" test "$rc" = 0
confere "de novo: não cria" registro_nao_tem "network create"
confere "de novo: não liga" registro_nao_tem "network connect"
confere "de novo: avisa que já existe" grep -qxF "A rede bendito_borda já existe." <<<"$saida"

# 3. Sem o contêiner do Caddy: código 2, nada feito.
falsos_zerar
falso_regra docker 'inspect caddy' 1 ''
bash "$S" > /dev/null 2>&1
confere "sem caddy: código 2" test "$?" = 2
confere "sem caddy: não cria a rede" registro_nao_tem "network create"

# 4. Falha ao ligar: código 1.
falsos_zerar
falso_regra docker 'inspect caddy --format*' 0 'rede_homol '
falso_regra docker 'network connect*' 1 ''
bash "$S" > /dev/null 2>&1
confere "falha ao ligar: código 1" test "$?" = 1

# 5. Desfazer com a bendito-api na rede: recusa.
falsos_zerar
falso_regra docker 'network inspect bendito_borda --format*' 0 'caddy bendito-api '
saida=$(bash "$S" --desfazer 2>&1)
rc=$?
confere "desfazer em uso: código 2" test "$rc" = 2
confere "desfazer em uso: diz quem está" grep -qF "ainda tem: bendito-api." <<<"$saida"
confere "desfazer em uso: não apaga" registro_nao_tem "network rm"

# 6. Desfazer com só o Caddy.
falsos_zerar
falso_regra docker 'network inspect bendito_borda --format*' 0 'caddy '
falso_regra docker 'inspect caddy --format*' 0 'bendito_borda rede_homol '
saida=$(bash "$S" --desfazer 2>&1)
rc=$?
confere "desfazer: código 0" test "$rc" = 0
confere "desfazer: desliga o caddy antes de apagar" test "$(linha_de 'network disconnect bendito_borda caddy')" -lt "$(linha_de 'network rm bendito_borda')"
confere "desfazer: mensagem" grep -qxF "Rede bendito_borda retirada." <<<"$saida"

# 7. Opção desconhecida.
bash "$S" --outra > /dev/null 2>&1
confere "opção desconhecida: código 2" test "$?" = 2

terminar
