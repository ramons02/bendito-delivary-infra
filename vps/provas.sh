#!/usr/bin/env bash
# Provas da produção do Bendito Fogão na VPS (spec 025). Somente leitura: não muda nada.
#
# Uso:  sudo vps/provas.sh --na-vps
#           na VPS: a rede sites_hospedados (genérica, do Infra_vps, decisão D4) tem o Caddy e, do Bendito, só a
#           bendito-api, nunca o banco; o bendito-banco está só na bendito_interna, que é internal e tem só o banco e a
#           API; da sites_hospedados, nenhum contêiner da VPS fora dela resolve pelo nome nem responde pelo IP; limites
#           de memória e de processador, sem portas publicadas; uso de memória da VPS abaixo de 50%.
#           Os outros sistemas hospedados ligam a API deles à mesma rede, por desenho: aparecem como "aviso:", não erro.
#       vps/provas.sh --de-fora <nome> [<endereço>...]
#           na máquina do responsável: http leva a https com 308; certificado do nome, emitido por Let's Encrypt ou
#           ZeroSSL; portas 22, 80 e 443 abertas e 5432 e 8080 fechadas, no nome e em cada endereço a mais (o IPv6).
#
# Saída: uma linha "ok:" ou "ERRO:" por prova e "PROVAS OK" (código 0) ou "PROVAS COM ERRO: <n>" (código 1).
# Código 2: uso inválido.
set -uo pipefail
ERROS=0
ok() { echo "ok:   $1"; }
erro() { echo "ERRO: $1"; ERROS=$((ERROS + 1)); }
prova() {  # <descrição> <comando...>
  local descricao=$1
  shift
  if "$@"; then ok "$descricao"; else erro "$descricao"; fi
}
so_tem() {  # <lista> <permitidos...>: cada item da lista está entre os permitidos
  local item lista=$1
  shift
  for item in $lista; do
    case " $* " in *" $item "*) ;; *) return 1 ;; esac
  done
}
porta_fechada() { ! nc -zw3 "$1" "$2"; }
tem() { case " $1 " in *" $2 "*) return 0 ;; *) return 1 ;; esac; }
nao_tem() { ! tem "$1" "$2"; }

