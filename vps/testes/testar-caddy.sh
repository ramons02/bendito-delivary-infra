#!/usr/bin/env bash
# Teste do vps/caddy.sh (spec 025), com docker falso e uma pasta temporária no lugar de /opt/caddy-sites.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/../../producao/testes/apoio/falsos.sh"
S="$AQUI/../caddy.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'falsos_limpar; rm -rf "$tmp"' EXIT
export BENDITO_CADDY_SITES="$tmp/sites"
A="$BENDITO_CADDY_SITES/bendito.caddy"

# 0. O arquivo do site.
O="$AQUI/../caddy/bendito.caddy"
confere "site no endereço da API" grep -qxF "91-90-80-167.sslip.io {" "$O"
confere "repasse para bendito-api:8080" grep -qF "reverse_proxy bendito-api:8080" "$O"
confere "cabeçalhos no próprio arquivo, sem import" bash -c "grep -qF 'Strict-Transport-Security' '$O' && grep -qF 'nosniff' '$O' && grep -qF -- '-Server' '$O' && ! grep -qE '^[[:space:]]*import' '$O'"

# 1. Sem a pasta dos sites: código 2, nada feito.
bash "$S" > /dev/null 2>&1
confere "sem a pasta: código 2" test "$?" = 2
confere "sem a pasta: não chama o caddy" registro_nao_tem "docker exec"

# 2. Instalar.
mkdir -p "$BENDITO_CADDY_SITES"
saida=$(bash "$S" 2>&1)
rc=$?
confere "instalar: código 0" test "$rc" = 0
confere "instalar: arquivo igual ao do repositório" diff -q "$O" "$A"
confere "instalar: 644" test "$(stat -c %a "$A")" = 644
confere "valida antes de recarregar" test "$(linha_de 'caddy validate')" -lt "$(linha_de 'caddy reload')"
confere "valida o Caddyfile do contêiner" registro_tem "docker exec caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile"
confere "instalar: mensagem" grep -qF "Caddy recarregado." <<<"$saida"

# 3. Validação recusada: o arquivo anterior volta e não recarrega.
falsos_zerar
echo "# anterior" > "$A"
falso_regra docker '*caddy validate*' 1 ''
bash "$S" > /dev/null 2>&1
confere "validação recusada: código 1" test "$?" = 1
confere "validação recusada: arquivo anterior de volta" grep -qxF "# anterior" "$A"
confere "validação recusada: não recarrega" registro_nao_tem "caddy reload"

# 4. Recarga recusada na primeira instalação: o arquivo sai.
falsos_zerar
rm -f "$A"
falso_regra docker '*caddy reload*' 1 ''
bash "$S" > /dev/null 2>&1
confere "recarga recusada: código 1" test "$?" = 1
confere "recarga recusada: sem arquivo, como antes" test ! -e "$A"

# 5. Desfazer.
falsos_zerar
bash "$S" > /dev/null 2>&1
saida=$(bash "$S" --desfazer 2>&1)
rc=$?
confere "desfazer: código 0" test "$rc" = 0
confere "desfazer: arquivo retirado" test ! -e "$A"
confere "desfazer: mensagem" grep -qxF "Site do Bendito Fogão retirado e Caddy recarregado." <<<"$saida"

# 6. Opção desconhecida.
bash "$S" --outra > /dev/null 2>&1
confere "opção desconhecida: código 2" test "$?" = 2

terminar
