#!/usr/bin/env bash
# Rede de borda do Bendito Fogão na VPS (spec 025). Rodado pelo responsável na VPS, como administrador (sudo).
#
# Uso:  sudo vps/rede.sh              cria a rede bendito_borda, se faltar, e liga nela o contêiner do Caddy comum, sem
#                                     recriá-lo e sem queda. Pode ser rodado de novo: o que já existe fica como está.
#       sudo vps/rede.sh --desfazer   desliga o Caddy da rede e apaga a rede, só se nela não houver outro contêiner.
#
# Na rede ficam só o Caddy e a bendito-api. Variável: BENDITO_CADDY (nome do contêiner do Caddy, padrão caddy).
# Códigos: 0 feito; 1 falha do Docker; 2 uso inválido, Caddy inexistente ou rede ainda em uso.
set -uo pipefail
REDE=bendito_borda
CADDY=${BENDITO_CADDY:-caddy}

redes_do_caddy() {
  docker inspect "$CADDY" --format '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}'
}
caddy_na_rede() {
  case " $(redes_do_caddy) " in *" $REDE "*) return 0 ;; *) return 1 ;; esac
}
rede_existe() {
  docker network inspect "$REDE" > /dev/null 2>&1
}

case "${1:-}" in
  "")
    if ! docker inspect "$CADDY" > /dev/null 2>&1; then
      echo "Não achei o contêiner $CADDY. Nada foi feito." >&2
      exit 2
    fi
    if rede_existe; then
      echo "A rede $REDE já existe."
    elif docker network create "$REDE" > /dev/null; then
      echo "Rede $REDE criada."
    else
      echo "A rede $REDE não foi criada." >&2
      exit 1
    fi
    if caddy_na_rede; then
      echo "O $CADDY já está na rede $REDE."
    elif docker network connect "$REDE" "$CADDY"; then
      echo "O $CADDY entrou na rede $REDE, sem recriar."
    else
      echo "O $CADDY não entrou na rede $REDE." >&2
      exit 1
    fi
    echo "Rede: $(docker network inspect "$REDE" --format '{{.Driver}} internal={{.Internal}}')"
    echo "Redes do $CADDY: $(redes_do_caddy)"
    ;;
  --desfazer)
    if ! rede_existe; then
      echo "A rede $REDE não existe. Nada a desfazer."
      exit 0
    fi
    outros=$(docker network inspect "$REDE" --format '{{range .Containers}}{{.Name}} {{end}}' | tr ' ' '\n' | grep -v -x -e "$CADDY" -e '' | tr '\n' ' ')
    if [ -n "$outros" ]; then
      echo "A rede $REDE ainda tem: ${outros% }. Pare a composição bendito-prod antes." >&2
      exit 2
    fi
    if caddy_na_rede && ! docker network disconnect "$REDE" "$CADDY"; then
      echo "O $CADDY não saiu da rede $REDE." >&2
      exit 1
    fi
    if ! docker network rm "$REDE" > /dev/null; then
      echo "A rede $REDE não foi apagada." >&2
      exit 1
    fi
    echo "Rede $REDE retirada."
    ;;
  *)
    echo "Uso: vps/rede.sh [--desfazer]" >&2
    exit 2
    ;;
esac
