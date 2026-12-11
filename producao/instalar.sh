#!/usr/bin/env bash
# Instala a produção do Bendito Fogão em /opt/bendito (spec 025, contrato da VPS). Rodado pelo responsável na VPS, como
# administrador (sudo), a partir de uma cópia da main do bendito-delivary-infra:
#   sudo producao/instalar.sh
#
# Copia a composição, os roteiros, a conferência, o modelo do .env e a chave pública age, com os donos e as permissões do
# contrato. Cria conferencias.env e imagem.env só se não existirem. Nunca sobrescreve .env, conferencias.env nem
# imagem.env, e nunca apaga as cópias locais.
#
# Variáveis para os testes: BENDITO_RAIZ (padrão /opt/bendito) e BENDITO_DONO (padrão deploy; os donos só são trocados
# quando o roteiro roda como root).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=${BENDITO_RAIZ:-/opt/bendito}
DONO=${BENDITO_DONO:-deploy}
PROD="$RAIZ/prod"
BIN="$RAIZ/bin"
COPIA="$RAIZ/copia"
LOCAIS="$RAIZ/copias-locais"
ROTEIROS="comum.sh publicar.sh copia-seguranca.sh gravar-env.sh restaurar-producao.sh restaurar-teste.sh"

e_root() { [ "$(id -u)" = 0 ]; }
dono() {  # <dono> <arquivo ou pasta>
  if e_root; then
    chown "$1:$1" "$2"
  fi
}

mkdir -p "$PROD" "$BIN" "$COPIA"
chmod 755 "$RAIZ" "$PROD" "$BIN" "$COPIA"

preservados=()
for nome in .env conferencias.env imagem.env; do
  if [ -e "$PROD/$nome" ]; then
    preservados+=("$nome")
  fi
done

install -m 644 "$AQUI/compose.yaml" "$PROD/compose.yaml"
dono root "$PROD/compose.yaml"
install -m 644 "$AQUI/../env/producao.env.example" "$PROD/producao.env.example"
dono root "$PROD/producao.env.example"

for roteiro in $ROTEIROS; do
  install -m 755 "$AQUI/$roteiro" "$BIN/$roteiro"
  dono root "$BIN/$roteiro"
done
install -m 644 "$AQUI/conferir-contagens.sql" "$BIN/conferir-contagens.sql"
dono root "$BIN/conferir-contagens.sql"

if [ -f "$AQUI/chave-publica.age.txt" ]; then
  install -m 644 "$AQUI/chave-publica.age.txt" "$COPIA/chave-publica.age.txt"
  dono root "$COPIA/chave-publica.age.txt"
else
  echo "Aviso: falta producao/chave-publica.age.txt. A cópia de segurança só funciona depois dela." >&2
fi

if [ ! -e "$PROD/conferencias.env" ]; then
  install -m 644 "$AQUI/conferencias.env.example" "$PROD/conferencias.env"
  dono root "$PROD/conferencias.env"
fi

if [ ! -e "$PROD/imagem.env" ]; then
  printf 'IMAGEM_ATUAL=\nIMAGEM_ANTERIOR=\n' > "$PROD/imagem.env"
  chmod 644 "$PROD/imagem.env"
  dono "$DONO" "$PROD/imagem.env"
fi

if [ ! -e "$PROD/.trava" ]; then
  : > "$PROD/.trava"
  chmod 644 "$PROD/.trava"
  dono "$DONO" "$PROD/.trava"
fi

if [ -d "$LOCAIS" ]; then
  quantas=$(find "$LOCAIS" -maxdepth 1 -type f -name 'bendito-prod-*.dump' | wc -l)
  preservados+=("copias-locais/ (cópias: $quantas)")
else
  mkdir -p "$LOCAIS"
fi
chmod 700 "$LOCAIS"
dono "$DONO" "$LOCAIS"

if [ "${#preservados[@]}" -eq 0 ]; then
  lista="nenhum"
else
  lista=$(printf '%s, ' "${preservados[@]}")
  lista=${lista%, }
fi
echo "Instalado. Arquivos preservados: $lista."
