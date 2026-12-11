#!/usr/bin/env bash
# Conferência da rede sites_hospedados na VPS (spec 025, decisão D4). Somente leitura: não cria rede nem mexe no Caddy.
#
# Uso:  sudo vps/rede.sh   confere que a rede externa sites_hospedados existe e que o contêiner do Caddy comum está nela.
#
# A rede é genérica e é do Infra_vps: criada uma vez lá, com o Caddy sempre nela. O Bendito só liga a ela a bendito-api,
# pela composição bendito-prod. Se faltar algo, o passo é do lado do Infra_vps (item 2 do vps/README.md), não daqui.
# Rodar antes de subir a composição evita o "network sites_hospedados not found" do docker compose.
#
# Variável: BENDITO_CADDY (nome do contêiner do Caddy, padrão caddy).
# Códigos: 0 tudo certo; 2 uso inválido, rede ausente, Caddy ausente ou Caddy fora da rede.
set -uo pipefail
REDE=sites_hospedados
CADDY=${BENDITO_CADDY:-caddy}
PASSO="Falta o passo do Infra_vps (item 2 do vps/README.md): criar a rede $REDE e recriar o Caddy nela, numa janela calma."

if [ "$#" -gt 0 ]; then
  echo "Uso: vps/rede.sh (sem opções; só confere, não há nada a desfazer)" >&2
  exit 2
fi
if ! docker network inspect "$REDE" > /dev/null 2>&1; then
  echo "A rede $REDE não existe. $PASSO" >&2
  exit 2
fi
if ! redes=$(docker inspect "$CADDY" --format '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' 2>/dev/null); then
  echo "Não achei o contêiner $CADDY. $PASSO" >&2
  exit 2
fi
case " $redes " in
  *" $REDE "*) ;;
  *)
    echo "O $CADDY não está na rede $REDE (redes dele: ${redes% }). $PASSO" >&2
    exit 2
    ;;
esac
echo "A rede $REDE existe e o $CADDY está nela."
echo "Rede: $(docker network inspect "$REDE" --format '{{.Driver}} internal={{.Internal}}')"
echo "Na rede: $(docker network inspect "$REDE" --format '{{range .Containers}}{{.Name}} {{end}}')"
