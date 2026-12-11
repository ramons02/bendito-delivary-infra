#!/usr/bin/env bash
# Roda todos os testes da produção e da pasta vps/ (spec 025) e termina com falha se algum falhar.
# Uso: producao/testes/rodar-testes.sh
# O testar-conferencia.sh usa o Docker de verdade, com a imagem de BENDITO_TESTE_IMAGEM_POSTGRES (padrão postgres:17).
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
falharam=()
for teste in "$AQUI"/testar-*.sh "$AQUI"/../../vps/testes/testar-*.sh; do
  echo "== $(basename "$teste")"
  if ! bash "$teste" < /dev/null; then
    falharam+=("$(basename "$teste")")
  fi
done
echo
if [ "${#falharam[@]}" -gt 0 ]; then
  echo "Falharam: ${falharam[*]}"
  exit 1
fi
echo "Todos os testes passaram."
