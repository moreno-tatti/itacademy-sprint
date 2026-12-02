/* =====================================
   SPRINT 3 - BIGQUERY
   Alumno: Moreno Tatti
===================================== */

/* EJERCICIO 1 - ARQUITECTURA DE DATOS */

/* Dataset Silver */

CREATE SCHEMA IF NOT EXISTS `sprint3-analytics-mtatti.sprint3_silver`
OPTIONS(
  location = "EU"
);


/* =====================================
   EJERCICIO 2 - CAPA BRONZE
===================================== */

/* transactions_raw */

CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-mtatti.sprint3_bronze.transactions_raw`
OPTIONS (
  format = 'CSV',
  uris = ['gs://bootcamp-data-analytics-public/ERP/transactions.csv'],
  field_delimiter = ';'
);

/* companies_raw */
CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-mtatti.sprint3_bronze.companies_raw`(
        company_id STRING,
        company_name STRING,
        phone STRING,
        email STRING,
        country STRING,
        website STRING
    ) OPTIONS (
        format = 'CSV',
        uris = ['gs://bootcamp-data-analytics-public/ERP/companies.csv'],
        skip_leading_rows = 1
    );

/* american_users_raw */
CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-mtatti.sprint3_bronze.american_users_raw` 
OPTIONS (
        format = 'CSV',
         uris = ['gs://bootcamp-data-analytics-public/CRM/american_users.csv']
    );

/* european_users_raw */
CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-mtatti.sprint3_bronze.european_users_raw` 
OPTIONS(
        format = 'CSV',
         uris = ['gs://bootcamp-data-analytics-public/CRM/european_users.csv']
    );

/* credit_cards_raw */
CREATE OR REPLACE EXTERNAL TABLE `sprint3-analytics-mtatti.sprint3_bronze.credit_cards_raw` 
OPTIONS(
        format = 'CSV',
         uris = ['gs://bootcamp-data-analytics-public/CRM/credit_cards.csv']
    );

/* =====================================
 EJERCICIO 4 - MATERIALIZACIÓN DE DATOS (CON PROMPT DE GEMINI IA)
 ===================================== */

/* a) Materialización de Datos (Asistido por IA) */

/* transactions_raw_native */

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_bronze.transactions_raw_native`
AS
SELECT * 
FROM `sprint3-analytics-mtatti.sprint3_bronze.transactions_raw`;

/* b) Auditoría de Costes */

/* transactions_raw */

SELECT id
FROM 
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw`;

/* transactions_raw_native */

SELECT id 
FROM 
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw_native`;

/* c) El peligro del LIMIT */

SELECT *
FROM
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw_native`;

SELECT *
FROM
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw_native`
LIMIT 10;

SELECT id 
FROM 
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw_native`;

SELECT *
FROM
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw`;

/* =====================================
 EJERCICIO 5 - ADAPTACION DE SINTAXIS (REPORTING)
 ===================================== */

SELECT 
    DATE(t.timestamp) AS fecha_transaccion,
    ROUND(SUM(t.amount), 2) AS importe_total
FROM `sprint3-analytics-mtatti.sprint3_bronze.transactions_raw_native` t
WHERE
EXTRACT (
        YEAR
        FROM 
              t.timestamp) = 2021
GROUP BY fecha_transaccion
ORDER BY importe_total DESC
LIMIT 5;

/* =====================================
   EJERCICIO 6 - CONSULTAS COMPLEJAS
  ===================================== */

SELECT c.company_name AS nombre_empresa,
       c.country AS pais,
       DATE(t.timestamp) AS fecha_transaccion
FROM 
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw` t
JOIN
`sprint3-analytics-mtatti.sprint3_bronze.companies_raw` c 
ON t.business_id = c.company_id
WHERE
 DATE(
      t.timestamp
    ) IN (
        '2015-04-29',
        '2018-07-20',
        '2024-03-13'
    )
    AND ROUND(t.amount, 2) BETWEEN 100 AND 200;


/* =====================================
   NIVEL 2 - LIMPIEZA Y TRANSFORMACION (ETL)
  ===================================== */

/* =====================================
 EJERCICIO 1 - LIMPIEZA DE productos (DATA QUALITY)
 ===================================== */

CREATE OR REPLACE TABLE 
`sprint3-analytics-mtatti.sprint3_silver.productos_clean` 
AS
SELECT pr.id AS product_id,
    pr.product_name AS name,
    pr.price,
    pr.colour,
    pr.weight,
    SAFE_CAST(
        REPLACE(pr.warehouse_id, 'WH-', '') AS INT64
    ) AS warehouse_id,
    pr.category,
    pr.brand,
    pr.cost,
    pr.launch_date                                                
FROM
`sprint3-analytics-mtatti.sprint3_bronze.products_raw` pr;


