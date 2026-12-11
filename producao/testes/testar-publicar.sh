#!/usr/bin/env bash
# Teste do publicar.sh (spec 025, T029), com docker, curl e a cópia local falsos e uma raiz temporária.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../publicar.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; falsos_limpar' EXIT
export BENDITO_RAIZ="$tmp/raiz" BENDITO_ESPERA_API=0 BENDITO_INTERVALO=0
P="$BENDITO_RAIZ/prod"
IMG=ghcr.io/ramons02/bendito-delivary-api
A="$IMG@sha256:$(printf 'a%.0s' $(seq 64))"
B="$IMG@sha256:$(printf 'b%.0s' $(seq 64))"
C="$IMG@sha256:$(printf 'c%.0s' $(seq 64))"
D="$IMG@sha256:$(printf 'd%.0s' $(seq 64))"

# Cópia local falsa: registra a chamada e sai com FALSO_COPIA_RC.
cat > "$tmp/copia-falsa.sh" <<'EOF'
#!/usr/bin/env bash
echo "copia-seguranca $*" >> "$FALSOS_REGISTRO"
exit "${FALSO_COPIA_RC:-0}"
EOF
chmod +x "$tmp/copia-falsa.sh"
export BENDITO_COPIA_SEGURANCA="$tmp/copia-falsa.sh"

preparar() {  # <IMAGEM_ATUAL> [IMAGEM_ANTERIOR]
  falsos_zerar
  unset FALSO_COPIA_RC SSH_ORIGINAL_COMMAND
  mkdir -p "$P"
  printf 'IMAGEM_ATUAL=%s\nIMAGEM_ANTERIOR=%s\n' "$1" "${2:-}" > "$P/imagem.env"
  printf 'CONFERIR_API=https://teste.invalid/api/v1/marca\nCONFERIR_OUTRO_SISTEMA=https://outro.invalid https://outro2.invalid\n' > "$P/conferencias.env"
  : > "$P/.trava"
  falso_regra docker '*image inspect*' 0 'abc1234\n'
}
api_ok() { falso_regra curl '*/api/v1/marca' 0 200; }
api_fora() { falso_regra curl '*/api/v1/marca' 0 500; }
outro_ok() { falso_regra curl '*outro*' 0 200; }
roda() { bash "$S" "$@" > "$tmp/saida" 2>&1; RC=$?; }
saida_tem() { grep -qF -- "$1" "$tmp/saida"; }
saida_nao_tem() { ! grep -qF -- "$1" "$tmp/saida"; }
atual() { grep '^IMAGEM_ATUAL=' "$P/imagem.env" | cut -d= -f2-; }
anterior() { grep '^IMAGEM_ANTERIOR=' "$P/imagem.env" | cut -d= -f2-; }

# 1. Publicação com sucesso.
preparar "$A"
api_ok
outro_ok
roda "$B"
confere "sucesso: código 0 (rc=$RC)" test "$RC" = 0
confere "sucesso: linha Publicado com o resumo e o commit" saida_tem "Publicado: sha256:$(printf 'b%.0s' $(seq 64)) (commit abc1234)."
confere "sucesso: IMAGEM_ATUAL é a nova" test "$(atual)" = "$B"
confere "sucesso: IMAGEM_ANTERIOR é a de antes" test "$(anterior)" = "$A"
confere "sucesso: imagem baixada pelo resumo" registro_tem "docker pull --quiet $B"
confere "sucesso: composição chamada pela forma única" registro_tem "docker compose -p bendito-prod --env-file $P/imagem.env -f $P/compose.yaml up -d bendito-api"
copia=$(linha_de "copia-seguranca --local")
pull=$(linha_de "docker pull")
subida=$(linha_de "up -d bendito-api")
confere "sucesso: a cópia local vem depois do download e antes da troca" test "$pull" -gt 0 -a "$copia" -gt "$pull" -a "$subida" -gt "$copia"
confere "sucesso: outro sistema conferido antes e depois" test "$(grep -c 'outro.invalid' "$FALSOS_REGISTRO")" -ge 2

# 2. Recusa de :latest, sem chamar o docker.
preparar "$A"
roda "$IMG:latest"
confere ":latest: código 2" test "$RC" = 2
confere ":latest: mensagem" saida_tem "Informe a imagem pelo resumo sha256."
confere ":latest: docker não chamado" registro_nao_tem "docker"

