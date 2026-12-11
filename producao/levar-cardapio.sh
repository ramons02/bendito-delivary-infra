#!/usr/bin/env bash
# Leva o cardápio da homologação para a produção pela API (spec 025, revisão de 11/12/2026: a produção começa do zero
# e leva só o cardápio). Roda na máquina do responsável, com bash, curl e python3.
# Uso:  producao/levar-cardapio.sh
# Pede o usuário e a senha (sem eco) da homologação e da produção, entra nas duas (POST /api/v1/sessao), lê os itens
# (GET /api/v1/itens-cardapio?inativos=true) e, na produção, cria o que falta, ajusta o preço e acerta a situação.
# Compara pelo nome em minúsculas. Não apaga nem inativa item que exista só na produção. Lê de novo e confere.
# Encerra as duas sessões (DELETE /api/v1/sessao) e apaga a pasta temporária em qualquer saída. Na homologação, a
# única escrita é a sessão do login. A senha vai ao curl por arquivo (600), nunca pela linha de comando nem na saída.
# Endereços: BENDITO_HOMOLOGACAO (padrão https://bendito-fogao-homolog.vercel.app) e BENDITO_PRODUCAO (padrão
# https://bendito-fogao.vercel.app); as telas repassam /api para cada API. BENDITO_TMP (padrão /dev/shm) para os testes.
# Códigos: 0 conferido; 1 falha de rede ou resposta inesperada; 2 uso inválido; 3 entrada recusada; 4 ficou diferente.
set -uo pipefail

if [ "$#" -ne 0 ]; then
  echo "Uso: levar-cardapio.sh" >&2
  exit 2
fi

