#!/usr/bin/env bash
# Teste do vps/caddy.sh (spec 025), com um roteiro recarregar-caddy.sh falso e uma pasta temporária no lugar de
# /opt/caddy-sites.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/../../producao/testes/apoio/falsos.sh"
S="$AQUI/../caddy.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'falsos_limpar; rm -rf "$tmp"' EXIT
export BENDITO_CADDY_SITES="$tmp/sites"
export BENDITO_RECARREGAR_CADDY="$tmp/bin/recarregar-caddy.sh"
A="$BENDITO_CADDY_SITES/bendito.caddy"

# Roteiro falso: registra a chamada e sai com o código de $tmp/codigo-conferir (com --so-conferir) ou
# $tmp/codigo-recarregar (sem opção); sem o arquivo, sai com 0.
roteiro_falso() {
  mkdir -p "$tmp/bin"
  cat > "$BENDITO_RECARREGAR_CADDY" <<FALSO
#!/usr/bin/env bash
echo "recarregar-caddy \$*" >> "\$FALSOS_REGISTRO"
if [ "\${1:-}" = --so-conferir ]; then c=\$(cat "$tmp/codigo-conferir" 2>/dev/null || echo 0); else c=\$(cat "$tmp/codigo-recarregar" 2>/dev/null || echo 0); fi
exit "\$c"
FALSO
  chmod +x "$BENDITO_RECARREGAR_CADDY"
}
zerar() { falsos_zerar; rm -f "$tmp/codigo-conferir" "$tmp/codigo-recarregar"; }

# 0. O arquivo do site, dentro das regras do roteiro do Infra_vps.
O="$AQUI/../caddy/bendito.caddy"
L=$(sed -e 's/#.*$//' "$O")
confere "site no endereço da API" grep -qxF "91-90-80-167.sslip.io {" "$O"
confere "repasse para bendito-api:8080" grep -qF "reverse_proxy bendito-api:8080" "$O"
confere "cabeçalhos no próprio arquivo, sem import" bash -c "grep -qF 'Strict-Transport-Security' '$O' && grep -qF 'nosniff' '$O' && grep -qF -- '-Server' '$O' && ! grep -qE '^[[:space:]]*import' '$O'"
confere "sem optisw.com" bash -c "! grep -qi 'optisw\.com' <<<\"\$1\"" _ "$L"
confere "sem curinga nem endereço sem nome" bash -c "! grep -qE '^[[:space:]]*(:|\*|https?://[[:space:]]*\{)' <<<\"\$1\" && ! grep -qF '*' <<<\"\$1\"" _ "$L"
confere "sem diretiva proibida" bash -c "! grep -qE '^[[:space:]]*(root|file_server|templates|fs|log)([[:space:]]|\$|\{)' <<<\"\$1\"" _ "$L"
confere "sem pasta interna do Caddy" bash -c "! grep -qE '/certificado|/etc/caddy|(^|[[:space:]])/(data|config)(/|[[:space:]]|\$)' <<<\"\$1\"" _ "$L"

# 1. Sem o roteiro do Infra_vps: código 2, nada feito, nem com a pasta.
mkdir -p "$BENDITO_CADDY_SITES"
saida=$(bash "$S" 2>&1)
rc=$?
confere "sem o roteiro: código 2" test "$rc" = 2
confere "sem o roteiro: diz que o Caddy comum não está preparado" grep -qF "O Caddy comum ainda não está preparado" <<<"$saida"
confere "sem o roteiro: não grava o arquivo" test ! -e "$A"
confere "sem o roteiro: não chama o docker" registro_nao_tem "docker"
bash "$S" --desfazer > /dev/null 2>&1
confere "sem o roteiro, desfazer: código 2" test "$?" = 2

# 2. Com o roteiro e sem a pasta: código 2, nada feito.
roteiro_falso
rmdir "$BENDITO_CADDY_SITES"
saida=$(bash "$S" 2>&1)
rc=$?
confere "sem a pasta: código 2" test "$rc" = 2
confere "sem a pasta: mensagem" grep -qF "Falta a pasta $BENDITO_CADDY_SITES." <<<"$saida"
confere "sem a pasta: não chama o roteiro" registro_nao_tem "recarregar-caddy"

# 3. Instalar.
zerar
mkdir -p "$BENDITO_CADDY_SITES"
saida=$(bash "$S" 2>&1)
rc=$?
confere "instalar: código 0" test "$rc" = 0
confere "instalar: arquivo igual ao do repositório" diff -q "$O" "$A"
confere "instalar: 644" test "$(stat -c %a "$A")" = 644
confere "confere antes de recarregar" test "$(linha_de 'recarregar-caddy --so-conferir')" -lt "$(grep -nxF 'recarregar-caddy ' "$FALSOS_REGISTRO" | head -n 1 | cut -d: -f1)"
confere "duas chamadas ao roteiro" test "$(grep -c '^recarregar-caddy' "$FALSOS_REGISTRO")" = 2
confere "não chama o caddy direto" registro_nao_tem "docker exec"
confere "instalar: mensagem" grep -qF "Caddy recarregado." <<<"$saida"

# 4. Conferência recusada: o arquivo anterior volta e não recarrega.
zerar
echo "# anterior" > "$A"
echo 1 > "$tmp/codigo-conferir"
saida=$(bash "$S" 2>&1)
rc=$?
confere "conferência recusada: código 1" test "$rc" = 1
confere "conferência recusada: arquivo anterior de volta" grep -qxF "# anterior" "$A"
confere "conferência recusada: não recarrega" test "$(grep -c '^recarregar-caddy' "$FALSOS_REGISTRO")" = 1
confere "conferência recusada: mensagem" grep -qF "O arquivo anterior voltou" <<<"$saida"

# 5. Recarga recusada na primeira instalação: o arquivo sai.
zerar
rm -f "$A"
echo 1 > "$tmp/codigo-recarregar"
bash "$S" > /dev/null 2>&1
confere "recarga recusada: código 1" test "$?" = 1
confere "recarga recusada: sem arquivo, como antes" test ! -e "$A"

# 6. Desfazer.
zerar
bash "$S" > /dev/null 2>&1
zerar
saida=$(bash "$S" --desfazer 2>&1)
rc=$?
confere "desfazer: código 0" test "$rc" = 0
confere "desfazer: arquivo retirado" test ! -e "$A"
confere "desfazer: confere e recarrega" test "$(grep -c '^recarregar-caddy' "$FALSOS_REGISTRO")" = 2
confere "desfazer: mensagem" grep -qxF "Site do Bendito Fogão retirado e Caddy recarregado." <<<"$saida"

# 7. Desfazer recusado: o arquivo volta.
zerar
bash "$S" > /dev/null 2>&1
echo 1 > "$tmp/codigo-conferir"
bash "$S" --desfazer > /dev/null 2>&1
confere "desfazer recusado: código 1" test "$?" = 1
confere "desfazer recusado: arquivo de volta" diff -q "$O" "$A"

# 8. Opção desconhecida.
bash "$S" --outra > /dev/null 2>&1
confere "opção desconhecida: código 2" test "$?" = 2

terminar
