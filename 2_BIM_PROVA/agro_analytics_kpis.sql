-- Agro Analytics | Cinco consultas de indicadores | MySQL 8.0+
-- Execute agro_analytics.sql para carregar os dados antes de executar este arquivo.
-- A linha 'Total' de cada consulta fornece o valor do indicador no painel.
-- Os valores monetários aparecem em reais (BRL) no painel.
USE agro_analytics;

-- 1. Produção total
-- Some os quilos colhidos por cultura e converta o total para toneladas.
WITH producao_por_cultura AS (
    SELECT c.id AS cultura_id, c.nome AS cultura,
           SUM(co.quantidade_kg) AS producao_kg
    FROM colheitas AS co
    JOIN culturas AS c ON c.id = co.cultura_id
    GROUP BY c.id, c.nome
),
resumo_producao AS (
    SELECT 0 AS eh_total, cultura, producao_kg
    FROM producao_por_cultura
    UNION ALL
    SELECT 1, 'Total', SUM(producao_kg)
    FROM producao_por_cultura
)
SELECT cultura, ROUND(producao_kg / 1000.0, 2) AS producao_t
FROM resumo_producao
ORDER BY eh_total, producao_kg DESC, cultura;

-- 2. Produtividade ponderada
-- Divida a quantidade total colhida em quilos pela área total colhida em hectares.
-- Pondere a produtividade de referência de cada cultura pela sua área colhida.
WITH produtividade_por_cultura AS (
    SELECT c.id AS cultura_id, c.nome AS cultura,
           SUM(co.quantidade_kg) AS producao_kg,
           SUM(co.area_colhida_ha) AS area_colhida_ha,
           SUM(co.area_colhida_ha * c.produtividade_referencia_kg_ha) AS producao_referencia_kg
    FROM colheitas AS co
    JOIN culturas AS c ON c.id = co.cultura_id
    GROUP BY c.id, c.nome
),
resumo_produtividade AS (
    SELECT 0 AS eh_total, cultura, producao_kg, area_colhida_ha, producao_referencia_kg
    FROM produtividade_por_cultura
    UNION ALL
    SELECT 1, 'Total', SUM(producao_kg), SUM(area_colhida_ha), SUM(producao_referencia_kg)
    FROM produtividade_por_cultura
)
SELECT cultura, ROUND(area_colhida_ha, 2) AS area_colhida_ha,
       ROUND(producao_kg * 1.0 / NULLIF(area_colhida_ha, 0), 2) AS produtividade_kg_ha,
       ROUND(producao_referencia_kg * 1.0 / NULLIF(area_colhida_ha, 0), 2) AS produtividade_referencia_kg_ha
FROM resumo_produtividade
ORDER BY eh_total, produtividade_kg_ha DESC, cultura;

-- 3. Custo médio por quilograma
-- Divida o custo total registrado pela quantidade colhida em quilos.
WITH custo_por_fazenda AS (
    SELECT f.id AS fazenda_id, f.nome AS fazenda,
           SUM(co.custo_total) AS custo_registrado_brl,
           SUM(co.quantidade_kg) AS producao_kg
    FROM colheitas AS co
    JOIN fazendas AS f ON f.id = co.fazenda_id
    GROUP BY f.id, f.nome
),
resumo_custos AS (
    SELECT 0 AS eh_total, fazenda_id, fazenda, custo_registrado_brl, producao_kg
    FROM custo_por_fazenda
    UNION ALL
    SELECT 1, NULL, 'Total', SUM(custo_registrado_brl), SUM(producao_kg)
    FROM custo_por_fazenda
)
SELECT fazenda_id, fazenda, ROUND(custo_registrado_brl, 2) AS custo_registrado_brl,
       ROUND(custo_registrado_brl * 1.0 / NULLIF(producao_kg, 0), 2) AS custo_por_kg_brl
FROM resumo_custos
ORDER BY eh_total, custo_por_kg_brl, fazenda;

-- 4. Receita estimada
-- Multiplique a quantidade colhida pelo preço de venda registrado em cada colheita e some os valores por mês.
-- Para calcular o total do período, some os valores mensais antes do arredondamento.
WITH financeiro_por_mes AS (
    SELECT SUBSTR(data_colheita, 1, 7) AS mes_colheita,
           SUM(quantidade_kg * preco_venda_kg) AS receita_estimada_brl,
           SUM(custo_total) AS custo_registrado_brl
    FROM colheitas
    GROUP BY SUBSTR(data_colheita, 1, 7)
),
resumo_financeiro AS (
    SELECT 0 AS eh_total, mes_colheita, receita_estimada_brl, custo_registrado_brl
    FROM financeiro_por_mes
    UNION ALL
    SELECT 1, 'Total', SUM(receita_estimada_brl), SUM(custo_registrado_brl)
    FROM financeiro_por_mes
)
SELECT mes_colheita, ROUND(receita_estimada_brl, 2) AS receita_estimada_brl,
       ROUND(custo_registrado_brl, 2) AS custo_registrado_brl
FROM resumo_financeiro
ORDER BY eh_total, mes_colheita;

-- 5. Margem estimada da colheita
-- Subtraia os custos registrados da receita estimada e divida a diferença pela receita estimada.
-- Calcule a margem geral com os totais do período.
WITH financeiro_por_fazenda AS (
    SELECT f.id AS fazenda_id, f.nome AS fazenda, f.municipio AS municipio,
           SUM(co.quantidade_kg * co.preco_venda_kg) AS receita_estimada_brl,
           SUM(co.custo_total) AS custo_registrado_brl
    FROM colheitas AS co
    JOIN fazendas AS f ON f.id = co.fazenda_id
    GROUP BY f.id, f.nome, f.municipio
),
resumo_margens AS (
    SELECT 0 AS eh_total, fazenda_id, fazenda, municipio,
           receita_estimada_brl, custo_registrado_brl
    FROM financeiro_por_fazenda
    UNION ALL
    SELECT 1, NULL, 'Total', NULL,
           SUM(receita_estimada_brl), SUM(custo_registrado_brl)
    FROM financeiro_por_fazenda
)
SELECT fazenda_id, fazenda, municipio,
       ROUND(receita_estimada_brl, 2) AS receita_estimada_brl,
       ROUND(receita_estimada_brl - custo_registrado_brl, 2) AS resultado_estimado_brl,
       ROUND(
           100.0 * (receita_estimada_brl - custo_registrado_brl)
           / NULLIF(receita_estimada_brl, 0),
           2
       ) AS margem_estimada_pct
FROM resumo_margens
ORDER BY eh_total, margem_estimada_pct DESC, fazenda;
