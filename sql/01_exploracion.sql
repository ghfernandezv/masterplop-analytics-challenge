-- 1) Tipos de tarjeta que vienen en la base
SELECT product_type, COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
GROUP BY product_type
ORDER BY filas DESC;

-- 2) Formatos de fecha (cada dígito se reemplaza por 9 para ver el molde)
SELECT regexp_replace(prch_date, '[0-9]', '9', 'g') AS formato, COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
GROUP BY formato;

-- 3) Formatos de hora
SELECT regexp_replace(prch_time, '[0-9]', '9', 'g') AS formato, COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
GROUP BY formato;

-- 4) Países de emisión y de comercio como vienen escritos
SELECT ctry_card, COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
GROUP BY ctry_card
ORDER BY ctry_card;

SELECT ctry_mrch, COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
GROUP BY ctry_mrch
ORDER BY ctry_mrch;

-- 5) Productos
SELECT product_name, COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
GROUP BY product_name
ORDER BY product_name;

-- 6) Montos negativos y en cero
SELECT
COUNT(*) FILTER (WHERE CAST(amt AS DECIMAL(14, 2)) < 0) AS negativos,
SUM(CAST(amt AS DECIMAL(14, 2))) FILTER (WHERE CAST(amt AS DECIMAL(14, 2)) < 0) AS monto_negativo,
COUNT(*) FILTER (WHERE CAST(amt AS DECIMAL(14, 2)) = 0) AS en_cero
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true);

-- 7) MCG que no existen en el maestro
SELECT t.mcg_id, COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true) t
LEFT JOIN read_xlsx('C:/Reto/mcg_list.xlsx', all_varchar = true) m ON m.mcg = t.mcg_id
WHERE m.mcg IS NULL
GROUP BY t.mcg_id;

-- 8) ¿is_xb coincide con comparar país de emisión vs país de comercio?
SELECT
is_xb,
strip_accents(replace(ctry_card, 'Brazil', 'Brasil')) <> strip_accents(replace(ctry_mrch, 'Brazil', 'Brasil')) AS paises_distintos,
COUNT(*) AS filas
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true)
GROUP BY ALL
ORDER BY ALL;

-- 9) Duplicados exactos
SELECT COUNT(*) - COUNT(DISTINCT (card_id, product_name, product_type, amt, is_xb, is_contactless, prch_date, prch_time, ctry_card, ctry_mrch, mrch, mcg_id)) AS duplicados
FROM read_csv('C:/Reto/db_transac.csv', all_varchar = true);
