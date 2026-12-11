#!/usr/bin/env bash
# Teste do vps/linha-authorized-keys.sh (spec 025), com chaves geradas na hora num diretório temporário.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/../../producao/testes/apoio/falsos.sh"
S="$AQUI/../linha-authorized-keys.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if ! command -v ssh-keygen > /dev/null 2>&1; then
  echo "aviso: ssh-keygen ausente; teste pulado."
  terminar
  exit
fi
ssh-keygen -q -t ed25519 -N '' -C qualquer-comentario -f "$tmp/ed" > /dev/null
ssh-keygen -q -t rsa -b 2048 -N '' -f "$tmp/rsa" > /dev/null
corpo=$(cut -d' ' -f2 "$tmp/ed.pub")

# 1. Chave pública ed25519: a linha completa, com o comentário fixo.
saida=$(bash "$S" "$tmp/ed.pub" 2> "$tmp/erro")
rc=$?
confere "pública: código 0" test "$rc" = 0
confere "pública: linha completa" test "$saida" = "command=\"/opt/bendito/bin/publicar.sh\",restrict ssh-ed25519 $corpo bendito-publicacao"
confere "pública: uma linha só" test "$(wc -l <<<"$saida")" = 1
confere "pública: o ssh-keygen lê a linha gerada" bash -c "ssh-keygen -l -f /dev/stdin <<<\"\$1\" > /dev/null" _ "$saida"

# 2. Recusas: nada na saída padrão e código 2.
recusa() {  # <descrição> <arquivo> [texto esperado no erro]
  local out
  out=$(bash "$S" "$2" 2> "$tmp/erro")
  confere "$1: código 2" test "$?" = 2
  confere "$1: nada impresso" test -z "$out"
  if [ -n "${3:-}" ]; then confere "$1: mensagem" grep -qF "$3" "$tmp/erro"; fi
}
recusa "privada" "$tmp/ed" "chave PRIVADA"
{ cat "$tmp/ed.pub"; cat "$tmp/ed"; } > "$tmp/misturado"
recusa "pública com privada junto" "$tmp/misturado" "chave PRIVADA"
recusa "rsa" "$tmp/rsa.pub" "não é uma chave pública ssh-ed25519"
{ cat "$tmp/ed.pub"; cat "$tmp/ed.pub"; } > "$tmp/duas"
recusa "duas linhas" "$tmp/duas" "uma única linha"
echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5textofalso bendito-publicacao" > "$tmp/falsa"
recusa "corpo inválido" "$tmp/falsa"
recusa "arquivo inexistente" "$tmp/nao-existe" "Não achei"
bash "$S" > /dev/null 2>&1
confere "sem argumento: código 2" test "$?" = 2

terminar
