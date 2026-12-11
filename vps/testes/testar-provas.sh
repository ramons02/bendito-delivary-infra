#!/usr/bin/env bash
# Teste do vps/provas.sh (spec 025), com docker, free, curl, openssl e nc falsos.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/../../producao/testes/apoio/falsos.sh"
S="$AQUI/../provas.sh"
falsos_preparar
falso_escrever free
falso_escrever openssl
falso_escrever nc
trap 'falsos_limpar' EXIT

vps_certa() {
  falso_regra docker 'network inspect sites_hospedados *' 0 'caddy bendito-api api_outro '
  falso_regra docker 'inspect -f * bendito-banco' 0 'bendito_interna '
  falso_regra docker 'network inspect bendito_interna *Internal*' 0 'true'
  falso_regra docker 'network inspect bendito_interna *' 0 'bendito-banco bendito-api '
  falso_regra docker 'ps *' 0 'caddy\nbendito-api\nbendito-banco\nbanco_outro\napi_outro\n'
  falso_regra docker 'inspect -f * banco_outro' 0 '172.20.0.5 '
  falso_regra docker 'run *busybox*' 0 'ok:   não resolve banco_outro\nok:   não alcança 172.20.0.5:5432\nok:   o caddy responde na sites_hospedados\nok:   não resolve bendito-banco\n'
  falso_regra docker 'inspect bendito-api *' 0 '/bendito-api mem=1073741824 cpu=1000000000 portas=map[]'
  falso_regra docker 'inspect bendito-banco *' 0 '/bendito-banco mem=536870912 cpu=500000000 portas=map[]'
  falso_regra free '*' 0 '              total  used\nMem:           8000  2400\n'
}

# 1. Na VPS, tudo certo.
vps_certa
saida=$(bash "$S" --na-vps 2>&1)
rc=$?
confere "na VPS certa: código 0" test "$rc" = 0
confere "na VPS certa: PROVAS OK" grep -qxF "PROVAS OK" <<<"$saida"
confere "procura o outro contêiner pelo nome" registro_tem "NOMES=banco_outro "
confere "procura o outro contêiner pelo IP" registro_tem "IPS=172.20.0.5 "
confere "o contêiner de prova roda na sites_hospedados" registro_tem "--network sites_hospedados"
confere "a API de outro sistema hospedado vira aviso" grep -qxF "aviso: também na sites_hospedados, por desenho (API de outro sistema hospedado): api_outro" <<<"$saida"
confere "não procura a API hospedada como de fora" bash -c "! grep -F 'NOMES=' \"\$FALSOS_REGISTRO\" | grep -qF api_outro"
confere "não procura o próprio Bendito nem o caddy" registro_nao_tem "NOMES=caddy"

# 2. Na VPS, com problemas: banco na sites_hospedados e em outra rede, nome resolvido, limite errado, memória alta.
falsos_zerar
falso_regra docker 'network inspect sites_hospedados *' 0 'caddy bendito-api bendito-banco '
falso_regra docker 'inspect -f * bendito-banco' 0 'bendito_interna sites_hospedados '
falso_regra docker 'run *busybox*' 0 'ERRO: resolve banco_outro\nok:   o caddy responde na sites_hospedados\n'
falso_regra docker 'inspect bendito-api *' 0 '/bendito-api mem=0 cpu=0 portas=map[8080/tcp:[{ 8080}]]'
falso_regra free '*' 0 'Mem:           8000  6000\n'
vps_certa
saida=$(bash "$S" --na-vps 2>&1)
rc=$?
confere "na VPS errada: código 1" test "$rc" = 1
confere "banco na sites_hospedados: só a API do Bendito" grep -qF "ERRO: do Bendito, só a bendito-api na sites_hospedados" <<<"$saida"
confere "banco na sites_hospedados: erro próprio" grep -qxF "ERRO: bendito-banco fora da sites_hospedados" <<<"$saida"
confere "banco em outra rede" grep -qF "ERRO: bendito-banco só na bendito_interna" <<<"$saida"
confere "nome resolvido conta como erro" grep -qxF "ERRO: resolve banco_outro" <<<"$saida"
confere "limite errado" grep -qF "ERRO: limites e portas de bendito-api" <<<"$saida"
confere "memória acima de 50%" grep -qF "ERRO: memória usada 6000 de 8000 MB" <<<"$saida"
confere "conta 6 erros" grep -qxF "PROVAS COM ERRO: 6" <<<"$saida"

# 3. De fora, tudo certo, com um endereço a mais.
falsos_zerar
falso_regra curl '-sI*' 0 'HTTP/1.1 308 Permanent Redirect\r\nLocation: https://n.exemplo/api/v1/marca\r\n'
falso_regra curl '*https://n.exemplo/*' 0 '502'
falso_regra openssl 'x509*' 0 "subject=CN=n.exemplo\nissuer=C=US, O=Let's Encrypt, CN=R11\nX509v3 Subject Alternative Name:\n    DNS:n.exemplo\n"
falso_regra nc '* 5432' 1 ''
falso_regra nc '* 8080' 1 ''
saida=$(bash "$S" --de-fora n.exemplo 2001:db8::1 2>&1)
rc=$?
confere "de fora certo: código 0" test "$rc" = 0
confere "de fora certo: PROVAS OK" grep -qxF "PROVAS OK" <<<"$saida"
confere "portas no endereço a mais" registro_tem "nc -zw3 2001:db8::1 443"
confere "certificado pelo nome" registro_tem "openssl s_client -connect n.exemplo:443 -servername n.exemplo"

# 4. De fora, com problemas: sem 308, emissor desconhecido, 5432 aberta.
falsos_zerar
falso_regra curl '-sI*' 0 'HTTP/1.1 200 OK\r\n'
falso_regra curl '*https://n.exemplo/*' 0 '000'
falso_regra openssl 'x509*' 0 'issuer=CN=Outro\n'
falso_regra nc '* 8080' 1 ''
saida=$(bash "$S" --de-fora n.exemplo 2>&1)
rc=$?
confere "de fora errado: código 1" test "$rc" = 1
confere "sem 308" grep -qxF "ERRO: http responde 308" <<<"$saida"
confere "emissor desconhecido" grep -qxF "ERRO: emissor Let's Encrypt ou ZeroSSL" <<<"$saida"
confere "5432 aberta" grep -qxF "ERRO: porta 5432 fechada em n.exemplo" <<<"$saida"

# 5. Uso inválido.
bash "$S" > /dev/null 2>&1
confere "sem opção: código 2" test "$?" = 2
bash "$S" --de-fora > /dev/null 2>&1
confere "de fora sem nome: código 2" test "$?" = 2

terminar