na_vps() {
  local sites bendito_nos_sites redes_banco interna internal hospedados outros nome ips="" saida
  sites=$(docker network inspect sites_hospedados --format '{{range .Containers}}{{.Name}} {{end}}' 2>/dev/null)
  prova "sites_hospedados tem o caddy" tem "$sites" caddy
  prova "sites_hospedados tem a bendito-api" tem "$sites" bendito-api
  bendito_nos_sites=$(tr ' ' '\n' <<<"$sites" | grep -x 'bendito-.*' | tr '\n' ' ')
  prova "do Bendito, só a bendito-api na sites_hospedados ($bendito_nos_sites)" so_tem "$bendito_nos_sites" bendito-api
  prova "bendito-banco fora da sites_hospedados" nao_tem "$sites" bendito-banco
  redes_banco=$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' bendito-banco 2>/dev/null)
  prova "bendito-banco só na bendito_interna (${redes_banco% })" test "${redes_banco% }" = bendito_interna
  internal=$(docker network inspect bendito_interna --format '{{.Internal}}' 2>/dev/null)
  interna=$(docker network inspect bendito_interna --format '{{range .Containers}}{{.Name}} {{end}}' 2>/dev/null)
  prova "bendito_interna é internal" test "$internal" = true
  prova "bendito_interna só com bendito-banco e bendito-api ($interna)" so_tem "$interna" bendito-banco bendito-api

  hospedados=$(tr ' ' '\n' <<<"$sites" | grep -v -x -e caddy -e 'bendito-.*' -e '' | tr '\n' ' ')
  [ -z "$hospedados" ] || echo "aviso: também na sites_hospedados, por desenho (API de outro sistema hospedado): ${hospedados% }"
  outros=$(docker ps --format '{{.Names}}' | grep -v -x -e caddy -e 'bendito-.*' | tr '\n' ' ')
  for nome in $hospedados; do
    outros=$(tr ' ' '\n' <<<"$outros" | grep -v -x -e "$nome" -e '' | tr '\n' ' ')
  done
  for nome in $outros; do
    ips+="$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' "$nome") "
  done
  # Um contêiner descartável na sites_hospedados tenta achar os de fora dela pelo nome e pelo IP.
  saida=$(docker run --rm --network sites_hospedados --memory 64m -e NOMES="$outros" -e IPS="$ips" busybox:1.37 sh -c '
    for n in $NOMES; do nslookup "$n" > /dev/null 2>&1 && echo "ERRO: resolve $n" || echo "ok:   não resolve $n"; done
    for i in $IPS; do for p in 80 443 5432 8080; do
      nc -zw2 "$i" "$p" && echo "ERRO: alcança $i:$p" || echo "ok:   não alcança $i:$p"; done; done
    nc -zw3 caddy 443 && echo "ok:   o caddy responde na sites_hospedados" || echo "ERRO: o caddy não responde na sites_hospedados"
    nslookup bendito-banco > /dev/null 2>&1 && echo "ERRO: resolve bendito-banco" || echo "ok:   não resolve bendito-banco"')
  printf '%s\n' "$saida"
  ERROS=$((ERROS + $(grep -c '^ERRO:' <<<"$saida")))

  local esperado atual
  for esperado in "/bendito-api mem=1073741824 cpu=1000000000 portas=map[]" "/bendito-banco mem=536870912 cpu=500000000 portas=map[]"; do
    nome=${esperado%% *}
    atual=$(docker inspect "${nome#/}" --format '{{.Name}} mem={{.HostConfig.Memory}} cpu={{.HostConfig.NanoCpus}} portas={{.HostConfig.PortBindings}}' 2>/dev/null)
    prova "limites e portas de ${nome#/} ($atual)" test "$atual" = "$esperado"
  done
  local total usada
  read -r total usada < <(free -m | awk '/^Mem:/ {print $2, $3}')
  prova "memória usada ${usada:-?} de ${total:-?} MB, abaixo de 50%" test "$(( ${usada:-100} * 100 / ${total:-1} ))" -lt 50
  docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}\t{{.MemPerc}}\t{{.CPUPerc}}'
}

de_fora() {
  local nome=$1 cabecalho codigo certificado endereco porta
  shift
  cabecalho=$(curl -sI --max-time 10 "http://$nome/api/v1/marca" 2>/dev/null | tr -d '\r')
  prova "http responde 308" grep -q '^HTTP/[0-9.]* 308' <<<"$cabecalho"
  prova "http leva a https://$nome/api/v1/marca" grep -qi "^location: https://$nome/api/v1/marca$" <<<"$cabecalho"
  codigo=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "https://$nome/" 2>/dev/null)
  prova "https responde sem erro de certificado ($codigo)" test "${codigo:-000}" != 000
  certificado=$(openssl s_client -connect "$nome:443" -servername "$nome" < /dev/null 2>/dev/null \
    | openssl x509 -noout -subject -issuer -ext subjectAltName 2>/dev/null)
  printf '%s\n' "$certificado"
  prova "certificado com o nome $nome" grep -qF "DNS:$nome" <<<"$certificado"
  prova "emissor Let's Encrypt ou ZeroSSL" grep -qiE "^issuer=.*(Let's Encrypt|ZeroSSL)" <<<"$certificado"
  for endereco in "$nome" "$@"; do
    for porta in 22 80 443; do
      prova "porta $porta aberta em $endereco" nc -zw3 "$endereco" "$porta"
    done
    for porta in 5432 8080; do
      prova "porta $porta fechada em $endereco" porta_fechada "$endereco" "$porta"
    done
  done
}

case "${1:-}" in
  --na-vps) na_vps ;;
  --de-fora)
    if [ -z "${2:-}" ]; then echo "Uso: vps/provas.sh --de-fora <nome> [<endereço>...]" >&2; exit 2; fi
    shift
    de_fora "$@"
    ;;
  *) echo "Uso: vps/provas.sh --na-vps | --de-fora <nome> [<endereço>...]" >&2; exit 2 ;;
esac
if [ "$ERROS" = 0 ]; then
  echo "PROVAS OK"
else
  echo "PROVAS COM ERRO: $ERROS"
  exit 1
fi
