#!/usr/bin/env bash
# Teste do conferir-contagens.sql (spec 025, T031) com PostgreSQL 17 de verdade, num contêiner descartável sem porta
# publicada. Cria as colunas usadas das tabelas e o histórico do Flyway, carrega uma massa conhecida e compara a saída
# com a esperada. Um segundo banco com um valor trocado precisa dar diff diferente.
# Imagem: BENDITO_TESTE_IMAGEM_POSTGRES (padrão postgres:17).
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=producao/testes/apoio/falsos.sh
. "$AQUI/apoio/falsos.sh"
SQL="$AQUI/../conferir-contagens.sql"
IMAGEM=${BENDITO_TESTE_IMAGEM_POSTGRES:-postgres:17}
NOME="bendito-teste-conferencia-$$"
tmp=$(mktemp -d)
trap 'docker rm -f "$NOME" > /dev/null 2>&1; rm -rf "$tmp"' EXIT

if ! docker info > /dev/null 2>&1; then
  falha "docker indisponível: este teste precisa de um PostgreSQL 17 em contêiner"
  terminar
  exit 1
fi

docker run -d --name "$NOME" -e POSTGRES_USER=bendito -e POSTGRES_DB=bendito_fogao \
  -e POSTGRES_HOST_AUTH_METHOD=trust "$IMAGEM" > /dev/null
for _ in $(seq 60); do
  docker exec "$NOME" psql -h 127.0.0.1 -U bendito -d bendito_fogao -X -q -c 'SELECT 1' > /dev/null 2>&1 && break
  sleep 1
done
psql_em() {  # <banco>: roda o SQL da entrada padrão
  docker exec -i "$NOME" psql -X -q -v ON_ERROR_STOP=1 -U bendito -d "$1"
}

cat > "$tmp/esquema.sql" <<'EOF'
CREATE TABLE conta_admin (id BIGSERIAL PRIMARY KEY, usuario VARCHAR(60) NOT NULL);
CREATE TABLE marca (id SMALLINT PRIMARY KEY, nome VARCHAR(40) NOT NULL);
CREATE TABLE item_cardapio (id BIGSERIAL PRIMARY KEY, nome VARCHAR(60) NOT NULL);
CREATE TABLE dia (id BIGSERIAL PRIMARY KEY, data_inicio DATE NOT NULL, estado VARCHAR(20) NOT NULL);
CREATE TABLE lancamento (
    id BIGSERIAL PRIMARY KEY, dia_id BIGINT NOT NULL REFERENCES dia (id), tipo VARCHAR(10) NOT NULL,
    valor NUMERIC(10, 2) NOT NULL, registrado_em TIMESTAMPTZ NOT NULL, categoria VARCHAR(30),
    estornado_em TIMESTAMPTZ);
CREATE TABLE pedido (id BIGSERIAL PRIMARY KEY, dia_id BIGINT NOT NULL, lancamento_id BIGINT NOT NULL);
CREATE TABLE item_pedido (id BIGSERIAL PRIMARY KEY, pedido_id BIGINT NOT NULL);
CREATE TABLE flyway_schema_history (installed_rank INT PRIMARY KEY, version VARCHAR(50), success BOOLEAN NOT NULL);

INSERT INTO conta_admin (usuario) VALUES ('admin'), ('maria');
INSERT INTO marca (id, nome) VALUES (1, 'Bendito Fogão');
INSERT INTO item_cardapio (nome) VALUES ('Marmita P'), ('Marmita G');
-- Versões 1 a 16 com sucesso, fora de ordem de texto ("9" > "16" como texto), e uma 17 que falhou.
INSERT INTO flyway_schema_history SELECT v, v::text, true FROM generate_series(1, 16) AS v;
INSERT INTO flyway_schema_history VALUES (17, '17', false);
-- Dia 1 encerrado, dia 2 encerrado sem lançamento, dia 3 em andamento.
INSERT INTO dia (data_inicio, estado) VALUES ('2026-12-20', 'ENCERRADO'), ('2026-12-21', 'ENCERRADO'),
    ('2026-12-22', 'EM_ANDAMENTO');
