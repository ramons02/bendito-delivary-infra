#!/usr/bin/env bash
# Instala a produção do Bendito Fogão em /opt/bendito (spec 025, contrato da VPS). Rodado pelo responsável na VPS, como
# administrador (sudo), a partir de uma cópia da main do bendito-delivary-infra:
#   sudo producao/instalar.sh [--chave-publica <arquivo>]
#
# Copia a composição, os roteiros, a conferência e o modelo do .env, com os donos e as permissões do contrato. Cria
# conferencias.env e imagem.env só se não existirem. Nunca sobrescreve .env, conferencias.env nem imagem.env, e nunca
# apaga as cópias locais.
#
# A chave pública age não fica no repositório (que é público): o responsável a gera no computador dele e a leva junto
# (vps/README.md, item 3). Com --chave-publica, o arquivo é conferido (precisa começar com age1) e gravado em
# copia/chave-publica.age.txt. Sem a opção, a que já está na VPS fica; se não houver nenhuma, só aparece um aviso.
# Códigos: 0 instalado; 2 uso inválido ou chave recusada, sem instalar nada.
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
USO="Uso: producao/instalar.sh [--chave-publica <arquivo>]"

chave=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --chave-publica)
      if [ -z "${2:-}" ]; then echo "$USO" >&2; exit 2; fi
      chave=$2
      shift 2
      ;;
    *) echo "$USO" >&2; exit 2 ;;
  esac
done
if [ -n "$chave" ]; then
  if [ ! -f "$chave" ]; then
    echo "Não achei o arquivo da chave pública: $chave. Nada foi instalado." >&2
    exit 2
  fi
  if grep -q 'AGE-SECRET-KEY' "$chave" || [ "$(grep -c . "$chave")" != 1 ] || ! grep -qE '^age1[0-9a-z]+$' "$chave"; then
    echo "A chave pública precisa ser uma única linha começando com age1 (de age-keygen -y). Nada foi instalado." >&2
    exit 2
  fi
fi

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

if [ -n "$chave" ]; then
  install -m 644 "$chave" "$COPIA/chave-publica.age.txt"
  dono root "$COPIA/chave-publica.age.txt"
elif [ -f "$COPIA/chave-publica.age.txt" ]; then
  preservados+=("copia/chave-publica.age.txt")
else
  echo "Aviso: falta a chave pública age (--chave-publica <arquivo>). A cópia de segurança só funciona depois dela." >&2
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
