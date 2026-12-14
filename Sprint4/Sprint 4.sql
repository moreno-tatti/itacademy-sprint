/* =====================================
   SPRINT 4 - BIGQUERY AVANZADO & ANALYTICS ENGINEERING
   Alumno: Moreno Tatti
===================================== */

/* ===============================================
   NIVEL 1: ENTORNO E INGESTA HÍBRIDA (Code-First)
   =============================================== */

/* ==============================================================
   EJERCICIO 1 - CONSULTA SOBRE TABLAS NO OPTIMIZADA(DIAGNOSTICO)
   ============================================================== */

SELECT *
FROM `sprint3-analytics-mtatti.sprint3_silver.transactions_clean` tr 
JOIN `sprint3-analytics-mtatti.sprint3_silver.companies_clean` co 
     ON tr.business_id = co.company_id
WHERE DATE(tr.transaction_timestamp) = '2022-03-12' AND
      co.country = 'Germany';


/* ======================================================================================
    EJERCICIO 2 - RE-ARQUITECTURA Y OPTIMIZACIÓN DEL ALMACENAMIENTO (PARTITION & CLUSTER)
   ====================================================================================== */

-- Paso 1: Generación de Datos Recientes (Mocking Data) --

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_silver.transactions_clean_recent`
AS  
SELECT * 
EXCEPT (transaction_timestamp),
       TIMESTAMP_SUB(
        CURRENT_TIMESTAMP(), INTERVAL CAST(RAND() * 50 AS INT64) DAY
        ) AS transaction_timestamp
FROM `sprint3-analytics-mtatti.sprint3_silver.transactions_clean`;

-- Paso 2: Creación de la Tabla Optimizada (Partitioning & Clustering) --

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_gold.fact_transactions_optimized`
PARTITION BY 
  DATE(transaction_timestamp)
CLUSTER BY business_id
AS (
  SELECT *
  FROM `sprint3-analytics-mtatti.sprint3_silver.transactions_clean_recent`
);

/* ================================================
    EJERCICIO 3 - LA PRUEBA DEL ALGODON (BENCHMARK)
   ================================================ */

-- consulta en tabla no optimizada --

SELECT *
FROM `sprint3-analytics-mtatti.sprint3_silver.transactions_clean_recent`
WHERE
     DATE(transaction_timestamp) 
     BETWEEN DATE_SUB(CURRENT_DATE() , INTERVAL 30 DAY) 
     AND CURRENT_DATE();

-- consulta en tabla optimizada --
 
SELECT *
FROM `sprint3-analytics-mtatti.sprint3_gold.fact_transactions_optimized`
WHERE
     DATE(transaction_timestamp) 
     BETWEEN DATE_SUB(CURRENT_DATE() , INTERVAL 30 DAY) 
     AND CURRENT_DATE();

/* ====================================================
    EJERCICIO 4 - SMART CACHING (VISTAS MATERIALIZADAS)
   ==================================================== */

-- creamos la vista --

CREATE OR REPLACE MATERIALIZED VIEW `sprint3-analytics-mtatti.sprint3_gold.mv_daily_sales`
AS (
  SELECT
   DATE(transaction_timestamp) AS fecha_transaccion,
   SUM(amount) AS total_ventas
  FROM `sprint3-analytics-mtatti.sprint3_gold.fact_transactions_optimized`
  WHERE declined = 0
  GROUP BY fecha_transaccion
);

-- consulta --

SELECT
  fecha_transaccion,
  ROUND(total_ventas, 2) AS total_ventas
FROM `sprint3-analytics-mtatti.sprint3_gold.mv_daily_sales`
ORDER BY fecha_transaccion DESC;

/* ================================
   NIVEL 2: SQL ANALÍTICO AVANZADO
   ================================ */


/* ======================================================================
    EJERCICIO 1 - PERFILADO DE CLIENTES VIP (MÉTRICAS AGREGADAS CON CTEs)
   ====================================================================== */

WITH vip_stats AS (
  SELECT fto.user_id,
         ROUND(SUM(fto.amount), 2) AS total_gastado,
         COUNT(fto.transaction_id) AS num_compras,
         ROUND(AVG(fto.amount), 2) AS ticket_medio,
         ROUND(MAX(fto.amount), 2) AS max_compra
  FROM `sprint3-analytics-mtatti.sprint3_gold.fact_transactions_optimized` fto
  WHERE declined = 0
  GROUP BY fto.user_id
  HAVING ROUND(SUM(fto.amount), 2) > 500
)
SELECT uc.user_id,
       CONCAT(uc.name, ' ', uc.surname) AS nombre_completo,
       uc.email,
       vs.num_compras,
       vs.ticket_medio,
       vs.max_compra,
       vs.total_gastado
FROM `sprint3-analytics-mtatti.sprint3_silver.users_combined` uc
JOIN vip_stats vs 
  ON uc.user_id = vs.user_id
ORDER BY vs.total_gastado DESC;

/* ======================================================================
    EJERCICIO 2 - ANÁLISIS DE TENDENCIAS (WINDOW FUNCTIONS SOBRE VISTAS)
   ====================================================================== */

WITH daily_sales AS(
  SELECT fecha_transaccion,
       total_ventas,
       LAG(total_ventas) OVER (ORDER BY fecha_transaccion) AS ventas_ayer
  FROM `sprint3-analytics-mtatti.sprint3_gold.mv_daily_sales`
)
SELECT ds.fecha_transaccion AS fecha,
       ROUND(ds.total_ventas, 2) AS ventas_hoy,
       ROUND(ds.ventas_ayer, 2) AS ventas_ayer,
       ROUND(SAFE_DIVIDE(ds.total_ventas - ds.ventas_ayer, ds.ventas_ayer) * 100, 2) AS diff_porcentual