# 3. Pedido por SSH_ORIGINAL_COMMAND.
preparar "$A"
api_ok
outro_ok
SSH_ORIGINAL_COMMAND="publicar $B" roda
confere "SSH_ORIGINAL_COMMAND aceito: código 0" test "$RC" = 0
preparar "$A"
SSH_ORIGINAL_COMMAND="rm -rf /opt/bendito" roda
confere "SSH_ORIGINAL_COMMAND com outro texto: código 2" test "$RC" = 2
confere "SSH_ORIGINAL_COMMAND com outro texto: nada chamado" test ! -s "$FALSOS_REGISTRO"
SSH_ORIGINAL_COMMAND="publicar $B; reboot" roda
confere "SSH_ORIGINAL_COMMAND com comando a mais: código 2" test "$RC" = 2

# 4. Outro sistema fora antes: nada feito.
preparar "$A"
api_ok
falso_regra curl '*outro2*' 0 000
outro_ok
roda "$B"
confere "outro fora antes: código 3" test "$RC" = 3
confere "outro fora antes: mensagem" saida_tem "O outro sistema não respondeu. Nada foi feito."
confere "outro fora antes: docker não chamado" registro_nao_tem "docker"
confere "outro fora antes: imagem.env igual" test "$(atual)" = "$A"

# 5. Imagem que não baixa: sem cópia e sem troca.
preparar "$A"
api_ok
outro_ok
falso_regra docker 'pull*' 1
roda "$B"
confere "imagem não baixa: código 1" test "$RC" = 1
confere "imagem não baixa: sem cópia" registro_nao_tem "copia-seguranca"
confere "imagem não baixa: sem troca" registro_nao_tem "up -d"
confere "imagem não baixa: imagem.env igual" test "$(atual)" = "$A"

# 6. Cópia de antes da publicação falha: nada trocado.
preparar "$A"
api_ok
outro_ok
export FALSO_COPIA_RC=1
roda "$B"
unset FALSO_COPIA_RC
confere "cópia falha: código 6" test "$RC" = 6
confere "cópia falha: mensagem" saida_tem "A cópia antes da publicação falhou. Nada foi trocado."
confere "cópia falha: sem troca" registro_nao_tem "up -d"
confere "cópia falha: imagem.env igual" test "$(atual)" = "$A"

# 7. API sem resposta: volta à anterior.
preparar "$A"
api_fora
outro_ok
roda "$B"
confere "API sem resposta: código 4" test "$RC" = 4
confere "API sem resposta: mensagem" saida_tem "A versão nova não respondeu. A anterior voltou."
confere "API sem resposta: IMAGEM_ATUAL volta à anterior" test "$(atual)" = "$A"
confere "API sem resposta: a anterior sobe de novo" test "$(grep -c 'up -d bendito-api' "$FALSOS_REGISTRO")" = 2
confere "API sem resposta: a cópia local foi feita" registro_tem "copia-seguranca --local"

# 8. Outro sistema fora depois: volta à anterior.
preparar "$A"
api_ok
falso_regra curl '*outro2*' 0 200 1
falso_regra curl '*outro2*' 0 000
outro_ok
roda "$B"
confere "outro fora depois: código 5" test "$RC" = 5
confere "outro fora depois: mensagem" saida_tem "O outro sistema parou de responder. A anterior voltou."
confere "outro fora depois: IMAGEM_ATUAL volta à anterior" test "$(atual)" = "$A"

# 9. Primeira publicação, sem anterior: API parada.
preparar ""
api_fora
outro_ok
roda "$B"
confere "primeira sem resposta: código 4" test "$RC" = 4
confere "primeira sem resposta: API parada" registro_tem "stop bendito-api"
confere "primeira sem resposta: IMAGEM_ATUAL vazia" test -z "$(atual)"
confere "primeira sem resposta: mensagem" saida_tem "A versão nova não respondeu. Não há versão anterior: a API ficou parada."
confere "primeira sem resposta: não diz que voltou" saida_nao_tem "A anterior voltou."

