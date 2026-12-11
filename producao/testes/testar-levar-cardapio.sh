#!/usr/bin/env bash
# Teste do levar-cardapio.sh (spec 025, T070), com curl falso: nenhuma chamada sai da máquina.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../levar-cardapio.sh"
falsos_preparar
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"; falsos_limpar' EXIT
export BENDITO_HOMOLOGACAO=https://homol.invalid BENDITO_PRODUCAO=https://prod.invalid BENDITO_TMP="$tmp/shm"
mkdir -p "$BENDITO_TMP"
SENHA_H="senha-homol-falsa-1"
SENHA_P="senha-prod-falsa-2"
H=https://homol.invalid/api/v1
P=https://prod.invalid/api/v1

preparar() {
  falsos_zerar
  falso_regra curl "*-X POST $H/sessao" 0 '{"usuario":"ramon"}\n200'
  falso_regra curl "*-X POST $P/sessao" 0 '{"usuario":"admin"}\n200'
  falso_regra curl "*-X DELETE *" 0 '\n204'
}
# Lista da homologação (sempre a mesma) e da produção: a primeira leitura e as seguintes.
homol() { falso_regra curl "*-X GET $H/itens-cardapio?inativos=true" 0 "$1\\n200"; }
prod() {  # <antes> <depois>
  falso_regra curl "*-X GET $P/itens-cardapio?inativos=true" 0 "$1\\n200" 1
  falso_regra curl "*-X GET $P/itens-cardapio?inativos=true" 0 "$2\\n200"
}
roda() {
  printf 'ramon\n%s\nadmin\n%s\n' "$SENHA_H" "$SENHA_P" | bash "$S" "$@" > "$tmp/saida" 2>&1
  RC=$?
}
sem_senha() { ! grep -qE 'senha-homol-falsa|senha-prod-falsa' "$FALSOS_REGISTRO" "$tmp/saida"; }
pasta_vazia() { [ -z "$(ls -A "$BENDITO_TMP")" ]; }
saida_tem() { grep -qF -- "$1" "$tmp/saida"; }
quantas() { grep -cF -- "$1" "$FALSOS_REGISTRO"; }

ITENS_H='[{"id":1,"nome":"Marmita grande","preco":"28.00","ativo":true},{"id":2,"nome":"Suco","preco":"8.00","ativo":true},{"id":3,"nome":"Feijoada","preco":"35.00","ativo":false}]'

# 1. Produção vazia: cria os três e inativa o inativo.
preparar
homol "$ITENS_H"
prod '[]' '[{"id":10,"nome":"Marmita grande","preco":"28.00","ativo":true},{"id":11,"nome":"Suco","preco":"8.00","ativo":true},{"id":12,"nome":"Feijoada","preco":"35.00","ativo":false}]'
falso_regra curl "*-X POST $P/itens-cardapio" 0 '{"id":12,"nome":"Feijoada","preco":"35.00","ativo":true}\n201'
falso_regra curl "*-X PATCH $P/itens-cardapio/12/inativar" 0 '{"id":12}\n200'
roda
confere "vazia: código 0 (rc=$RC)" test "$RC" = 0
confere "vazia: conferência" saida_tem "Cardápio conferido: 3 itens iguais."
confere "vazia: três criados" test "$(quantas "-X POST $P/itens-cardapio")" = 3
confere "vazia: o inativo inativado" registro_tem "-X PATCH $P/itens-cardapio/12/inativar"
confere "vazia: nada gravado na homologação além da sessão" test "$(grep -F "$H" "$FALSOS_REGISTRO" | grep -vF -- "-X GET $H/itens-cardapio" | grep -vcF "/sessao")" = 0
confere "vazia: as duas sessões encerradas" test "$(quantas "-X DELETE")" = 2
confere "vazia: senhas fora do registro e da saída" sem_senha
confere "vazia: pasta temporária apagada" pasta_vazia
confere "vazia: corpo do login por arquivo" registro_tem "--data @"

# 2. Segunda execução, tudo igual: nada gravado.
preparar
homol "$ITENS_H"
prod '[{"id":10,"nome":"MARMITA GRANDE","preco":"28.00","ativo":true},{"id":11,"nome":"Suco","preco":"8.00","ativo":true},{"id":12,"nome":"Feijoada","preco":"35.00","ativo":false}]' \
     '[{"id":10,"nome":"MARMITA GRANDE","preco":"28.00","ativo":true},{"id":11,"nome":"Suco","preco":"8.00","ativo":true},{"id":12,"nome":"Feijoada","preco":"35.00","ativo":false}]'
roda
confere "igual: código 0 (rc=$RC)" test "$RC" = 0
confere "igual: nome sem diferenciar maiúsculas" saida_tem "Cardápio conferido: 3 itens iguais."
confere "igual: nenhuma escrita" test "$(grep -cE -- '-X (POST|PUT|PATCH) https://prod.invalid/api/v1/itens' "$FALSOS_REGISTRO")" = 0

