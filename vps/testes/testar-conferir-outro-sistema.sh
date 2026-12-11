#!/usr/bin/env bash
# Teste do vps/conferir-outro-sistema.sh (spec 025), com curl falso.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/../../producao/testes/apoio/falsos.sh"
S="$AQUI/../conferir-outro-sistema.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'falsos_limpar; rm -rf "$tmp"' EXIT
export BENDITO_RAIZ="$tmp/opt/bendito"
unset CONFERIR_OUTRO_SISTEMA

# 1. Pela variável: todos respondem.
falso_regra curl '*https://um.exemplo/*' 0 '200'
falso_regra curl '*https://dois.exemplo/*' 0 '302'
saida=$(CONFERIR_OUTRO_SISTEMA="https://um.exemplo/ https://dois.exemplo/" bash "$S" 2>&1)
rc=$?
confere "variável, todos respondem: código 0" test "$rc" = 0
confere "linha de cada endereço" grep -qxF "OK    302 https://dois.exemplo/" <<<"$saida"
confere "fecha com OUTRO SISTEMA OK" grep -qxF "OUTRO SISTEMA OK" <<<"$saida"
confere "curl com tempo máximo de 10 s" registro_tem "--max-time 10 https://um.exemplo/"

# 2. Um endereço fora (500) e um sem resposta (000).
falsos_zerar
falso_regra curl '*https://um.exemplo/*' 0 '500'
falso_regra curl '*https://dois.exemplo/*' 7 '000'
saida=$(CONFERIR_OUTRO_SISTEMA="https://um.exemplo/ https://dois.exemplo/" bash "$S" 2>&1)
rc=$?
confere "dois fora: código 1" test "$rc" = 1
confere "conta os dois fora" grep -qxF "OUTRO SISTEMA FORA: 2 endereço(s)" <<<"$saida"
confere "mostra o código 500" grep -qxF "FALHA 500 https://um.exemplo/" <<<"$saida"

# 3. Pelo arquivo informado.
falsos_zerar
echo 'CONFERIR_OUTRO_SISTEMA="https://tres.exemplo/"' > "$tmp/conf.env"
falso_regra curl '*https://tres.exemplo/*' 0 '204'
saida=$(bash "$S" "$tmp/conf.env" 2>&1)
confere "arquivo informado: lê a lista" grep -qxF "OK    204 https://tres.exemplo/" <<<"$saida"

# 4. Sem variável nem arquivo: usa o conferencias.env da instalação, se existir.
falsos_zerar
mkdir -p "$BENDITO_RAIZ/prod"
echo 'CONFERIR_OUTRO_SISTEMA=https://quatro.exemplo/' > "$BENDITO_RAIZ/prod/conferencias.env"
falso_regra curl '*' 0 '200'
saida=$(bash "$S" 2>&1)
confere "instalação: lê o conferencias.env da VPS" grep -qxF "OK    200 https://quatro.exemplo/" <<<"$saida"

# 5. Sem instalação: usa o modelo do repositório.
falsos_zerar
rm -rf "$BENDITO_RAIZ"
falso_regra curl '*' 0 '200'
saida=$(bash "$S" 2>&1)
modelo=$(grep '^CONFERIR_OUTRO_SISTEMA=' "$AQUI/../../producao/conferencias.env.example" | cut -d= -f2 | cut -d' ' -f1)
confere "modelo: confere o primeiro endereço do modelo" grep -qF "OK    200 $modelo" <<<"$saida"

# 6. Arquivo inexistente e lista vazia: código 2.
bash "$S" "$tmp/nao-existe.env" > /dev/null 2>&1
confere "arquivo inexistente: código 2" test "$?" = 2
echo 'CONFERIR_OUTRO_SISTEMA=' > "$tmp/vazio.env"
bash "$S" "$tmp/vazio.env" > /dev/null 2>&1
confere "lista vazia: código 2" test "$?" = 2

terminar
