-- Exporta los resultados a CSV para el dashboard.
-- Requiere haber corrido 03_version_final.sql y crear antes la carpeta C:/Reto/outputs

-- 1) Volumen
COPY (
SELECT
trimestre,
tipo_tarjeta,
COUNT(DISTINCT card_id) AS tarjetas_activas
FROM stg_transacciones
WHERE es_compra
GROUP BY trimestre, tipo_tarjeta
ORDER BY trimestre, tipo_tarjeta
) TO 'C:/Reto/outputs/kpi_volumen.csv' (HEADER, DELIMITER ',');

-- 2) Ticket trimestral
COPY (
SELECT
trimestre,
COUNT(DISTINCT card_id) AS tarjetas_activas,
SUM(monto) AS gasto_total,
ROUND(SUM(monto) / COUNT(DISTINCT card_id), 2) AS gasto_promedio_por_tarjeta
FROM stg_transacciones
WHERE es_compra
AND tipo_tarjeta = 'Crédito'
GROUP BY trimestre
ORDER BY trimestre
) TO 'C:/Reto/outputs/kpi_ticket_trimestral.csv' (HEADER, DELIMITER ',');

-- 3) Ticket regional por producto
COPY (
SELECT
product_name,
COUNT(*) AS transacciones,
SUM(monto) AS gasto_total,
ROUND(AVG(monto), 2) AS ticket_promedio
FROM stg_transacciones
WHERE es_compra
AND tipo_tarjeta = 'Crédito'
AND region_comercio = 'Sudamérica'
GROUP BY product_name
ORDER BY product_name
) TO 'C:/Reto/outputs/kpi_ticket_regional.csv' (HEADER, DELIMITER ',');

-- 3b) Ticket regional por producto y país (para un mapa de calor en el dashboard)
COPY (
SELECT
pais_comercio,
product_name,
COUNT(*) AS transacciones,
ROUND(AVG(monto), 2) AS ticket_promedio
FROM stg_transacciones
WHERE es_compra
AND tipo_tarjeta = 'Crédito'
AND region_comercio = 'Sudamérica'
GROUP BY pais_comercio, product_name
ORDER BY pais_comercio, product_name
) TO 'C:/Reto/outputs/kpi_ticket_regional_pais.csv' (HEADER, DELIMITER ',');

-- 4) Top comercios
COPY (
WITH por_categoria AS (
SELECT
mcg_name,
SUM(monto) AS gasto,
ROUND(SUM(monto) / SUM(SUM(monto)) OVER () * 100, 2) AS pct_gasto
FROM stg_transacciones
WHERE es_compra
GROUP BY mcg_name
)
SELECT
ROW_NUMBER() OVER (ORDER BY pct_gasto DESC) AS ranking,
mcg_name,
gasto,
pct_gasto
FROM por_categoria
WHERE mcg_name <> 'No catalogado'
ORDER BY ranking
LIMIT 10
) TO 'C:/Reto/outputs/kpi_top_comercios.csv' (HEADER, DELIMITER ',');

-- 5) Adopción tecnológica
COPY (
SELECT
pais_emision,
region_emision,
SUM(monto) AS gasto_total,
SUM(monto) FILTER (WHERE es_contactless = 1) AS gasto_contactless,
ROUND(SUM(monto) FILTER (WHERE es_contactless = 1) / SUM(monto) * 100, 2) AS pct_gasto_contactless
FROM stg_transacciones
WHERE es_compra
GROUP BY pais_emision, region_emision
ORDER BY pct_gasto_contactless DESC
) TO 'C:/Reto/outputs/kpi_adopcion_contactless.csv' (HEADER, DELIMITER ',');

-- 6) Cashback: detalle por tarjeta
COPY (
SELECT
card_id,
product_name,
COUNT(*) AS compras_elegibles,
SUM(monto) AS gasto_elegible,
ROUND(SUM(monto) * 0.07, 2) AS cashback_sin_tope,
ROUND(LEAST(SUM(monto) * 0.07, 50), 2) AS cashback,
SUM(monto) * 0.07 > 50 AS llego_al_tope
FROM stg_transacciones
WHERE es_compra
AND tipo_tarjeta = 'Crédito'
AND pais_emision = 'Chile'
AND pais_comercio <> 'Chile'
AND fecha >= DATE '2024-05-01'
AND fecha < DATE '2024-06-01'
GROUP BY card_id, product_name
) TO 'C:/Reto/outputs/cashback_por_tarjeta.csv' (HEADER, DELIMITER ',');