INSERT INTO lancamento (dia_id, tipo, valor, registrado_em, categoria, estornado_em) VALUES
    (1, 'VENDA', 30.00, '2026-12-20 12:00:00-03', NULL, NULL),
    (1, 'VENDA', 20.50, '2026-12-20 12:10:00-03', NULL, '2026-12-20 12:15:00-03'),
    (1, 'SAIDA', 15.25, '2026-12-20 13:00:00-03', 'COMPRA_INSUMOS', NULL),
    (1, 'SAIDA', 100.00, '2026-12-20 18:00:00-03', 'SANGRIA', NULL),
    (3, 'SAIDA', 5.00, '2026-12-22 11:00:00-03', 'OUTRAS_DESPESAS', '2026-12-22 11:05:00-03'),
    (3, 'VENDA', 12.00, '2026-12-22 13:45:00-03', NULL, NULL);
INSERT INTO pedido (dia_id, lancamento_id) VALUES (3, 6);
INSERT INTO item_pedido (pedido_id) VALUES (1), (1);
EOF

cat > "$tmp/esperada.txt" <<'EOF'
tabela;conta_admin;2
tabela;marca;1
tabela;item_cardapio;2
tabela;pedido;1
tabela;item_pedido;2
tabela;lancamento;6
tabela;dia;3
migration;16
ultimo_lancamento;2026-12-22T16:45:00Z
dia;1;2026-12-20;ENCERRADO;4;30.00;15.25;100.00;1
dia;2;2026-12-21;ENCERRADO;0;0.00;0.00;0.00;0
dia;3;2026-12-22;EM_ANDAMENTO;2;12.00;0.00;0.00;1
EOF

psql_em bendito_fogao < "$tmp/esquema.sql" > /dev/null
psql_em bendito_fogao < "$SQL" > "$tmp/saida.txt"
rc=$?
confere "conferência roda sem erro" test "$rc" = 0
if diff "$tmp/esperada.txt" "$tmp/saida.txt"; then
  ok "saída igual à esperada"
else
  falha "saída diferente da esperada (diff acima)"
fi

# Banco vazio de lançamentos: último lançamento vazio e somas sem linha de dia.
echo "CREATE DATABASE vazio OWNER bendito;" | psql_em postgres > /dev/null
grep -vE '^INSERT INTO (lancamento|dia|pedido|item_pedido)|^    \(' "$tmp/esquema.sql" | psql_em vazio > /dev/null
psql_em vazio < "$SQL" > "$tmp/vazio.txt"
confere "sem lançamentos: ultimo_lancamento vazio" grep -qx 'ultimo_lancamento;' "$tmp/vazio.txt"
confere "sem dias: nenhuma linha dia" bash -c "! grep -q '^dia;' '$tmp/vazio.txt'"

# Segundo banco com um valor trocado: diff diferente.
echo "CREATE DATABASE outro OWNER bendito;" | psql_em postgres > /dev/null
sed 's/(1, .VENDA., 30.00,/(1, '"'"'VENDA'"'"', 31.00,/' "$tmp/esquema.sql" | psql_em outro > /dev/null
psql_em outro < "$SQL" > "$tmp/outro.txt"
if diff -q "$tmp/saida.txt" "$tmp/outro.txt" > /dev/null; then
  falha "um valor trocado não mudou a conferência"
else
  ok "um valor trocado dá diff diferente"
fi
confere "a diferença está no total de vendas do dia 1" grep -qx 'dia;1;2026-12-20;ENCERRADO;4;31.00;15.25;100.00;1' "$tmp/outro.txt"

# A conferência é só de leitura.
confere "a conferência não escreve" bash -c "! grep -qiE '^[^-]*(INSERT|UPDATE|DELETE|DROP|CREATE|ALTER|TRUNCATE)' '$SQL'"

terminar
