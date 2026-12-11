#!/usr/bin/env bash
# Baixa uma cópia de segurança da produção para a máquina do responsável (spec 025, contrato da VPS).
#
# Uso:  BENDITO_VPS_SSH=<conta>@<endereço da VPS> producao/baixar-copia.sh <pasta>
#
# A conta de administrador e o endereço da VPS vêm só da variável BENDITO_VPS_SSH, nunca do repositório. O roteiro pede
# sem eco a senha do sudo na VPS (Enter vazio se o sudo não pedir senha), chama por SSH o copia-seguranca.sh como deploy
# e extrai o tar na pasta, com 600. A cópia chega já cifrada com a chave pública age da produção.
#
# Códigos: 0 cópia baixada; 1 a cópia não chegou inteira, nada guardado; 2 uso inválido ou a pasta já tem essa cópia.
set -euo pipefail
COMANDO_REMOTO="sudo -S -p '' -u deploy /opt/bendito/bin/copia-seguranca.sh"

if [ "$#" -ne 1 ]; then
  echo "Uso: BENDITO_VPS_SSH=<conta>@<endereço> baixar-copia.sh <pasta>" >&2
  exit 2
fi
if [ -z "${BENDITO_VPS_SSH:-}" ]; then
  echo "Defina BENDITO_VPS_SSH com a sua conta de administrador na VPS (conta@endereço)." >&2
  exit 2
fi
pasta=$1
mkdir -p "$pasta"
umask 077
TMP=$(mktemp -d -p "$pasta" .baixando.XXXXXX)
trap 'rm -rf "$TMP"' EXIT

nao_chegou() {
  echo "A cópia não chegou inteira. Nada foi guardado." >&2
  exit 1
}

read -rsp "Senha do sudo na VPS (não aparece; Enter vazio se não pedir): " senha || true
echo >&2

# shellcheck disable=SC2029  # o comando remoto é fixo e vai inteiro para a VPS de propósito
if ! printf '%s\n' "$senha" | ssh "$BENDITO_VPS_SSH" "$COMANDO_REMOTO" > "$TMP/copia.tar"; then
  nao_chegou
fi
unset senha

mkdir "$TMP/extraida"
tar -x -f "$TMP/copia.tar" -C "$TMP/extraida" 2>/dev/null || nao_chegou

dump=$(find "$TMP/extraida" -maxdepth 1 -type f -name 'bendito-prod-*.dump.age' -printf '%f\n')
[ "$(printf '%s\n' "$dump" | grep -c .)" = 1 ] || nao_chegou
base=${dump%.dump.age}
[ -s "$TMP/extraida/$base.dump.age" ] && [ -s "$TMP/extraida/$base.conferencia.age" ] || nao_chegou

if [ -e "$pasta/$base.dump.age" ] || [ -e "$pasta/$base.conferencia.age" ]; then
  echo "A pasta já tem essa cópia. Use outra pasta." >&2
  exit 2
fi

for arquivo in "$base.dump.age" "$base.conferencia.age"; do
  chmod 600 "$TMP/extraida/$arquivo"
  mv "$TMP/extraida/$arquivo" "$pasta/$arquivo"
done
echo "Cópia baixada: $base ($(stat -c %s "$pasta/$base.dump.age") bytes)."