-- 6b) Cashback: resumen
COPY (
WITH por_tarjeta AS (
SELECT
card_id,
SUM(monto) AS gasto_elegible,
ROUND(LEAST(SUM(monto) * 0.07, 50), 2) AS cashback,
SUM(monto) * 0.07 > 50 AS llego_al_tope
FROM stg_transacciones
WHERE es_compra
AND tipo_tarjeta = 'Crédito'
AND pais_emision = 'Chile'
AND pais_comercio <> 'Chile'
AND fecha >= DATE '2024-05-01'
AND fecha < DATE '2024-06-01'
GROUP BY card_id
)
SELECT
COUNT(*) AS tarjetas_impactadas,
COUNT(*) FILTER (WHERE llego_al_tope) AS tarjetas_en_tope,
SUM(gasto_elegible) AS gasto_elegible,
ROUND(SUM(gasto_elegible) * 0.07, 2) AS costo_sin_tope,
SUM(cashback) AS costo_total_cashback,
ROUND(SUM(gasto_elegible) * 0.07, 2) - SUM(cashback) AS ahorro_por_tope
FROM por_tarjeta
) TO 'C:/Reto/outputs/cashback_resumen.csv' (HEADER, DELIMITER ',');

-- 6c) Cashback: cómo cambia el costo según la regla
COPY (
WITH base AS (
SELECT *
FROM stg_transacciones
WHERE pais_emision = 'Chile'
AND fecha >= DATE '2024-05-01'
AND fecha < DATE '2024-06-01'
)
SELECT 1 AS orden, 'Criterio aplicado' AS escenario, COUNT(*) AS tarjetas, SUM(ROUND(LEAST(gasto * 0.07, 50), 2)) AS costo
FROM (SELECT card_id, SUM(monto) AS gasto FROM base WHERE es_compra AND tipo_tarjeta = 'Crédito' AND pais_comercio <> 'Chile' GROUP BY card_id)
UNION ALL
SELECT 2, 'Restando devoluciones', COUNT(*) FILTER (WHERE gasto > 0), SUM(ROUND(GREATEST(LEAST(gasto * 0.07, 50), 0), 2))
FROM (SELECT card_id, SUM(monto) AS gasto FROM base WHERE tipo_tarjeta = 'Crédito' AND pais_comercio <> 'Chile' GROUP BY card_id)
UNION ALL
SELECT 3, 'Usando flag is_xb', COUNT(*), SUM(ROUND(LEAST(gasto * 0.07, 50), 2))
FROM (SELECT card_id, SUM(monto) AS gasto FROM base WHERE es_compra AND tipo_tarjeta = 'Crédito' AND es_xb = 1 GROUP BY card_id)
UNION ALL
SELECT 4, 'Incluyendo débito', COUNT(*), SUM(ROUND(LEAST(gasto * 0.07, 50), 2))
FROM (SELECT card_id, SUM(monto) AS gasto FROM base WHERE es_compra AND pais_comercio <> 'Chile' GROUP BY card_id)
UNION ALL
SELECT 5, 'Tope por compra', COUNT(DISTINCT card_id), ROUND(SUM(LEAST(monto * 0.07, 50)), 2)
FROM base WHERE es_compra AND tipo_tarjeta = 'Crédito' AND pais_comercio <> 'Chile'
UNION ALL
SELECT 6, 'Sin tope', COUNT(*), ROUND(SUM(gasto) * 0.07, 2)
FROM (SELECT card_id, SUM(monto) AS gasto FROM base WHERE es_compra AND tipo_tarjeta = 'Crédito' AND pais_comercio <> 'Chile' GROUP BY card_id)
ORDER BY orden
) TO 'C:/Reto/outputs/cashback_escenarios.csv' (HEADER, DELIMITER ',');