/* =====================================
 EJERCICIO 2 - LIMPIEZA DE transactions (CAPA SILVER)
 ===================================== */

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_silver.transactions_clean` 
AS       
SELECT tr.id AS transaction_id,
    tr.card_id,
    tr.business_id,
    tr.timestamp AS transaction_timestamp,
    IFNULL(SAFE_CAST(tr.amount AS FLOAT64), 0) AS amount,
    tr.declined,
    ARRAY(
        SELECT SAFE_CAST(TRIM(product_id) AS INT64)
        FROM UNNEST(SPLIT(tr.product_ids, ',')
    ) AS product_id
) AS product_ids,
    tr.user_id,
    SAFE_CAST(tr.lat AS FLOAT64) AS lat,
    SAFE_CAST(tr.longitude AS FLOAT64) AS longitude
FROM
`sprint3-analytics-mtatti.sprint3_bronze.transactions_raw` tr;


SELECT                     -- cantificamos cuantos productos hay en cada array
     transaction_id,
     product_ids,
     ARRAY_LENGTH(product_ids) AS num_products
FROM `sprint3-analytics-mtatti.sprint3_silver.transactions_clean`
LIMIT 5;

/* =====================================
 EJERCICIO 3 - UNIFICACION DE USUARIOS (UNION)
 ===================================== */

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_silver.users_combined` 
AS
SELECT au.id AS user_id,
    au.name,
    au.surname,
    au.phone,
    au.email,
    SAFE.PARSE_DATE('%b %d, %Y', au.birth_date) AS birth_date,
    au.country,
    au.city,
    au.postal_code,
    au.address,
    'America' AS origin
FROM `sprint3-analytics-mtatti.sprint3_bronze.american_users_raw` au
UNION ALL
SELECT eu.id AS user_id,
    eu.name,
    eu.surname,
    eu.phone,
    eu.email,
    SAFE.PARSE_DATE('%b %d, %Y', eu.birth_date) AS birth_date,
    eu.country,
    eu.city,
    eu.postal_code,
    eu.address,
    'Europe' AS origin
FROM `sprint3-analytics-mtatti.sprint3_bronze.european_users_raw` eu;

/* =====================================
 EJERCICIO 4 - MATERIALIZACION DE COMPAÑIAS Y TARJETA DE CREDITOS
 ===================================== */

/* companies_raw */

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_silver.companies_clean` 
AS 
SELECT c.company_id,
    c.company_name,
    c.phone,
    c.email,
    c.country,
    c.website
FROM `sprint3-analytics-mtatti.sprint3_bronze.companies_raw` c;


/* credit_cards_raw */

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_silver.credit_cards_clean` 
AS
SELECT cc.id AS card_id,
    cc.user_id,
    cc.iban,
    cc.pan,
    cc.pin,
    cc.cvv,
    cc.track_1,
    cc.track_2,
    cc.expiring_date
FROM `sprint3-analytics-mtatti.sprint3_bronze.credit_cards_raw` cc;


/* comprobamos que las tablas companies_clean y credit_cards_clean sean nativas */

SELECT
  table_name,
  table_type
FROM
  `sprint3-analytics-mtatti.sprint3_silver.INFORMATION_SCHEMA.TABLES`
WHERE
  table_name IN ('companies_clean', 'credit_cards_clean');


/* =====================================
   NIVEL 3 - PRESENTACION DE DATOS Y CREACION DE VISTA
  ===================================== */


/* =====================================
 EJERCICIO 1 - LA VISTA DE MARKETING (LOGICA DE NEGOCIO)
 ===================================== */

CREATE OR REPLACE VIEW `sprint3-analytics-mtatti.sprint3_gold.v_marketing_kpis` --creamos la vista
AS
SELECT c.company_name AS nombre_empresa,
    c.phone AS telefono_de_contacto,
    c.country AS pais,
    ROUND(AVG(IFNULL(t.amount, 0)), 2) AS media_compra,
    CASE
        WHEN ROUND(AVG(IFNULL(t.amount, 0)), 2) > 260 THEN 'Premium'
        ELSE 'Standard'
    END AS client_tier
FROM `sprint3-analytics-mtatti.sprint3_silver.companies_clean` c
LEFT JOIN `sprint3-analytics-mtatti.sprint3_silver.transactions_clean` t 
ON c.company_id = t.business_id
GROUP BY c.company_id,
    c.company_name,
    c.phone,
    c.country;


SELECT *            --consulta
FROM `sprint3-analytics-mtatti.sprint3_gold.v_marketing_kpis`
ORDER BY client_tier ASC,
    media_compra DESC;

/* =====================================
 EJERCICIO 2 - RANKING DE LOS PRODUCTOS (LA POTENZA DE LOS ARRAYS)
 ===================================== */

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_gold.product_sales_ranking` 
AS
SELECT pc.product_id,
       pc.name,
       ROUND(pc.price, 2) AS precio,
       pc.colour AS color,
       COUNT(tc_product.product_id) AS cantidad_vendida
FROM `sprint3-analytics-mtatti.sprint3_silver.products_clean` pc
LEFT JOIN (
        SELECT product_id
        FROM `sprint3-analytics-mtatti.sprint3_silver.transactions_clean` tc,
               UNNEST(tc.product_ids) AS product_id) tc_product 
ON pc.product_id = tc_product.product_id
GROUP BY pc.product_id,
         pc.name,
         ROUND(pc.price, 2),
         pc.colour
ORDER BY cantidad_vendida DESC;