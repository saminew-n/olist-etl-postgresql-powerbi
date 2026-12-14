-- =====================================================================
-- Olist E-Commerce ETL Project  |  PostgreSQL
-- 03_load.sql  :  Star schema for Power BI
-- Author: Sami Khalid Obeid
-- =====================================================================
--
--              dim_customer
--                   |
--   dim_seller - fact_sales - dim_product
--                   |
--               dim_date
--
-- Grain of fact_sales: one row per product sold in an order.
-- =====================================================================


-- ---------------------------------------------------------------------
-- DIMENSION: customer
-- ---------------------------------------------------------------------
CREATE TABLE load.dim_customer AS
SELECT
    customer_id,
    customer_unique_id,
    customer_city,
    customer_state
FROM transform.customer;

ALTER TABLE load.dim_customer ADD PRIMARY KEY (customer_id);

SELECT COUNT(*) FROM load.dim_customer;    -- expected 99441


-- ---------------------------------------------------------------------
-- DIMENSION: product (with English category name)
-- ---------------------------------------------------------------------
CREATE TABLE load.dim_product AS
SELECT
    p.product_id,
    c.product_category_name_english AS category,
    p.product_weight_g,
    p.product_photos_qty
FROM transform.product p
LEFT JOIN transform.category_name c
    ON p.product_category_name = c.product_category_name;

ALTER TABLE load.dim_product ADD PRIMARY KEY (product_id);

SELECT COUNT(*) FROM load.dim_product;     -- expected 32951


-- ---------------------------------------------------------------------
-- DIMENSION: seller
-- ---------------------------------------------------------------------
CREATE TABLE load.dim_seller AS
SELECT
    seller_id,
    seller_city,
    seller_state
FROM transform.sellers;

ALTER TABLE load.dim_seller ADD PRIMARY KEY (seller_id);

SELECT COUNT(*) FROM load.dim_seller;      -- expected 3095


-- ---------------------------------------------------------------------
-- DIMENSION: date (generated, one row per day 2016-2018)
-- ---------------------------------------------------------------------
CREATE TABLE load.dim_date AS
SELECT
    d::date                        AS date,
    EXTRACT(YEAR FROM d)::int      AS year,
    EXTRACT(QUARTER FROM d)::int   AS quarter,
    EXTRACT(MONTH FROM d)::int     AS month,
    TO_CHAR(d, 'Month')            AS month_name,
    TO_CHAR(d, 'Day')              AS day_name
FROM generate_series('2016-01-01'::date, '2018-12-31'::date, '1 day') AS d;

ALTER TABLE load.dim_date ADD PRIMARY KEY (date);

SELECT * FROM load.dim_date LIMIT 5;


-- ---------------------------------------------------------------------
-- FACT: sales (with calculated delivery metrics)
-- ---------------------------------------------------------------------
CREATE TABLE load.fact_sales AS
SELECT
    i.order_id,
    i.order_item_id,
    o.customer_id,
    i.product_id,
    i.seller_id,
    o.order_purchase_timestamp::date  AS order_date,
    o.order_status,
    i.price,
    i.freight_value,
    i.price + i.freight_value         AS total_value,
    o.order_delivered_customer_date::date - o.order_purchase_timestamp::date AS delivery_days,
    CASE
        WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date THEN true
        ELSE false
    END                               AS is_late,
    o.has_problem
FROM transform.order_item i
JOIN transform.orders o ON i.order_id = o.order_id;

ALTER TABLE load.fact_sales ADD PRIMARY KEY (order_id, order_item_id);

SELECT COUNT(*) FROM load.fact_sales;      -- expected 112650


-- =====================================================================
-- FINAL VALIDATION
-- =====================================================================

-- 1) Row counts
SELECT 'dim_customer' AS table_name, COUNT(*) AS rows FROM load.dim_customer
UNION ALL SELECT 'dim_product', COUNT(*) FROM load.dim_product
UNION ALL SELECT 'dim_seller',  COUNT(*) FROM load.dim_seller
UNION ALL SELECT 'dim_date',    COUNT(*) FROM load.dim_date
UNION ALL SELECT 'fact_sales',  COUNT(*) FROM load.fact_sales;

-- 2) Referential integrity: every sale must link to all dimensions (all 0)
SELECT
    SUM(CASE WHEN c.customer_id IS NULL THEN 1 ELSE 0 END) AS no_customer,
    SUM(CASE WHEN p.product_id  IS NULL THEN 1 ELSE 0 END) AS no_product,
    SUM(CASE WHEN s.seller_id   IS NULL THEN 1 ELSE 0 END) AS no_seller,
    SUM(CASE WHEN d.date        IS NULL THEN 1 ELSE 0 END) AS no_date
FROM load.fact_sales f
LEFT JOIN load.dim_customer c ON f.customer_id = c.customer_id
LEFT JOIN load.dim_product  p ON f.product_id  = p.product_id
LEFT JOIN load.dim_seller   s ON f.seller_id   = s.seller_id
LEFT JOIN load.dim_date     d ON f.order_date  = d.date;
