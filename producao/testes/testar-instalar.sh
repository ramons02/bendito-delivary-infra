#!/usr/bin/env bash
# Teste do instalar.sh (spec 025, T027), numa raiz temporária no lugar de /opt/bendito.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
S="$AQUI/../instalar.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export BENDITO_RAIZ="$tmp/opt/bendito"
R=$BENDITO_RAIZ
modo() { stat -c %a "$1" 2>/dev/null; }

# 1. Primeira instalação.
saida=$(bash "$S" 2>&1)
rc=$?
confere "primeira instalação: código 0" test "$rc" = 0
confere "primeira instalação: nada preservado" grep -qxF "Instalado. Arquivos preservados: nenhum." <<<"$saida"
confere "compose.yaml com 644" test "$(modo "$R/prod/compose.yaml")" = 644
confere "modelo do .env com 644" test "$(modo "$R/prod/producao.env.example")" = 644
for r in comum.sh publicar.sh copia-seguranca.sh gravar-env.sh restaurar-producao.sh restaurar-teste.sh; do
  confere "bin/$r com 755" test "$(modo "$R/bin/$r")" = 755
done
confere "bin/conferir-contagens.sql presente" test -f "$R/bin/conferir-contagens.sql"
confere "conferencias.env criado do modelo, 644" bash -c "test \"\$(stat -c %a '$R/prod/conferencias.env')\" = 644 && diff -q '$AQUI/../conferencias.env.example' '$R/prod/conferencias.env'"
confere "imagem.env criado vazio, 644" bash -c "test \"\$(stat -c %a '$R/prod/imagem.env')\" = 644 && grep -qx 'IMAGEM_ATUAL=' '$R/prod/imagem.env'"
confere "copias-locais com 700" test "$(modo "$R/copias-locais")" = 700
confere "trava criada" test -f "$R/prod/.trava"
confere "nenhum .env criado" test ! -e "$R/prod/.env"
confere "sem a chave pública, o aviso aparece" grep -qF "Aviso: falta a chave pública age (--chave-publica <arquivo>)." <<<"$saida"
confere "sem a chave pública, nada em copia/" test ! -e "$R/copia/chave-publica.age.txt"
confere "nenhuma chave no repositório" test ! -e "$AQUI/../chave-publica.age.txt"

# 2. Segunda instalação com os arquivos da VPS alterados: nada é sobrescrito nem apagado.
echo "DB_PASSWORD='valor-falso'" > "$R/prod/.env"
chmod 600 "$R/prod/.env"
echo "CONFERIR_API=https://outro.invalid/api/v1/marca" >> "$R/prod/conferencias.env"
printf 'IMAGEM_ATUAL=ghcr.io/ramons02/bendito-delivary-api@sha256:%064d\nIMAGEM_ANTERIOR=\n' 1 > "$R/prod/imagem.env"
echo dump-falso > "$R/copias-locais/bendito-prod-20261220-100000.dump"
chmod 600 "$R/copias-locais/bendito-prod-20261220-100000.dump"
for f in prod/.env prod/conferencias.env prod/imagem.env copias-locais/bendito-prod-20261220-100000.dump; do
  sha256sum "$R/$f"
done > "$tmp/antes"
echo "# mudado" >> "$R/bin/publicar.sh"

echo "age1chavepublicafalsa" > "$tmp/chave-publica.age.txt"
saida=$(bash "$S" --chave-publica "$tmp/chave-publica.age.txt" 2>&1)
rc=$?
confere "segunda instalação: código 0" test "$rc" = 0
confere ".env, conferencias.env, imagem.env e a cópia local continuam iguais" sha256sum --quiet -c "$tmp/antes"
confere ".env continua 600" test "$(modo "$R/prod/.env")" = 600
confere "a mensagem lista os preservados" grep -qxF "Instalado. Arquivos preservados: .env, conferencias.env, imagem.env, copias-locais/ (cópias: 1)." <<<"$saida"
confere "os roteiros são atualizados" bash -c "! grep -q '# mudado' '$R/bin/publicar.sh'"
confere "com --chave-publica: gravada, 644" bash -c "test \"\$(stat -c %a '$R/copia/chave-publica.age.txt')\" = 644 && grep -qx age1chavepublicafalsa '$R/copia/chave-publica.age.txt'"
confere "com --chave-publica: sem aviso" bash -c "! grep -q 'Aviso: falta a chave' <<<\"\$1\"" _ "$saida"

# 3. Terceira instalação sem a opção: a chave que já está na VPS fica.
saida=$(bash "$S" 2>&1)
confere "sem a opção: a chave da VPS fica" grep -qx age1chavepublicafalsa "$R/copia/chave-publica.age.txt"
confere "sem a opção: a chave entra nos preservados" grep -qF "copia/chave-publica.age.txt" <<<"$saida"
confere "sem a opção, com chave na VPS: sem aviso" bash -c "! grep -q 'Aviso: falta a chave' <<<\"\$1\"" _ "$saida"

# 4. Chaves recusadas: nada é instalado (raiz nova).
recusa() {  # <descrição> <conteúdo ou vazio para arquivo inexistente>
  rm -rf "$tmp/r2"
  local arq="$tmp/chave-recusada"
  rm -f "$arq"
  [ -z "$2" ] || printf '%b' "$2" > "$arq"
  BENDITO_RAIZ="$tmp/r2" bash "$S" --chave-publica "$arq" > "$tmp/saida-recusa" 2>&1
  confere "$1: código 2" test "$?" = 2
  confere "$1: nada instalado" test ! -e "$tmp/r2"
}
recusa "chave sem age1" "ssh-ed25519 AAAAfalsa\n"
recusa "chave privada age" "AGE-SECRET-KEY-1FALSA\n"
recusa "chave com duas linhas" "age1chavepublicafalsa\nage1outrafalsa\n"
recusa "arquivo da chave inexistente" ""
BENDITO_RAIZ="$tmp/r3" bash "$S" --chave-publica > /dev/null 2>&1
confere "--chave-publica sem arquivo: código 2" test "$?" = 2
BENDITO_RAIZ="$tmp/r3" bash "$S" --outra > /dev/null 2>&1
confere "opção desconhecida: código 2" test "$?" = 2

terminar
