#!/usr/bin/env bash
# Teste da composição bendito-prod (spec 025, T023). Lê compose.yaml como texto e, quando o docker real existe, confere
# com "docker compose config".
# shellcheck disable=SC2016  # $ literais de propósito
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
C="$AQUI/../compose.yaml"

# Bloco de um serviço: da linha "  <nome>:" até o próximo serviço ou seção de topo.
bloco() {
  awk -v s="  $1:" '
    $0 == s { dentro = 1; next }
    dentro && (/^  [a-z]/ || /^[a-z]/) { dentro = 0 }
    dentro { print }
  ' "$C"
}
api=$(bloco bendito-api)
banco=$(bloco bendito-banco)

confere "nenhum ports:" bash -c "! grep -qE '^[[:space:]]*ports:' '$C'"
confere "nenhum network_mode" bash -c "! grep -q 'network_mode' '$C'"
confere "projeto bendito-prod" grep -q '^name: bendito-prod$' "$C"
confere "banco só na rede bendito_interna" bash -c "[ \"\$(grep -E '^[[:space:]]+- ' <<<'$banco' | grep -v ':')\" = '      - bendito_interna' ]"
confere "banco fora da sites_hospedados" bash -c "! grep -q 'sites_hospedados' <<<'$banco'"
confere "API nas duas redes" bash -c "grep -q -- '- bendito_interna' <<<'$api' && grep -q -- '- sites_hospedados' <<<'$api'"
confere "nenhuma rede bendito_borda" bash -c "! grep -q 'bendito_borda' '$C'"
confere "bendito_interna é internal" bash -c "awk '/^  bendito_interna:/{f=1;next} f&&/^  [a-z]/{f=0} f' '$C' | grep -q 'internal: true'"
confere "sites_hospedados é externa e com esse nome" bash -c "awk '/^  sites_hospedados:/{f=1;next} f&&/^  [a-z]/{f=0} f' '$C' | grep -q 'external: true' && awk '/^  sites_hospedados:/{f=1;next} f&&/^  [a-z]/{f=0} f' '$C' | grep -q 'name: sites_hospedados'"
confere "limites da API: 1g e 1.0" bash -c "grep -q 'mem_limit: 1g' <<<'$api' && grep -q 'cpus: 1.0' <<<'$api'"
confere "limites do banco: 512m e 0.5" bash -c "grep -q 'mem_limit: 512m' <<<'$banco' && grep -q 'cpus: 0.5' <<<'$banco'"
confere "restart unless-stopped nos dois" bash -c "grep -q 'restart: unless-stopped' <<<'$api' && grep -q 'restart: unless-stopped' <<<'$banco'"
confere "API pela variável IMAGEM_ATUAL" bash -c "grep -qE 'image: \\$\\{IMAGEM_ATUAL' <<<'$api'"
confere "banco postgres:17 por resumo" bash -c "grep -qE 'image: postgres:17@sha256:[0-9a-f]{64}$' <<<'$banco'"
confere "volume bendito_prod_banco no banco" bash -c "grep -q 'bendito_prod_banco:/var/lib/postgresql/data' <<<'$banco'"
confere "API sem volume" bash -c "! grep -q 'volumes:' <<<'$api'"
confere "env_file .env nos dois" bash -c "grep -q 'env_file: .env' <<<'$api' && grep -q 'env_file: .env' <<<'$banco'"
confere "nenhuma variável secreta escrita na composição" bash -c "! grep -qE 'PASSWORD|SENHA|HASH|environment:' '$C'"
confere "nenhum volume de outra composição" bash -c "! grep -qE 'external: true' <<<\"\$(awk '/^volumes:/{f=1} f' '$C')\""

if command -v docker > /dev/null 2>&1 && docker compose version > /dev/null 2>&1; then
  tmp=$(mktemp -d)
  cp "$C" "$tmp/compose.yaml"
  printf 'IMAGEM_ATUAL=ghcr.io/ramons02/bendito-delivary-api@sha256:%064d\nIMAGEM_ANTERIOR=\n' 0 > "$tmp/imagem.env"
  printf "DB_PASSWORD='senha-falsa\$1'\nPOSTGRES_PASSWORD='senha-falsa\$1'\nADMIN_SENHA_HASH='\$2b\$12\$falso'\n" > "$tmp/.env"
  confere "docker compose config sem erro" docker compose -p bendito-prod --env-file "$tmp/imagem.env" -f "$tmp/compose.yaml" config -q
  saida=$(docker compose -p bendito-prod --env-file "$tmp/imagem.env" -f "$tmp/compose.yaml" config 2>&1)
  confere "a imagem da API vem do imagem.env" grep -q "image: ghcr.io/ramons02/bendito-delivary-api@sha256:0000" <<<"$saida"
  confere "o valor com \$ do .env fica literal" grep -q 'ADMIN_SENHA_HASH: $$2b$$12$$falso' <<<"$saida"
  printf 'IMAGEM_ATUAL=\nIMAGEM_ANTERIOR=\n' > "$tmp/imagem.env"
  confere "sem publicação, o bendito-banco ainda sobe (composição válida)" docker compose -p bendito-prod --env-file "$tmp/imagem.env" -f "$tmp/compose.yaml" config -q
  rm -rf "$tmp"
else
  echo "aviso: docker compose ausente; conferência pelo docker compose config pulada."
fi

terminar
