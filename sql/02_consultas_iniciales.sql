-- Primera versión: cada KPI con su propia limpieza.
-- La versión final está en 03_version_final.sql

-- 1) Volumen
WITH limpio AS (
    SELECT
        card_id,
        CASE
            WHEN lower(strip_accents(product_type)) IN ('credit', 'credito') THEN 'Crédito'
            WHEN lower(strip_accents(product_type)) IN ('debit',  'debito')  THEN 'Débito'
        END AS tipo_tarjeta,
        CAST(strptime(replace(prch_date, '-', '/'), '%d/%m/%Y') AS DATE) AS fecha,
        CAST(amt AS DECIMAL(14, 2)) AS monto
    FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
)
SELECT
    'Q' || quarter(fecha) || '-' || year(fecha) AS trimestre,
    tipo_tarjeta,
    COUNT(DISTINCT card_id) AS tarjetas_activas
FROM limpio
WHERE monto > 0
GROUP BY trimestre, tipo_tarjeta
ORDER BY trimestre, tipo_tarjeta;

-- 2) Ticket trimestral
WITH limpio AS (
    SELECT
        card_id,
        CASE
            WHEN lower(strip_accents(product_type)) IN ('credit', 'credito') THEN 'Crédito'
            WHEN lower(strip_accents(product_type)) IN ('debit',  'debito')  THEN 'Débito'
        END AS tipo_tarjeta,
        CAST(strptime(replace(prch_date, '-', '/'), '%d/%m/%Y') AS DATE) AS fecha,
        CAST(amt AS DECIMAL(14, 2)) AS monto
    FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
)
SELECT
    'Q' || quarter(fecha) || '-' || year(fecha) AS trimestre,
    COUNT(DISTINCT card_id) AS tarjetas_activas,
    ROUND(sum(monto)) AS gasto_total,
    ROUND(sum(monto)/ tarjetas_activas,2) AS promedio
FROM limpio
WHERE monto > 0
AND tipo_tarjeta = 'Crédito'
GROUP BY trimestre
ORDER BY trimestre;

-- 3) Ticket regional
WITH limpio AS (
    SELECT
        card_id,
        CASE
            WHEN lower(strip_accents(product_type)) IN ('credit', 'credito') THEN 'Crédito'
            WHEN lower(strip_accents(product_type)) IN ('debit',  'debito')  THEN 'Débito'
        END AS tipo_tarjeta,
        CAST(strptime(replace(prch_date, '-', '/'), '%d/%m/%Y') AS DATE) AS fecha,
        CAST(amt AS DECIMAL(14, 2)) AS monto,
        ctry_mrch,
        product_name
    FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
)
SELECT
    COUNT(*) AS transacciones,
    ROUND(sum(monto)) AS gasto_total,
    product_name,
    ROUND(sum(monto)/ transacciones,2) AS promedio
FROM limpio
WHERE monto > 0
AND tipo_tarjeta = 'Crédito'
AND ctry_mrch IN ('Brazil','Brasil','Argentina','Colombia','Chile','Peru','Perú','Uruguay','Paraguay', 'Ecuador','Bolivia')
GROUP BY product_name
ORDER BY product_name;

-- 4) Top comercios
WITH limpio AS (
    SELECT
        card_id,
        CASE
            WHEN lower(strip_accents(product_type)) IN ('credit', 'credito') THEN 'Crédito'
            WHEN lower(strip_accents(product_type)) IN ('debit',  'debito')  THEN 'Débito'
        END AS tipo_tarjeta,
        CAST(strptime(replace(prch_date, '-', '/'), '%d/%m/%Y') AS DATE) AS fecha,
        CAST(amt AS DECIMAL(14, 2)) AS monto,
        ctry_mrch,
        mcg_id
    FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
    WHERE monto > 0
),
categorias AS (
    SELECT mcg, mcg_name
    FROM read_xlsx('C:/Reto/mcg_list.xlsx', all_varchar = true)
),
unido AS (
    SELECT
        IFNULL(categorias.mcg_name, 'No catalogado') AS nombre,
        SUM(monto) AS monto_categoria
    FROM limpio TRANSC
    LEFT JOIN categorias ON categorias.mcg = TRANSC.mcg_id
    GROUP BY nombre
),
con_porcentaje AS (
    SELECT
        nombre,
        monto_categoria,
        ROUND(monto_categoria / SUM(monto_categoria) OVER () * 100, 2) AS pct_gasto
    FROM unido
)
SELECT
    ROW_NUMBER() OVER (ORDER BY pct_gasto DESC) AS ranking,
    nombre,
    pct_gasto
FROM con_porcentaje
WHERE nombre <> 'No catalogado'
ORDER BY ranking
LIMIT 10;

-- 5) Adopción tecnológica
WITH limpio AS (
    SELECT
        CAST(amt AS DECIMAL(14, 2)) AS monto,
        CAST(is_contactless AS INTEGER) AS es_contactless,
        CASE strip_accents(ctry_card)
            WHEN 'Brazil' THEN 'Brasil'
            WHEN 'Mexico' THEN 'México'
            WHEN 'Peru' THEN 'Perú'
            WHEN 'Panama' THEN 'Panamá'
            WHEN 'Republica Dominicana' THEN 'República Dominicana'
            ELSE strip_accents(ctry_card)
        END AS pais_emision
    FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
    WHERE CAST(amt AS DECIMAL(14, 2)) > 0
)
SELECT
    pais_emision,
    SUM(monto) AS gasto_total,
    SUM(monto) FILTER (WHERE es_contactless = 1) AS gasto_contactless,
    ROUND(SUM(monto) FILTER (WHERE es_contactless = 1) / SUM(monto) * 100, 2) AS pct_gasto_contactless
FROM limpio
GROUP BY pais_emision
ORDER BY pct_gasto_contactless DESC;

-- 6) Cashback campaña mayo 2024
WITH transacciones AS (
    SELECT
        CAST(amt AS DECIMAL(14, 2)) AS monto,
        CAST(strptime(replace(prch_date, '-', '/'), '%d/%m/%Y') AS DATE) AS fecha,
        card_id,
        CASE
            WHEN lower(strip_accents(product_type)) IN ('credit', 'credito') THEN 'Crédito'
            WHEN lower(strip_accents(product_type)) IN ('debit',  'debito')  THEN 'Débito'
        END AS tipo_tarjeta,
    FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
    WHERE CAST(amt AS DECIMAL(14, 2)) > 0
    AND ctry_card = 'Chile'
    AND ctry_mrch <> 'Chile'
    AND CAST(strptime(replace(prch_date, '-', '/'), '%d/%m/%Y') AS DATE) BETWEEN DATE '2024-05-01' AND DATE '2024-05-31'
    AND tipo_tarjeta = 'Crédito'
),
tarjeta_tran AS (
	SELECT
	SUM(monto) AS total,
	card_id
	FROM transacciones
	GROUP BY card_id
)
SELECT
SUM(CASE WHEN total*0.07 > 50 THEN 50 ELSE total*0.07 END) AS CASHBACK,
COUNT(card_id) AS total_tarjetas
FROM tarjeta_tran;
