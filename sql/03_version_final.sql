-- Tabla de países
CREATE OR REPLACE TABLE dim_pais AS
SELECT * FROM (VALUES
('Argentina', 'Argentina', 'Sudamérica'),
('Bolivia', 'Bolivia', 'Sudamérica'),
('Brazil', 'Brasil', 'Sudamérica'),
('Brasil', 'Brasil', 'Sudamérica'),
('Chile', 'Chile', 'Sudamérica'),
('Colombia', 'Colombia', 'Sudamérica'),
('Ecuador', 'Ecuador', 'Sudamérica'),
('Paraguay', 'Paraguay', 'Sudamérica'),
('Peru', 'Perú', 'Sudamérica'),
('Perú', 'Perú', 'Sudamérica'),
('Uruguay', 'Uruguay', 'Sudamérica'),
('Mexico', 'México', 'Norteamérica'),
('México', 'México', 'Norteamérica'),
('Costa Rica', 'Costa Rica', 'Centroamérica'),
('El Salvador', 'El Salvador', 'Centroamérica'),
('Guatemala', 'Guatemala', 'Centroamérica'),
('Honduras', 'Honduras', 'Centroamérica'),
('Nicaragua', 'Nicaragua', 'Centroamérica'),
('Panama', 'Panamá', 'Centroamérica'),
('Panamá', 'Panamá', 'Centroamérica'),
('Republica Dominicana', 'República Dominicana', 'Caribe'),
('República Dominicana', 'República Dominicana', 'Caribe')
) AS t(pais_crudo, pais, region);

-- Tabla de categorías
CREATE OR REPLACE TABLE dim_mcg AS
SELECT
CAST(mcg AS INTEGER) AS mcg_id,
mcg_name
FROM read_xlsx('C:/Reto/mcg_list.xlsx', all_varchar = true);

-- Tabla con datos limpios
CREATE OR REPLACE TABLE stg_transacciones AS
WITH tipado AS (
SELECT
card_id,
product_name,
CASE
WHEN lower(strip_accents(product_type)) IN ('credit', 'credito') THEN 'Crédito'
WHEN lower(strip_accents(product_type)) IN ('debit', 'debito') THEN 'Débito'
END AS tipo_tarjeta,
CAST(amt AS DECIMAL(14, 2)) AS monto,
CAST(is_contactless AS INTEGER) AS es_contactless,
CAST(is_xb AS INTEGER) AS es_xb,
CAST(strptime(replace(prch_date, '-', '/'), '%d/%m/%Y') AS DATE) AS fecha,
ctry_card,
ctry_mrch,
CAST(mcg_id AS INTEGER) AS mcg_id
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
)
SELECT
t.card_id,
t.product_name,
t.tipo_tarjeta,
t.monto,
t.monto > 0 AS es_compra,
t.es_contactless,
t.es_xb,
t.fecha,
'Q' || quarter(t.fecha) || '-' || year(t.fecha) AS trimestre,
pe.pais AS pais_emision,
pe.region AS region_emision,
pc.pais AS pais_comercio,
pc.region AS region_comercio,
t.mcg_id,
IFNULL(m.mcg_name, 'No catalogado') AS mcg_name
FROM tipado t
LEFT JOIN dim_pais pe ON pe.pais_crudo = t.ctry_card
LEFT JOIN dim_pais pc ON pc.pais_crudo = t.ctry_mrch
LEFT JOIN dim_mcg m ON m.mcg_id = t.mcg_id;

-- Revisión de la tabla limpia (todo debe dar 0 menos filas_totales)
SELECT
count(*) AS filas_totales,
count(*) FILTER (WHERE tipo_tarjeta IS NULL) AS tipo_sin_clasificar,
count(*) FILTER (WHERE fecha IS NULL) AS fecha_nula,
count(*) FILTER (WHERE pais_emision IS NULL OR pais_comercio IS NULL) AS pais_sin_mapear
FROM stg_transacciones;

-- 1) Volumen
SELECT
trimestre,
tipo_tarjeta,
COUNT(DISTINCT card_id) AS tarjetas_activas
FROM stg_transacciones
WHERE es_compra
GROUP BY trimestre, tipo_tarjeta
ORDER BY trimestre, tipo_tarjeta;

-- 2) Ticket trimestral
SELECT
trimestre,
COUNT(DISTINCT card_id) AS tarjetas_activas,
SUM(monto) AS gasto_total,
ROUND(SUM(monto) / COUNT(DISTINCT card_id), 2) AS gasto_promedio_por_tarjeta
FROM stg_transacciones
WHERE es_compra
AND tipo_tarjeta = 'Crédito'
GROUP BY trimestre
ORDER BY trimestre;

-- 3) Ticket regional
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
ORDER BY product_name;

-- 4) Top comercios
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
pct_gasto
FROM por_categoria
WHERE mcg_name <> 'No catalogado'
ORDER BY ranking
LIMIT 10;

-- 5) Adopción tecnológica
SELECT
pais_emision,
SUM(monto) AS gasto_total,
SUM(monto) FILTER (WHERE es_contactless = 1) AS gasto_contactless,
ROUND(SUM(monto) FILTER (WHERE es_contactless = 1) / SUM(monto) * 100, 2) AS pct_gasto_contactless
FROM stg_transacciones
WHERE es_compra
GROUP BY pais_emision
ORDER BY pct_gasto_contactless DESC;

-- 6) Cashback campaña mayo 2024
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
FROM por_tarjeta;
