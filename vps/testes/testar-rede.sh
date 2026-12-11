#!/usr/bin/env bash
# Teste do vps/rede.sh (spec 025, decisão D4), com docker falso. O roteiro só confere: nunca cria, liga nem apaga.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/../../producao/testes/apoio/falsos.sh"
S="$AQUI/../rede.sh"
falsos_preparar
trap 'falsos_limpar' EXIT

so_leitura() {
  confere "$1: não cria rede" registro_nao_tem "network create"
  confere "$1: não liga contêiner" registro_nao_tem "network connect"
  confere "$1: não apaga rede" registro_nao_tem "network rm"
  confere "$1: não recria o caddy" registro_nao_tem "docker compose"
}

# 1. Tudo certo: a rede existe e o Caddy está nela.
falso_regra docker 'network inspect sites_hospedados --format {{.Driver}}*' 0 'bridge internal=false'
falso_regra docker 'network inspect sites_hospedados --format {{range*' 0 'caddy bendito-api '
falso_regra docker 'inspect caddy --format*' 0 'rede_homol rede_prod sites_hospedados '
saida=$(bash "$S" 2>&1)
rc=$?
confere "certo: código 0" test "$rc" = 0
confere "certo: mensagem" grep -qxF "A rede sites_hospedados existe e o caddy está nela." <<<"$saida"
confere "certo: mostra a rede" grep -qxF "Rede: bridge internal=false" <<<"$saida"
so_leitura "certo"

# 2. Sem a rede: código 2 e pede o passo do Infra_vps.
falsos_zerar
falso_regra docker 'network inspect sites_hospedados' 1 ''
saida=$(bash "$S" 2>&1)
rc=$?
confere "sem rede: código 2" test "$rc" = 2
confere "sem rede: diz o que falta" grep -qF "A rede sites_hospedados não existe." <<<"$saida"
confere "sem rede: pede o passo do Infra_vps" grep -qF "Falta o passo do Infra_vps" <<<"$saida"
so_leitura "sem rede"

# 3. Sem o contêiner do Caddy: código 2.
falsos_zerar
falso_regra docker 'inspect caddy*' 1 ''
saida=$(bash "$S" 2>&1)
rc=$?
confere "sem caddy: código 2" test "$rc" = 2
confere "sem caddy: mensagem" grep -qF "Não achei o contêiner caddy." <<<"$saida"
so_leitura "sem caddy"

# 4. Caddy fora da rede (ainda não recriado): código 2, sem ligar nada.
falsos_zerar
falso_regra docker 'inspect caddy --format*' 0 'rede_homol rede_prod '
saida=$(bash "$S" 2>&1)
rc=$?
confere "caddy fora: código 2" test "$rc" = 2
confere "caddy fora: mensagem" grep -qF "O caddy não está na rede sites_hospedados (redes dele: rede_homol rede_prod)." <<<"$saida"
confere "caddy fora: pede o passo do Infra_vps" grep -qF "Falta o passo do Infra_vps" <<<"$saida"
so_leitura "caddy fora"

# 5. Opções: o antigo --desfazer não existe mais.
bash "$S" --desfazer > /dev/null 2>&1
confere "--desfazer: código 2" test "$?" = 2
bash "$S" --outra > /dev/null 2>&1
confere "opção desconhecida: código 2" test "$?" = 2

terminar
