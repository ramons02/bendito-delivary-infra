-- Conferência só de leitura do banco do Bendito Fogão (spec 025, modelo de dados). Rodada com psql:
--   psql -X -q -d bendito_fogao -f conferir-contagens.sql
-- Saída em texto, uma linha por item, campos separados por ";":
--   tabela;<nome>;<linhas>                (conta_admin, marca, item_cardapio, pedido, item_pedido, lancamento, dia)
--   migration;<maior versão do Flyway com sucesso>
--   ultimo_lancamento;<maior registrado_em em UTC, AAAA-MM-DDTHH:MI:SSZ, ou vazio>
--   dia;<id>;<data_inicio>;<estado>;<lançamentos>;<vendas>;<despesas>;<sangrias>;<estornados>
-- Totais pelo Artigo VIII: vendas, despesas (saídas que não são sangria) e sangrias somam só os lançamentos não
-- estornados; estornados é a quantidade de lançamentos estornados; lançamentos conta todos os do dia.
-- Dois bancos são iguais quando o diff das duas saídas não mostra diferença nenhuma.
\set QUIET on
\set ON_ERROR_STOP on
\pset format unaligned
\pset tuples_only on
\pset footer off
\pset pager off
SET TIME ZONE 'UTC';
BEGIN TRANSACTION READ ONLY;

SELECT linha
  FROM (
        SELECT 1 AS grupo, 1::bigint AS ordem, 'tabela;conta_admin;' || (SELECT count(*) FROM conta_admin) AS linha
        UNION ALL
        SELECT 1, 2, 'tabela;marca;' || (SELECT count(*) FROM marca)
        UNION ALL
        SELECT 1, 3, 'tabela;item_cardapio;' || (SELECT count(*) FROM item_cardapio)
        UNION ALL
        SELECT 1, 4, 'tabela;pedido;' || (SELECT count(*) FROM pedido)
        UNION ALL
        SELECT 1, 5, 'tabela;item_pedido;' || (SELECT count(*) FROM item_pedido)
        UNION ALL
        SELECT 1, 6, 'tabela;lancamento;' || (SELECT count(*) FROM lancamento)
        UNION ALL
        SELECT 1, 7, 'tabela;dia;' || (SELECT count(*) FROM dia)
        UNION ALL
        SELECT 2, 1, 'migration;' || coalesce(
                (SELECT version
                   FROM flyway_schema_history
                  WHERE success AND version IS NOT NULL
                  ORDER BY string_to_array(version, '.')::int[] DESC
                  LIMIT 1), '')
        UNION ALL
        SELECT 3, 1, 'ultimo_lancamento;' || coalesce(
                to_char(max(registrado_em) AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), '')
          FROM lancamento
        UNION ALL
        SELECT 4, d.id,
               'dia;' || d.id
               || ';' || to_char(d.data_inicio, 'YYYY-MM-DD')
               || ';' || d.estado
               || ';' || count(l.id)
               || ';' || to_char(coalesce(sum(l.valor) FILTER (
                            WHERE l.tipo = 'VENDA' AND l.estornado_em IS NULL), 0), 'FM9999999990.00')
               || ';' || to_char(coalesce(sum(l.valor) FILTER (
                            WHERE l.tipo = 'SAIDA' AND l.categoria IS DISTINCT FROM 'SANGRIA'
                              AND l.estornado_em IS NULL), 0), 'FM9999999990.00')
               || ';' || to_char(coalesce(sum(l.valor) FILTER (
                            WHERE l.categoria = 'SANGRIA' AND l.estornado_em IS NULL), 0), 'FM9999999990.00')
               || ';' || count(l.id) FILTER (WHERE l.estornado_em IS NOT NULL)
          FROM dia d
          LEFT JOIN lancamento l ON l.dia_id = d.id
         GROUP BY d.id, d.data_inicio, d.estado
       ) AS conferencia
 ORDER BY grupo, ordem;

COMMIT;
