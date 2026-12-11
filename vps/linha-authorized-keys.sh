#!/usr/bin/env bash
# Gera a linha da chave de publicação para o authorized_keys da conta deploy (spec 025). Roda no computador do
# responsável, que tem a chave; nenhuma chave fica neste repositório, que é público.
#
# Uso:  vps/linha-authorized-keys.sh ~/bendito-publicacao.pub > /tmp/authorized_keys.bendito
#
# Lê a chave pública do arquivo e imprime uma linha:
#   command="/opt/bendito/bin/publicar.sh",restrict ssh-ed25519 <chave> bendito-publicacao
# O comentário é sempre bendito-publicacao, que é por onde a volta do item 6.1 do vps/README.md acha a linha.
# Recusa arquivo que não seja uma única chave pública ssh-ed25519, e recusa na hora qualquer coisa com "PRIVATE KEY".
# Códigos: 0 linha impressa; 2 uso inválido ou chave recusada, sem imprimir nada na saída padrão.
set -uo pipefail
COMANDO='command="/opt/bendito/bin/publicar.sh",restrict'

if [ "$#" != 1 ]; then
  echo "Uso: vps/linha-authorized-keys.sh <chave pública ssh-ed25519 (.pub)>" >&2
  exit 2
fi
arquivo=$1
if [ ! -f "$arquivo" ]; then
  echo "Não achei o arquivo $arquivo." >&2
  exit 2
fi
if grep -q 'PRIVATE KEY' "$arquivo"; then
  echo "O arquivo $arquivo é uma chave PRIVADA. Use o .pub. Nada foi impresso." >&2
  exit 2
fi
if [ "$(grep -c . "$arquivo")" != 1 ]; then
  echo "O arquivo $arquivo precisa ter uma única linha, a chave pública ssh-ed25519." >&2
  exit 2
fi
read -r tipo corpo _ < "$arquivo"
if [ "$tipo" != ssh-ed25519 ] || ! [[ "$corpo" =~ ^AAAAC3NzaC1lZDI1NTE5[A-Za-z0-9+/]+=*$ ]]; then
  echo "O arquivo $arquivo não é uma chave pública ssh-ed25519." >&2
  exit 2
fi
if command -v ssh-keygen > /dev/null 2>&1 && ! ssh-keygen -l -f "$arquivo" > /dev/null 2>&1; then
  echo "O ssh-keygen não reconhece $arquivo como chave pública." >&2
  exit 2
fi
printf '%s ssh-ed25519 %s bendito-publicacao\n' "$COMANDO" "$corpo"
