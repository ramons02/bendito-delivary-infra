#!/usr/bin/env bash
# Teste do gravar-env.sh (spec 025, T025), com valores FALSOS e uma raiz temporária no lugar de /opt/bendito.
# shellcheck disable=SC2016  # $ literais de propósito
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../gravar-env.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export BENDITO_RAIZ="$tmp/raiz"
E="$BENDITO_RAIZ/prod/.env"
SENHA='senha-falsa-$dolar-0123456789'
# Resumo FALSO no formato BCrypt: o prefixo e 53 letras "f".
RESUMO="\$2b\$12\$$(printf 'f%.0s' $(seq 53))"

roda() { bash "$S" "$@"; }

# 1. Gravação com sucesso.
printf '%s\n' "$SENHA" "$SENHA" "$RESUMO" | roda > "$tmp/saida" 2>&1
rc=$?
confere "código 0 (rc=$rc)" test "$rc" = 0
confere ".env com 600" test "$(stat -c %a "$E" 2>/dev/null)" = 600
for v in DB_URL DB_USER DB_PASSWORD CORS_ORIGENS TZ SESSAO_COOKIE_SEGURO ADMIN_USUARIO ADMIN_SENHA_HASH POSTGRES_DB POSTGRES_USER POSTGRES_PASSWORD; do
  confere ".env tem $v" grep -q "^$v=" "$E"
done
confere "DB_URL aponta para o bendito-banco" grep -qx 'DB_URL=jdbc:postgresql://bendito-banco:5432/bendito_fogao' "$E"
confere "CORS_ORIGENS só com a tela da produção" grep -qx 'CORS_ORIGENS=https://bendito-fogao.vercel.app' "$E"
confere "SESSAO_COOKIE_SEGURO=true" grep -qx 'SESSAO_COOKIE_SEGURO=true' "$E"
confere "sem VITE_API_URL" bash -c "! grep -q '^VITE_API_URL' '$E'"
db=$(grep '^DB_PASSWORD=' "$E" | cut -d= -f2-)
pg=$(grep '^POSTGRES_PASSWORD=' "$E" | cut -d= -f2-)
confere "DB_PASSWORD igual a POSTGRES_PASSWORD" test "$db" = "$pg"
confere "senha com \$ entre aspas simples" grep -qxF "DB_PASSWORD='$SENHA'" "$E"
confere "resumo gravado entre aspas simples" grep -qxF "ADMIN_SENHA_HASH='$RESUMO'" "$E"
confere "nenhum valor de exemplo" bash -c "! grep -q troque '$E'"
confere "a saída não mostra a senha" bash -c "! grep -q 'senha-falsa' '$tmp/saida'"
confere "a saída não mostra o resumo" bash -c "! grep -q 'ffffffffff' '$tmp/saida'"
confere "a saída mostra os nomes" grep -q 'ADMIN_SENHA_HASH' "$tmp/saida"

# 2. Recusas, nada gravado.
recusa() {  # <descrição> <mensagem esperada> <entrada...>
  local descricao=$1 esperado=$2
  shift 2
  rm -rf "$BENDITO_RAIZ"
  local msg rc
  msg=$(printf '%s\n' "$@" | roda 2>&1)
  rc=$?
  if [ "$rc" = 2 ] && grep -qF -- "$esperado" <<<"$msg" && [ ! -e "$E" ]; then
    ok "recusa: $descricao"
  else
    falha "recusa: $descricao (rc=$rc, $msg)"
  fi
}
recusa "resumo curto" "O resumo precisa ser BCrypt, com 60 caracteres." "$SENHA" "$SENHA" '$2b$12$curto'
recusa "resumo sem prefixo BCrypt" "O resumo precisa ser BCrypt, com 60 caracteres." "$SENHA" "$SENHA" "x${RESUMO:1}"
recusa "senha repetida diferente" "não conferem" "$SENHA" "outra-senha-0123456789" "$RESUMO"
recusa "senha vazia" "vazia" "" "" "$RESUMO"
recusa "senha de exemplo" "exemplo" "troque-esta-senha" "troque-esta-senha" "$RESUMO"

# 3. --remover-contas-iniciais sem tocar as outras linhas.
rm -rf "$BENDITO_RAIZ"
printf '%s\n' "$SENHA" "$SENHA" "$RESUMO" | roda > /dev/null 2>&1
grep -vE '^(ADMIN_USUARIO|ADMIN_SENHA_HASH)=' "$E" > "$tmp/esperado"
msg=$(roda --remover-contas-iniciais 2>&1)
rc=$?
confere "--remover-contas-iniciais: código 0" test "$rc" = 0
confere "--remover-contas-iniciais: mensagem" grep -qxF "Contas iniciais retiradas do .env." <<<"$msg"
confere "--remover-contas-iniciais: sem ADMIN_USUARIO nem ADMIN_SENHA_HASH" bash -c "! grep -qE '^ADMIN_(USUARIO|SENHA_HASH)=' '$E'"
confere "--remover-contas-iniciais: as outras linhas iguais" diff -q "$tmp/esperado" "$E"
confere "--remover-contas-iniciais: continua 600" test "$(stat -c %a "$E")" = 600
rm -f "$E"
msg=$(roda --remover-contas-iniciais 2>&1)
confere "--remover-contas-iniciais sem .env: código 2" test "$?" = 2

terminar
