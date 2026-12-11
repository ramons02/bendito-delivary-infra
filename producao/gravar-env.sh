#!/usr/bin/env bash
# Grava o /opt/bendito/prod/.env da produção (spec 025, contrato da VPS). Rodado pelo responsável na VPS, como
# administrador (sudo), depois do instalar.sh.
#
# Uso:  gravar-env.sh                            pede DB_PASSWORD (duas vezes) e ADMIN_SENHA_HASH sem eco e grava o .env
#       gravar-env.sh --remover-contas-iniciais  retira ADMIN_USUARIO e ADMIN_SENHA_HASH do .env, sem tocar as outras linhas
#
# Os valores não secretos vêm do modelo env/producao.env.example. DB_PASSWORD vale também para POSTGRES_PASSWORD. Nenhum
# valor secreto aparece na saída: só os nomes gravados.
#
# Variáveis para os testes: BENDITO_RAIZ (padrão /opt/bendito), BENDITO_MODELO_ENV (o modelo) e BENDITO_DONO (padrão
# deploy; o dono só é trocado quando o roteiro roda como root).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/comum.sh
. "$AQUI/comum.sh"
ENV_ARQ="$PROD/.env"
DONO=${BENDITO_DONO:-deploy}

modelo_padrao() {
  if [ -f "$AQUI/../env/producao.env.example" ]; then
    printf '%s' "$AQUI/../env/producao.env.example"
  else
    printf '%s' "$PROD/producao.env.example"
  fi
}
MODELO=${BENDITO_MODELO_ENV:-$(modelo_padrao)}

ajustar_dono() {
  if [ "$(id -u)" = 0 ]; then
    chown "$DONO:$DONO" "$1"
  fi
}

# Linha NOME=valor do env_file. Valor com $, # ou crase vai entre aspas simples, para o Compose não interpretar.
linha_env() {
  if [[ "$2" == *[\$\#\`]* ]]; then
    printf "%s='%s'\n" "$1" "$2"
  else
    printf '%s=%s\n' "$1" "$2"
  fi
}

remover_contas_iniciais() {
  if [ ! -f "$ENV_ARQ" ]; then
    echo "Não há .env em $PROD. Nada foi alterado." >&2
    exit 2
  fi
  local tmp
  tmp=$(mktemp "$PROD/.env.XXXXXX")
  chmod 600 "$tmp"
  grep -vE '^(ADMIN_USUARIO|ADMIN_SENHA_HASH)=' "$ENV_ARQ" > "$tmp" || true
  ajustar_dono "$tmp"
  mv "$tmp" "$ENV_ARQ"
  echo "Contas iniciais retiradas do .env."
}

pedir_segredo() {
  local valor
  read -rsp "$1 (não aparece): " valor || true
  echo >&2
  RESPOSTA=$valor
}

gravar() {
  if [ ! -r "$MODELO" ]; then
    echo "Falta o modelo $MODELO. Nada foi gravado." >&2
    exit 2
  fi
  pedir_segredo "DB_PASSWORD"
  local senha=$RESPOSTA
  pedir_segredo "DB_PASSWORD de novo"
  local senha2=$RESPOSTA
  pedir_segredo "ADMIN_SENHA_HASH (resumo BCrypt)"
  local resumo=$RESPOSTA

  if [ -z "$senha" ] || [[ "$senha" == troque* ]] || [[ "$senha" == *[[:space:]\'\"]* ]]; then
    echo "A senha do banco está vazia, é o valor de exemplo ou tem espaço ou aspas. Nada foi gravado." >&2
    exit 2
  fi
  if [ "$senha" != "$senha2" ]; then
    echo "As duas senhas do banco não conferem. Nada foi gravado." >&2
    exit 2
  fi
  if [ "${#resumo}" -ne 60 ] || ! [[ "$resumo" =~ ^\$2[aby]\$ ]]; then
    echo "O resumo precisa ser BCrypt, com 60 caracteres." >&2
    exit 2
  fi

  mkdir -p "$PROD"
  local nome valor nomes=()
  tmp=$(mktemp "$PROD/.env.XXXXXX")
  chmod 600 "$tmp"
  trap 'rm -f "$tmp"' EXIT
  {
    echo "# Produção do Bendito Fogão. Gravado pelo gravar-env.sh; não edite à mão."
    while IFS= read -r linha || [ -n "$linha" ]; do
      [[ "$linha" =~ ^([A-Z][A-Z0-9_]*)=(.*)$ ]] || continue
      nome=${BASH_REMATCH[1]}
      valor=${BASH_REMATCH[2]}
      case "$nome" in
        DB_PASSWORD | POSTGRES_PASSWORD) valor=$senha ;;
        ADMIN_SENHA_HASH) valor=$resumo ;;
      esac
      linha_env "$nome" "$valor"
      nomes+=("$nome")
    done < "$MODELO"
  } > "$tmp"
  if grep -q 'troque' "$tmp"; then
    echo "O modelo tem um valor de exemplo numa variável que não é pedida. Nada foi gravado." >&2
    exit 2
  fi
  ajustar_dono "$tmp"
  mv "$tmp" "$ENV_ARQ"
  trap - EXIT
  echo "Gravado $ENV_ARQ (600) com: ${nomes[*]}."
}

case "${1:-}" in
  "") gravar ;;
  --remover-contas-iniciais) remover_contas_iniciais ;;
  *)
    echo "Uso: gravar-env.sh [--remover-contas-iniciais]" >&2
    exit 2
    ;;
esac