HOMOLOGACAO=${BENDITO_HOMOLOGACAO:-https://bendito-fogao-homolog.vercel.app}
PRODUCAO=${BENDITO_PRODUCAO:-https://bendito-fogao.vercel.app}
TMP=$(mktemp -d "${BENDITO_TMP:-/dev/shm}/bendito-cardapio.XXXXXX")
chmod 700 "$TMP"
umask 077
abertas=()

encerrar() {
  local amb
  for amb in "${abertas[@]}"; do
    curl -sS -b "$TMP/cookies-$amb" -X DELETE "$(base "$amb")/api/v1/sessao" > /dev/null 2>&1 || true
  done
  rm -rf "$TMP"
}
trap encerrar EXIT

base() { if [ "$1" = homologacao ]; then echo "$HOMOLOGACAO"; else echo "$PRODUCAO"; fi; }
nome_amb() { if [ "$1" = homologacao ]; then echo "homologação"; else echo "produção"; fi; }

# chamar <amb> <método> <caminho> [arquivo do corpo]: grava o corpo da resposta em $TMP/resposta e o código em CODIGO.
chamar() {
  local amb=$1 metodo=$2 caminho=$3 corpo=${4:-} saida
  local args=(-sS -b "$TMP/cookies-$amb" -c "$TMP/cookies-$amb" -w '\n%{http_code}')
  if [ -n "$corpo" ]; then
    args+=(-H 'Content-Type: application/json' --data "@$corpo")
  fi
  saida=$(curl "${args[@]}" -X "$metodo" "$(base "$amb")/api/v1$caminho") || return 1
  CODIGO=${saida##*$'\n'}
  printf '%s' "${saida%$'\n'*}" > "$TMP/resposta"
}

# json_corpo <arquivo> <chave=valor>...: escreve um objeto JSON de texto.
json_corpo() {
  local arq=$1
  shift
  python3 -c 'import json,sys; print(json.dumps(dict(a.split("=",1) for a in sys.argv[1:])))' "$@" > "$arq"
}

entrar() {
  local amb=$1 usuario senha
  read -rp "Usuário da $(nome_amb "$amb"): " usuario || true
  read -rsp "Senha da $(nome_amb "$amb") (não aparece): " senha || true
  echo >&2
  python3 -c 'import json,sys; print(json.dumps({"usuario": sys.argv[1], "senha": sys.stdin.read().rstrip("\n")}))' \
    "$usuario" <<< "$senha" > "$TMP/entrada.json"
  unset senha
  if ! chamar "$amb" POST /sessao "$TMP/entrada.json"; then
    rm -f "$TMP/entrada.json"
    echo "Falha de rede na entrada da $(nome_amb "$amb")." >&2
    exit 1
  fi
  rm -f "$TMP/entrada.json"
  if [ "$CODIGO" != 200 ]; then
    echo "A entrada na $(nome_amb "$amb") foi recusada." >&2
    exit 3
  fi
  abertas+=("$amb")
}

ler() {  # <amb>: grava a lista em $TMP/itens-<amb>.json
  if ! chamar "$1" GET "/itens-cardapio?inativos=true" || [ "$CODIGO" != 200 ]; then
    echo "Falha ao ler o cardápio da $(nome_amb "$1")." >&2
    exit 1
  fi
  mv "$TMP/resposta" "$TMP/itens-$1.json"
}

gravar() {  # <método> <caminho> [corpo]: escrita na produção, 200 ou 201
  if ! chamar producao "$1" "$2" "${3:-}" || { [ "$CODIGO" != 200 ] && [ "$CODIGO" != 201 ]; }; then
    echo "Falha ao gravar na produção: $1 $2 (código ${CODIGO:-sem resposta})." >&2
    exit 1
  fi
}

entrar homologacao
entrar producao
ler homologacao
ler producao

# Plano: uma ação por linha, separada por tabulação.
python3 - "$TMP/itens-homologacao.json" "$TMP/itens-producao.json" > "$TMP/plano" <<'PY'
import json, sys
h = json.load(open(sys.argv[1])); p = {i["nome"].lower(): i for i in json.load(open(sys.argv[2]))}
for item in h:
    alvo = p.get(item["nome"].lower())
    situacao = "ativo" if item["ativo"] else "inativo"
    if alvo is None:
        print("criar\t%s\t%s\t%s" % (item["nome"], item["preco"], situacao))
        continue
    if alvo["preco"] != item["preco"]:
        print("preco\t%s\t%s\t%s" % (alvo["id"], alvo["nome"], item["preco"]))
    if alvo["ativo"] != item["ativo"]:
        print("situacao\t%s\t%s" % (alvo["id"], "reativar" if item["ativo"] else "inativar"))
PY

criados=0 precos=0 situacoes=0
while IFS=$'\t' read -r acao a b c; do
  case "$acao" in
    criar)
      json_corpo "$TMP/corpo.json" "nome=$a" "preco=$b"
      gravar POST /itens-cardapio "$TMP/corpo.json"
      criados=$((criados + 1))
      if [ "$c" = inativo ]; then
        id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$TMP/resposta")
        gravar PATCH "/itens-cardapio/$id/inativar"
      fi
      ;;
    preco)
      json_corpo "$TMP/corpo.json" "nome=$b" "preco=$c"
      gravar PUT "/itens-cardapio/$a" "$TMP/corpo.json"
      precos=$((precos + 1))
      ;;
    situacao)
      gravar PATCH "/itens-cardapio/$a/$b"
      situacoes=$((situacoes + 1))
      ;;
  esac
done < "$TMP/plano"
echo "Criados: $criados. Preços ajustados: $precos. Situações acertadas: $situacoes."

# Conferência: lê de novo os dois e compara nome, preço e situação, em ordem de nome.
ler homologacao
ler producao
# O nome é comparado sem diferenciar maiúsculas de minúsculas, como o índice único do cardápio.
python3 - "$TMP/itens-homologacao.json" "$TMP/itens-producao.json" <<'PY'
import json, sys
def lista(arq):
    itens = sorted(json.load(open(arq)), key=lambda i: i["nome"].casefold())
    return [(i["nome"].casefold(), "%s | %s | %s" % (i["nome"], i["preco"], "ativo" if i["ativo"] else "inativo")) for i in itens]
h, p = lista(sys.argv[1]), lista(sys.argv[2])
chave = lambda l: [(k, t.split(" | ", 1)[1]) for k, t in l]
if chave(h) == chave(p):
    print("Cardápio conferido: %d itens iguais." % len(h))
    sys.exit(0)
print("O cardápio ficou diferente: (< homologação, > produção)")
so_h = set(chave(h)) - set(chave(p)); so_p = set(chave(p)) - set(chave(h))
for (k, t), c in zip(h, chave(h)):
    if c in so_h: print("< " + t)
for (k, t), c in zip(p, chave(p)):
    if c in so_p: print("> " + t)
sys.exit(4)
PY