# 3. Preço diferente e situação diferente: PUT e reativar.
preparar
homol "$ITENS_H"
prod '[{"id":10,"nome":"Marmita grande","preco":"25.00","ativo":true},{"id":11,"nome":"Suco","preco":"8.00","ativo":false},{"id":12,"nome":"Feijoada","preco":"35.00","ativo":false}]' \
     '[{"id":10,"nome":"Marmita grande","preco":"28.00","ativo":true},{"id":11,"nome":"Suco","preco":"8.00","ativo":true},{"id":12,"nome":"Feijoada","preco":"35.00","ativo":false}]'
falso_regra curl "*-X PUT $P/itens-cardapio/10" 0 '{"id":10}\n200'
falso_regra curl "*-X PATCH *" 0 '{"id":11}\n200'
roda
confere "ajuste: código 0 (rc=$RC)" test "$RC" = 0
confere "ajuste: preço pelo PUT" registro_tem "-X PUT $P/itens-cardapio/10"
confere "ajuste: reativado" registro_tem "-X PATCH $P/itens-cardapio/11/reativar"
confere "ajuste: nenhum criado" test "$(quantas "-X POST $P/itens-cardapio")" = 0
confere "ajuste: resumo" saida_tem "Criados: 0. Preços ajustados: 1. Situações acertadas: 1."

# 4. Item só na produção: intocado e listado, código 4.
preparar
homol "$ITENS_H"
prod '[{"id":10,"nome":"Marmita grande","preco":"28.00","ativo":true},{"id":11,"nome":"Suco","preco":"8.00","ativo":true},{"id":12,"nome":"Feijoada","preco":"35.00","ativo":false},{"id":13,"nome":"Teste","preco":"1.00","ativo":true}]' \
     '[{"id":10,"nome":"Marmita grande","preco":"28.00","ativo":true},{"id":11,"nome":"Suco","preco":"8.00","ativo":true},{"id":12,"nome":"Feijoada","preco":"35.00","ativo":false},{"id":13,"nome":"Teste","preco":"1.00","ativo":true}]'
roda
confere "só na produção: código 4 (rc=$RC)" test "$RC" = 4
confere "só na produção: mensagem" saida_tem "O cardápio ficou diferente:"
confere "só na produção: item listado" saida_tem "> Teste | 1.00 | ativo"
confere "só na produção: item intocado" registro_nao_tem "itens-cardapio/13"
confere "só na produção: sessões encerradas" test "$(quantas "-X DELETE")" = 2

# 5. Entrada recusada na homologação: nada gravado, código 3.
falsos_zerar
falso_regra curl "*-X POST $H/sessao" 0 '{"mensagem":"Usuário ou senha inválidos."}\n401'
falso_regra curl "*-X DELETE *" 0 '\n204'
roda
confere "recusa homologação: código 3 (rc=$RC)" test "$RC" = 3
confere "recusa homologação: mensagem" saida_tem "A entrada na homologação foi recusada."
confere "recusa homologação: nada na produção" registro_nao_tem "$P/itens-cardapio"
confere "recusa homologação: senhas fora" sem_senha
confere "recusa homologação: pasta apagada" pasta_vazia

# 6. Entrada bloqueada na produção (429): nada gravado, código 3, sessão da homologação encerrada.
falsos_zerar
falso_regra curl "*-X POST $H/sessao" 0 '{"usuario":"ramon"}\n200'
falso_regra curl "*-X POST $P/sessao" 0 '{"mensagem":"bloqueado"}\n429'
falso_regra curl "*-X DELETE *" 0 '\n204'
roda
confere "recusa produção: código 3 (rc=$RC)" test "$RC" = 3
confere "recusa produção: mensagem" saida_tem "A entrada na produção foi recusada."
confere "recusa produção: nenhum item lido nem gravado" registro_nao_tem "itens-cardapio"
confere "recusa produção: sessão da homologação encerrada" registro_tem "-X DELETE $H/sessao"

# 7. Falha de rede na leitura: código 1.
preparar
falso_regra curl "*-X GET $H/itens-cardapio?inativos=true" 7 ''
roda
confere "rede: código 1 (rc=$RC)" test "$RC" = 1
confere "rede: mensagem com a etapa" saida_tem "Falha ao ler o cardápio da homologação."
confere "rede: pasta apagada" pasta_vazia

# 8. Escrita recusada na produção (por exemplo, preço fora da regra): código 1 com a etapa, sessões encerradas.
preparar
homol "$ITENS_H"
prod '[]' '[]'
falso_regra curl "*-X POST $P/itens-cardapio" 0 '{"mensagem":"[preco] inválido"}\n400'
roda
confere "escrita recusada: código 1 (rc=$RC)" test "$RC" = 1
confere "escrita recusada: mensagem" saida_tem "Falha ao gravar na produção: POST /itens-cardapio (código 400)."
confere "escrita recusada: sessões encerradas" test "$(quantas "-X DELETE")" = 2

# 9. Argumento a mais: uso, código 2, nada chamado.
falsos_zerar
roda extra
confere "uso: código 2 (rc=$RC)" test "$RC" = 2
confere "uso: mensagem" saida_tem "Uso: levar-cardapio.sh"
confere "uso: nada chamado" test ! -s "$FALSOS_REGISTRO"

terminar