FROM daily_sales ds
ORDER BY fecha_transaccion DESC;

/* ================================================================
    EJERCICIO 3 - TOTALES ACUMULADOS (RUNNING TOTALES SOBRE VISTAS)
   ================================================================ */

SELECT fecha_transaccion AS fecha,
       ROUND(total_ventas, 2) AS ventas_hoy,
       ROUND(SUM(total_ventas) OVER (PARTITION BY EXTRACT(YEAR FROM fecha_transaccion) ORDER BY fecha_transaccion 
       ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS ventas_acumuladas_ytd
FROM `sprint3-analytics-mtatti.sprint3_gold.mv_daily_sales`
ORDER BY fecha_transaccion DESC;

/* ===================================================================
    EJERCICIO 4 - FIDELIZACIÓN Y VALOR DEL CLIENTE (FILTRAJE AVANZADO)
   =================================================================== */

WITH first_3 AS(
  SELECT fto.user_id,
         fto.transaction_timestamp,
         fto.amount,
         ROW_NUMBER() OVER (PARTITION BY fto.user_id ORDER BY fto.transaction_timestamp ASC) AS rn
  FROM `sprint3-analytics-mtatti.sprint3_gold.fact_transactions_optimized` fto
  WHERE declined = 0
  QUALIFY rn <= 3
),
summarizes_sales AS(
  SELECT f3.user_id,
         MAX(CASE WHEN rn = 3 THEN DATE(f3.transaction_timestamp) END) AS fecha_tercera_compra,
         MAX(CASE WHEN rn = 3 THEN f3.amount END) AS importe_tercera_compra,
         ROUND(AVG(f3.amount), 2) AS media_primeras_3_compras,
         COUNT(*) AS num_compras
  FROM first_3 f3
  GROUP BY f3.user_id
  HAVING COUNT(*) = 3  -- de esta manera nos quedamos con los clientes que tienen al menos 3 compras
)
SELECT uc.user_id,
       CONCAT(uc.name, ' ', uc.surname) AS nombre_completo,
       uc.email,
       ss.fecha_tercera_compra,
       ss.importe_tercera_compra,
       ss.media_primeras_3_compras       
FROM `sprint3-analytics-mtatti.sprint3_silver.users_combined` uc
JOIN summarizes_sales ss
  ON uc.user_id = ss.user_id

/* ========================================================
   NIVEL 3: ANALYTICS ENGINEERING (ARRAYS & AUTOMATIZACIÓN)
   ======================================================== */

/* ======================================================================
    EJERCICIO 1 - DESANIDAMIENTO Y APLANAMIENTO DE DATOS (UNNESTING)
   ====================================================================== */

SELECT          -- con esta query verificamos que tipo de datos tiene la tabla products_clean
    column_name,   
    data_type
FROM `sprint3-analytics-mtatti.sprint3_silver.INFORMATION_SCHEMA.COLUMNS`
WHERE table_name = 'products_clean';

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_gold.dim_transactions_flat`
AS
SELECT tr.transaction_id,
       tr.transaction_timestamp,
       tr.amount AS total_ticket,
       product_id,
       pr.name AS product_name,
       pr.price AS product_price
FROM `sprint3-analytics-mtatti.sprint3_gold.fact_transactions_optimized` tr 
CROSS JOIN UNNEST (tr.product_ids) AS product_id
JOIN `sprint3-analytics-mtatti.sprint3_silver.products_clean` pr
  ON product_id = pr.product_id
WHERE declined = 0
ORDER BY tr.transaction_id;

/* =======================================================
    EJERCICIO 2 - EL RANKING DE VENTAS (AGREGACIÓN SIMPLE)
   ======================================================= */

SELECT tf.product_id,
       tf.product_name AS nombre_producto,
       COUNT(*) AS cantidad_vendidas
FROM `sprint3-analytics-mtatti.sprint3_gold.dim_transactions_flat` tf
GROUP BY tf.product_id,
         tf.product_name
ORDER BY cantidad_vendidas DESC,
         tf.product_id
LIMIT 5;

/* ==========================================================
    EJERCICIO 3 - AUTOMATIZACIÓN DEL PIPELINE Y VISUALIZACIÓN
   ========================================================== */

-- creamos la UDF --

CREATE OR REPLACE FUNCTION `sprint3-analytics-mtatti.sprint3_gold.calculate_tax`(
  amount FLOAT64
)
RETURNS FLOAT64
AS (
  amount * 1.21
);

-- actualizamos la tabla dim_transactions_flat --

CREATE OR REPLACE TABLE `sprint3-analytics-mtatti.sprint3_gold.dim_transactions_flat`
AS
SELECT tr.transaction_id,
       tr.transaction_timestamp,
       tr.amount AS total_ticket,
       product_id,
       pr.name AS product_name,
       pr.price AS product_price,
       ROUND(`sprint3-analytics-mtatti.sprint3_gold.calculate_tax`(pr.price), 2) AS product_price_tax_inc
FROM `sprint3-analytics-mtatti.sprint3_gold.fact_transactions_optimized` tr 
CROSS JOIN UNNEST (tr.product_ids) AS product_id
JOIN `sprint3-analytics-mtatti.sprint3_silver.products_clean` pr
  ON product_id = pr.product_id
WHERE declined = 0
ORDER BY tr.transaction_id;