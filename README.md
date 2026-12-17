# Desafío Analytics Engineer - Masterplop

Análisis de 2,4 millones de transacciones de tarjetas de Masterplop (enero a junio de 2024) para calcular los indicadores pedidos por la gerencia y el costo de la campaña de cashback de mayo de 2024.

**Dashboard en Power BI:** [ver dashboard publicado](https://app.powerbi.com/view?r=eyJrIjoiNDZmMWE0ZDItMTY4My00OTZhLWJiNDItMWVjNmYxMmVmNWI3IiwidCI6ImJhYjBiNjc5LWJkNWYtNGZlOC1iNTE2LWM2YjhiMzE3Yzc4MiIsImMiOjR9)

También está el archivo `dashboard/masterplop_dashboard.pbix` y una versión en PDF (`dashboard/masterplop_dashboard.pdf`).

## Resultados

### Campaña de cashback (mayo 2024)

| Pregunta | Respuesta |
|---|---|
| Costo total del cashback | USD 178.608,88 |
| Tarjetas impactadas | 4.029 tarjetas de crédito chilenas |

Datos adicionales de la campaña:

| | |
|---|---|
| Gasto elegible (compras fuera de Chile) | USD 7.327.231,90 |
| Costo sin el tope de USD 50 | USD 512.906,23 |
| Ahorro generado por el tope | USD 334.297,35 |
| Tarjetas que llegaron al tope | 2.681 (66,5 %) |

### Indicadores

| Indicador | Resultado |
|---|---|
| Volumen | Q1: 46.747 tarjetas de crédito y 8.224 de débito. Q2: 51.037 de crédito y 8.960 de débito |
| Ticket trimestral | Q1: USD 3.232,46 por tarjeta de crédito. Q2: USD 5.024,57 |
| Ticket regional | P1: USD 65,49 · P2: USD 114,07 · P3: USD 180,42 · P4: USD 572,93 · P5: USD 972,29 |
| Top comercios | Supermercados (22,16 %), Restaurantes (17,12 %) y Entretenimiento (13,40 %) encabezan el ranking |
| Adopción tecnológica | México, Colombia, Brasil, Argentina y Chile cerca del 70 %; el resto de los países cerca del 20 % |

## Cómo correrlo

Usé DuckDB desde DBeaver, con una conexión a un archivo `.duckdb` para que las tablas queden guardadas entre sesiones.

1. Copiar `db_transac.csv` y `mcg_list.xlsx` en `C:/Reto/` (o cambiar las rutas en los scripts).
2. Si `read_xlsx` da error, correr antes `INSTALL excel; LOAD excel;`.
3. Ejecutar los scripts completos (Alt + X en DBeaver).

| Archivo | Contenido |
|---|---|
| `sql/01_exploracion.sql` | Consultas para revisar la calidad de los datos |
| `sql/02_consultas_iniciales.sql` | Primera versión: cada KPI con su propia limpieza |
| `sql/03_version_final.sql` | Versión final: tabla con datos limpios y KPIs que leen de ella |
| `sql/04_exportar_dashboard.sql` | Exporta los resultados a CSV (carpeta `outputs`) para el dashboard |
| `dashboard/` | Archivo de Power BI, PDF, tema de colores, logo y fondo |

Para el dashboard: crear la carpeta `C:/Reto/outputs`, correr `03_version_final.sql` y luego `04_exportar_dashboard.sql`. Power BI lee esos CSV.

## Dashboard

El dashboard tiene tres páginas, en el orden en que se presentaría a la gerencia:

1. **Campaña cashback.** Responde el reto principal: costo total, tarjetas impactadas, tarjetas que llegaron al tope y ahorro por el tope. Incluye un gráfico con el costo según distintos criterios de cálculo y la distribución del cashback por tarjeta, donde se ve la acumulación en USD 50.
2. **Indicadores.** Los cinco KPIs pedidos: volumen, ticket trimestral, ticket regional, top 10 de comercios y adopción contactless. Cada gráfico tiene en el subtítulo el hallazgo principal.
3. **Calidad de datos.** Los problemas encontrados en la base, qué se hizo con cada uno y las preguntas abiertas para Masterplop.

Usé los colores de la marca con un significado fijo: azul para lo principal (las respuestas, crédito, alta adopción), morado para lo secundario (débito, ranking, alertas) y amarillo para llamar la atención (baja adopción, distribución del cashback). Los resultados se calculan en SQL y Power BI solo los muestra, para que la lógica de negocio esté en un único lugar.

## Proceso de trabajo

Primero revisé cómo venían los datos (`01_exploracion.sql`) y después resolví cada KPI con una consulta independiente (`02_consultas_iniciales.sql`), cada una con su propio bloque de limpieza.

Al terminar noté que la limpieza se repetía en las 6 consultas y que no siempre era igual. En el Ticket Regional filtraba Sudamérica con una lista de países escrita a mano (en el primer intento se me habían escapado Ecuador y Bolivia), mientras que en Adopción Tecnológica normalizaba los países con un `CASE`. Eso tenía dos problemas: un error había que corregirlo en varios lugares, y dos KPIs podían terminar usando reglas distintas sin notarlo.

Por eso en la versión final (`03_version_final.sql`) armé una tabla con los datos limpios, `stg_transacciones`, donde todas las reglas se aplican una sola vez, junto con una tabla de países (nombre limpio y región) y una de categorías. Los KPIs leen de esa tabla. Verifiqué que las dos versiones dieran los mismos resultados.

Ejemplo con el Volumen. Versión inicial:

```sql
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
```

Versión final:

```sql
SELECT
trimestre,
tipo_tarjeta,
COUNT(DISTINCT card_id) AS tarjetas_activas
FROM stg_transacciones
WHERE es_compra
GROUP BY trimestre, tipo_tarjeta
ORDER BY trimestre, tipo_tarjeta;
```

## Calidad de los datos

| Problema | Qué encontré | Qué hice |
|---|---|---|
| Tipo de tarjeta | 6 formas de escribirlo: Credit, Credito, Crédito, Debit, Debito, Débito | Unificarlo en Crédito y Débito. No hay tarjetas Prepago aunque el diccionario las menciona |
| Países | 22 formas de escribir 17 países (Brasil/Brazil, México/Mexico, Perú/Peru, Panamá/Panama, República/Republica Dominicana) | Tabla de países con el nombre limpio y la región, usada para el país de emisión y el del comercio |
| Fechas | 480.896 filas con `dd-mm-yyyy` y el resto con `dd/mm/yyyy` | Cambiar `-` por `/` y convertir con formato día/mes/año. Las fechas van del 1 de enero al 30 de junio de 2024 |
| Horas | 480.350 filas con `hh.mm.ss` | No se usan en los KPIs |
| Montos negativos | 2.400 filas que suman USD -427.447,20 | Tratarlos como reversas: no son compras. Se marcan con `es_compra` y se excluyen de todos los KPIs |
| MCG 35 | 12.000 filas con un MCG que no existe en el maestro (0,5 % del gasto) | LEFT JOIN para no perderlas y etiquetarlas como "No catalogado" |
| `is_xb` | En el 60 % de las filas no coincide con comparar país de emisión vs país del comercio | No usarlo. Para el cashback uso `ctry_mrch`, como indica el enunciado |
| Duplicados | No hay | - |

Leí el CSV con `all_varchar = true` (todo como texto) para que DuckDB no adivinara los tipos con formatos mezclados. Las conversiones las hago yo con `CAST` y `strptime`, así cada regla queda escrita en el código.

## Decisiones por indicador

**Volumen.** Cuento tarjetas distintas (`COUNT(DISTINCT card_id)`) con al menos una compra en el trimestre. Una tarjeta con 30 compras cuenta como una.

**Ticket trimestral.** Gasto total de crédito del trimestre dividido entre las tarjetas de crédito activas. No uso `AVG(monto)`, porque eso sería el promedio por compra y el indicador pide el gasto por tarjeta.

**Ticket regional.** Aquí sí es el promedio por transacción (`AVG(monto)`), porque se pide el "monto de transacción promedio". "Producto" es `product_name` (P1 a P5), no el tipo de tarjeta. Tomé el país del comercio, porque el enunciado habla de transacciones en países de Sudamérica. Si se quisiera medir el comportamiento de los clientes sudamericanos de Masterplop, compren donde compren, bastaría con cambiar a `region_emision`.

**Top comercios.** El porcentaje se calcula sobre el gasto total, incluido "No catalogado", para que los porcentajes sean reales. "No catalogado" se excluye después, en el ranking, porque no es una categoría que la gerencia pueda usar. Hoy no entraría al top 10 de todas formas, pero la regla queda explícita por si con otros datos pesara más.

**Adopción tecnológica.** Porcentaje del monto pagado con contactless sobre el gasto total, por país de emisión. Usé el país de emisión porque quien decide pagar con contactless es el cliente. Por país del comercio todos los países quedan entre 63 % y 65 % y el indicador no muestra diferencias, porque en cada comercio compran clientes de muchos países.

## Cashback: cómo lo calculé

Condiciones del enunciado y cómo las apliqué:

| Condición | En el código |
|---|---|
| Tarjetas de crédito | `tipo_tarjeta = 'Crédito'` (normalizado) |
| Chilenas | `pais_emision = 'Chile'` |
| Compras de mayo 2024 | `fecha >= '2024-05-01' AND fecha < '2024-06-01'` |
| En comercios fuera de Chile | `pais_comercio <> 'Chile'` (no `is_xb`) |
| Solo compras | `es_compra` (se excluyen las reversas) |
| 7 % con tope de USD 50 por tarjeta | Primero sumo el gasto del mes por tarjeta y después aplico `LEAST(gasto * 0.07, 50)` |

**Supuesto sobre "fuera de Chile".** Se considera compra fuera de Chile cuando el país del comercio (`ctry_mrch`) es distinto de Chile, como indica el enunciado. Con estos datos no es posible distinguir compras presenciales de compras online: una compra en un sitio extranjero hecha desde Chile se clasifica según el país registrado del comercio. Esto podría explicar parte de la diferencia con `is_xb`. Sería útil confirmar con Masterplop qué criterio sigue `is_xb` y si las compras online deberían contar para la campaña.

Lo más importante es el orden del tope: es por tarjeta y por mes, así que primero se suma el gasto de cada tarjeta y después se aplican el 7 % y el tope. El cashback se redondea a 2 decimales por tarjeta, porque es lo que se abona en cada cuenta.

Para ver qué tanto pesa cada decisión, calculé el costo cambiando una regla a la vez:

| Escenario | Tarjetas | Costo (USD) |
|---|---:|---:|
| Criterio aplicado | 4.029 | 178.608,88 |
| Restando devoluciones del mes | 4.029 | 178.471,62 |
| Usando el flag `is_xb` en vez de `ctry_mrch` | 3.958 | 135.321,01 |
| Incluyendo tarjetas de débito | 4.720 | 197.496,98 |
| Tope por compra en vez de por tarjeta | 4.029 | 408.609,00 |
| Sin tope | 4.029 | 512.906,23 |

Lo que más cambia el resultado es el tope y cómo se aplica. Usar `is_xb` habría subestimado el costo en 24 %. Restar o no las reversas casi no cambia nada (0,1 %).

## Hallazgos

- El gasto por tarjeta de crédito subió 55 % de Q1 a Q2, mientras que las tarjetas activas subieron solo 9 %. El crecimiento viene de que los clientes usan más la tarjeta, más que de clientes nuevos.
- El ticket crece de P1 a P5. P4 y P5 hacen pocas transacciones, pero concentran más de la mitad del gasto de crédito en comercios de Sudamérica.
- Dos de cada tres tarjetas de la campaña llegaron al tope, así que el cashback efectivo fue de 2,4 % y no de 7 %. Sin el tope la campaña habría costado casi el triple.
- La adopción de contactless está dividida en dos grupos: cinco países cerca del 70 % y el resto cerca del 20 %. Ahí hay una oportunidad para impulsarlo en Perú, Ecuador, Panamá y Centroamérica.

## AI Log

Usé Claude como apoyo durante el desafío. Estos fueron los usos más útiles:

| Para qué | Qué le pregunté | Cómo me ayudó |
|---|---|---|
| Arrancar con DuckDB | Cómo crear la conexión en DBeaver y cómo ejecutar los scripts | Me explicó la conexión a archivo vs. en memoria y por qué DBeaver cortaba mis consultas en las líneas en blanco |
| Entender funciones | Qué hacen `all_varchar`, `CAST`, `strptime` y `\|\|`, y qué pasa si no los uso | Me mostró los errores que aparecen sin `CAST` y el riesgo de leer el día como mes |
| Revisar mis consultas | Le pasaba mis consultas para que me dijera qué estaba mal sin darme la respuesta | Me hizo ver que en el Ticket Trimestral estaba calculando el promedio por compra y no por tarjeta, y que el INNER JOIN eliminaba el MCG no catalogado del total |
| Diferencia entre filtros | Diferencia entre `WHERE` y `FILTER` dentro de un `SUM` | Entendí por qué con `WHERE` el porcentaje de contactless daba 100 % |
| Organizar el código | Qué es una tabla de staging | Pasé de 6 consultas con la limpieza repetida a una tabla limpia y KPIs cortos |
| Armar el dashboard | Cómo construir el dashboard en Power BI paso a paso, con los colores de la marca | Me guió con la distribución de cada página, la configuración regional para los decimales y el formato de cada visual; las decisiones de diseño (qué mostrar, títulos, textos) las ajusté yo |