# 9b. A mesma imagem de novo (job repetido), sem anterior, sem resposta: API parada, sem dizer que voltou.
preparar "$B"
api_fora
outro_ok
roda "$B"
confere "repetida sem anterior: código 4" test "$RC" = 4
confere "repetida sem anterior: API parada" registro_tem "stop bendito-api"
confere "repetida sem anterior: mensagem" saida_tem "A versão nova não respondeu. Não há versão anterior: a API ficou parada."
confere "repetida sem anterior: IMAGEM_ATUAL igual" test "$(atual)" = "$B"

# 10. A mesma imagem de novo (job repetido) sem resposta: volta à anterior dela.
preparar "$B" "$A"
api_fora
outro_ok
roda "$B"
confere "mesma imagem sem resposta: código 4" test "$RC" = 4
confere "mesma imagem sem resposta: IMAGEM_ATUAL volta à anterior" test "$(atual)" = "$A"
preparar "$B" "$A"
api_ok
outro_ok
roda "$B"
confere "mesma imagem com sucesso: IMAGEM_ANTERIOR mantida" test "$(anterior)" = "$A"

# 11. A API responde depois de algumas tentativas.
preparar "$A"
falso_regra curl '*/api/v1/marca' 0 502 2
api_ok
outro_ok
BENDITO_ESPERA_API=2 BENDITO_INTERVALO=1 roda "$B"
confere "API responde na terceira tentativa: código 0" test "$RC" = 0
confere "API conferida três vezes" test "$(grep -c 'api/v1/marca' "$FALSOS_REGISTRO")" = 3

# 12. Limpeza das imagens antigas depois do sucesso: só as do repositório da API, fora a atual e a anterior.
preparar "$C"
api_ok
outro_ok
falso_regra docker '*image ls*' 0 "$A\n$B\n$C\n$D\n$IMG@<none>\n$C\n"
roda "$B"
confere "limpeza: código 0 (rc=$RC)" test "$RC" = 0
confere "limpeza: lista só o repositório da API" registro_tem "docker image ls --digests --format {{.Repository}}@{{.Digest}} $IMG"
confere "limpeza: depois da troca e das conferências" test "$(linha_de "image ls")" -gt "$(linha_de "up -d bendito-api")"
confere "limpeza: remove a antiga A" registro_tem "docker image rm $A"
confere "limpeza: remove a antiga D" registro_tem "docker image rm $D"
confere "limpeza: guarda a atual B" registro_nao_tem "docker image rm $B"
confere "limpeza: guarda a anterior C" registro_nao_tem "docker image rm $C"
confere "limpeza: nada sem resumo removido" registro_nao_tem "<none>"
confere "limpeza: duas remoções, sem forçar" test "$(grep -c '^docker image rm ' "$FALSOS_REGISTRO")" = 2 -a "$(grep -c 'rm -f\|--force' "$FALSOS_REGISTRO")" = 0

# 13. Remoção que falha: aviso, publicação vale.
preparar "$C"
api_ok
outro_ok
falso_regra docker '*image ls*' 0 "$A\n$B\n$C\n"
falso_regra docker 'image rm*' 1
roda "$B"
confere "remoção falha: código 0 (rc=$RC)" test "$RC" = 0
confere "remoção falha: aviso" saida_tem "Imagem antiga não removida: $A."
confere "remoção falha: Publicado" saida_tem "Publicado: sha256:"

# 14. Listagem que falha: aviso, publicação vale.
preparar "$C"
api_ok
outro_ok
falso_regra docker '*image ls*' 1
roda "$B"
confere "listagem falha: código 0 (rc=$RC)" test "$RC" = 0
confere "listagem falha: aviso" saida_tem "A limpeza das imagens antigas falhou. A publicação vale."
confere "listagem falha: nada removido" registro_nao_tem "image rm"

# 15. Publicação que volta à anterior não limpa imagens.
preparar "$C" "$A"
api_fora
outro_ok
falso_regra docker '*image ls*' 0 "$A\n$B\n$C\n"
roda "$B"
confere "sem sucesso: código 4" test "$RC" = 4
confere "sem sucesso: nenhuma limpeza" registro_nao_tem "image ls"

# 16. Nenhuma limpeza global do Docker.
confere "sem prune no roteiro" bash -c "! grep -n 'prune' '$S'"

# 17. Nenhum comando recria ou esvazia o banco.
confere "nenhum comando sobre o banco no roteiro" bash -c "! grep -nE 'bendito-banco|DROP|down|volume|pg_restore|rm -' '$S' | grep -v '^[0-9]*:#'"

terminar
