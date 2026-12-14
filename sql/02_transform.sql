-- =====================================================================
-- Olist E-Commerce ETL Project  |  PostgreSQL
-- 02_transform.sql  :  Profile, clean and type the data
-- Author: Sami Khalid Obeid
-- =====================================================================
-- Each table follows the same pattern:
--   1) Profile the raw data to find real issues
--   2) Create the clean table with proper types and keys
--   3) Insert cleaned data from the extract layer
--   4) Check the row count
-- =====================================================================


-- =====================================================================
-- 1. CUSTOMER
-- Profiling result: no duplicates, no missing IDs, all zip codes valid,
-- 27 states. 99,441 customer IDs but 96,096 real people.
-- =====================================================================
SELECT
    COUNT(*)                              AS total_rows,
    COUNT(DISTINCT customer_id)           AS distinct_customer_ids,
    COUNT(DISTINCT customer_unique_id)    AS distinct_people,
    COUNT(*) - COUNT(customer_id)         AS missing_customer_id,
    SUM(CASE WHEN customer_zip_code_prefix !~ '^[0-9]{5}$' THEN 1 ELSE 0 END) AS bad_zip_codes,
    SUM(CASE WHEN customer_city <> LOWER(TRIM(customer_city)) THEN 1 ELSE 0 END) AS messy_city_names,
    COUNT(DISTINCT customer_state)        AS distinct_states
FROM extract.customer;

CREATE TABLE transform.customer (
    customer_id               VARCHAR(32)  PRIMARY KEY,
    customer_unique_id        VARCHAR(32)  NOT NULL,
    customer_zip_code_prefix  CHAR(5)      NOT NULL,
    customer_city             VARCHAR(100) NOT NULL,
    customer_state            CHAR(2)      NOT NULL
);

INSERT INTO transform.customer
SELECT
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    INITCAP(TRIM(customer_city)),
    UPPER(TRIM(customer_state))
FROM extract.customer;

SELECT COUNT(*) FROM transform.customer;   -- expected 99441


-- =====================================================================
-- 2. ORDERS
-- Profiling result: no duplicates, no orphan orders, no impossible dates.
-- Missing delivery dates are normal (canceled / in transit orders).
-- Issue: 8 orders marked "delivered" with no delivery date -> flagged.
-- =====================================================================
SELECT order_status, COUNT(*) AS orders
FROM extract.orders
GROUP BY order_status
ORDER BY orders DESC;

CREATE TABLE transform.orders (
    order_id                       TEXT PRIMARY KEY,
    customer_id                    TEXT,
    order_status                   TEXT,
    order_purchase_timestamp       TIMESTAMP,
    order_approved_at              TIMESTAMP,
    order_delivered_carrier_date   TIMESTAMP,
    order_delivered_customer_date  TIMESTAMP,
    order_estimated_delivery_date  TIMESTAMP
);

INSERT INTO transform.orders
SELECT
    order_id,
    customer_id,
    order_status,
    order_purchase_timestamp::timestamp,
    order_approved_at::timestamp,
    order_delivered_carrier_date::timestamp,
    order_delivered_customer_date::timestamp,
    order_estimated_delivery_date::timestamp
FROM extract.orders;

SELECT COUNT(*) FROM transform.orders;     -- expected 99441

-- Flag delivered orders that have no delivery date (do not delete, do not invent dates)
ALTER TABLE transform.orders
ADD COLUMN has_problem BOOLEAN DEFAULT false;

UPDATE transform.orders
SET has_problem = true
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NULL;   -- UPDATE 8

SELECT order_id, order_status, order_delivered_customer_date
FROM transform.orders
WHERE has_problem = true;


-- =====================================================================
-- 3. ORDER_ITEM
-- Profiling result: prices 0.85 - 6,735 and freight 0 - 409.68.
-- No negative or unrealistic values. Only type conversion needed.
-- =====================================================================
SELECT
    COUNT(*)                     AS total_rows,
    MIN(price::numeric)          AS lowest_price,
    MAX(price::numeric)          AS highest_price,
    MIN(freight_value::numeric)  AS lowest_shipping,
    MAX(freight_value::numeric)  AS highest_shipping
FROM extract.order_item;

CREATE TABLE transform.order_item (
    order_id             TEXT,
    order_item_id        INTEGER,
    product_id           TEXT,
    seller_id            TEXT,
    shipping_limit_date  TIMESTAMP,
    price                NUMERIC(10,2),
    freight_value        NUMERIC(10,2),
    PRIMARY KEY (order_id, order_item_id)
);

INSERT INTO transform.order_item
SELECT
    order_id,
    order_item_id::integer,
    product_id,
    seller_id,
    shipping_limit_date::timestamp,
    price::numeric,
    freight_value::numeric
FROM extract.order_item;

SELECT COUNT(*) FROM transform.order_item; -- expected 112650


-- =====================================================================
-- 4. ORDER_PAYMENT
-- Issue: 3 payments with type 'not_defined' and value 0.00 -> excluded.
-- =====================================================================
SELECT payment_type, COUNT(*) AS total
FROM extract.order_payment
GROUP BY payment_type
ORDER BY total DESC;

SELECT *
FROM extract.order_payment
WHERE payment_type = 'not_defined';

CREATE TABLE transform.order_payment (
    order_id              TEXT,
    payment_sequential    INTEGER,
    payment_type          TEXT,
    payment_installments  INTEGER,
    payment_value         NUMERIC(10,2),
    PRIMARY KEY (order_id, payment_sequential)
);

INSERT INTO transform.order_payment
SELECT
    order_id,
    payment_sequential::integer,
    payment_type,
    payment_installments::integer,
    payment_value::numeric
FROM extract.order_payment
WHERE payment_type <> 'not_defined';

SELECT COUNT(*) FROM transform.order_payment;  -- expected 103883


-- =====================================================================
-- 5. ORDER_REVIEWS
-- Issue: 814 repeated review_ids. Investigation showed one review linked
-- to several orders (not true duplicates) -> kept, key = review + order.
-- =====================================================================
SELECT
    COUNT(*)                   AS total_rows,
    COUNT(DISTINCT review_id)  AS distinct_reviews,
    MIN(review_score)          AS lowest_score,
    MAX(review_score)          AS highest_score
FROM extract.order_reviews;

SELECT review_id, COUNT(*) AS times
FROM extract.order_reviews
GROUP BY review_id
HAVING COUNT(*) > 1
ORDER BY times DESC
LIMIT 10;

-- Confirm review_id + order_id is unique (expected 99224)
SELECT COUNT(*)
FROM (SELECT DISTINCT review_id, order_id FROM extract.order_reviews) AS t;

CREATE TABLE transform.order_reviews (
    review_id                TEXT,
    order_id                 TEXT,
    review_score             INTEGER,
    review_comment_title     TEXT,
    review_comment_message   TEXT,
    review_creation_date     TIMESTAMP,
    review_answer_timestamp  TIMESTAMP,
    PRIMARY KEY (review_id, order_id)
);

INSERT INTO transform.order_reviews
SELECT
    review_id,
    order_id,
    review_score::integer,
    review_comment_title,
    review_comment_message,
    review_creation_date::timestamp,
    review_answer_timestamp::timestamp
FROM extract.order_reviews;

SELECT COUNT(*) FROM transform.order_reviews;  -- expected 99224


-- =====================================================================
-- 6. PRODUCT
-- Issues: 610 products with no category -> labeled 'unknown'.
--         2 products with no weight -> kept as NULL (no guessing).
--         Misspelled column names ("lenght") fixed to "length".
-- =====================================================================
SELECT
    COUNT(*)                                 AS total_rows,
    COUNT(DISTINCT product_id)               AS distinct_products,
    COUNT(*) - COUNT(product_category_name)  AS missing_category,
    COUNT(*) - COUNT(product_weight_g)       AS missing_weight
FROM extract.product;

CREATE TABLE transform.product (
    product_id                   TEXT PRIMARY KEY,
    product_category_name        TEXT,
    product_name_length          INTEGER,
    product_description_length   INTEGER,
    product_photos_qty           INTEGER,
    product_weight_g             INTEGER,
    product_length_cm            INTEGER,
    product_height_cm            INTEGER,
    product_width_cm             INTEGER
);

INSERT INTO transform.product
SELECT
    product_id,
    COALESCE(product_category_name, 'unknown'),
    product_name_lenght::integer,
    product_description_lenght::integer,
    product_photos_qty::integer,
    product_weight_g::integer,
    product_length_cm::integer,
    product_height_cm::integer,
    product_width_cm::integer
FROM extract.product;

SELECT COUNT(*) AS total,
       SUM(CASE WHEN product_category_name = 'unknown' THEN 1 ELSE 0 END) AS unknown_category
FROM transform.product;                    -- expected 32951 / 610


-- =====================================================================
-- 7. SELLERS
-- Profiling result: no duplicates, all zip codes valid, 23 states.
-- =====================================================================
SELECT
    COUNT(*)                     AS total_rows,
    COUNT(DISTINCT seller_id)    AS distinct_sellers,
    COUNT(DISTINCT seller_state) AS distinct_states,
    SUM(CASE WHEN seller_zip_code_prefix !~ '^[0-9]{5}$' THEN 1 ELSE 0 END) AS bad_zip_codes
FROM extract.sellers;

CREATE TABLE transform.sellers (
    seller_id               TEXT PRIMARY KEY,
    seller_zip_code_prefix  CHAR(5),
    seller_city             TEXT,
    seller_state            CHAR(2)
);

INSERT INTO transform.sellers
SELECT
    seller_id,
    seller_zip_code_prefix,
    INITCAP(TRIM(seller_city)),
    UPPER(TRIM(seller_state))
FROM extract.sellers;

SELECT COUNT(*) FROM transform.sellers;    -- expected 3095


-- =====================================================================
-- 8. CATEGORY_NAME (Portuguese -> English translation)
-- Issue: 3 product categories had no translation -> added manually.
-- =====================================================================
CREATE TABLE transform.category_name (
    product_category_name          TEXT PRIMARY KEY,
    product_category_name_english  TEXT
);

INSERT INTO transform.category_name
SELECT product_category_name, product_category_name_english
FROM extract.category_name;

-- Categories used by products but missing from the translation table
SELECT DISTINCT product_category_name
FROM transform.product
WHERE product_category_name NOT IN (
    SELECT product_category_name FROM transform.category_name
);

-- Manually added translations (direct translation)
INSERT INTO transform.category_name VALUES
    ('portateis_cozinha_e_preparadores_de_alimentos', 'portable_kitchen_and_food_preparers'),
    ('pc_gamer', 'pc_gamer'),
    ('unknown', 'unknown');


-- =====================================================================
-- 9. GEOLOCATION
-- Issue: 1,000,163 rows for only 19,015 zip codes (~52 rows per zip).
-- Fix: one row per zip code using average coordinates, and remove points
-- outside Brazil's borders. Result: 19,010 zip codes (5 fully invalid).
-- =====================================================================
SELECT
    COUNT(*)                                     AS total_rows,
    COUNT(DISTINCT geolocation_zip_code_prefix)  AS distinct_zip_codes
FROM extract.geolocation;

CREATE TABLE transform.geolocation (
    zip_code_prefix  CHAR(5) PRIMARY KEY,
    latitude         NUMERIC(10,6),
    longitude        NUMERIC(10,6),
    state            CHAR(2)
);

INSERT INTO transform.geolocation
SELECT
    geolocation_zip_code_prefix,
    AVG(geolocation_lat::numeric),
    AVG(geolocation_lng::numeric),
    MAX(UPPER(geolocation_state))
FROM extract.geolocation
WHERE geolocation_lat::numeric BETWEEN -34 AND 6
  AND geolocation_lng::numeric BETWEEN -74 AND -34
GROUP BY geolocation_zip_code_prefix;

SELECT COUNT(*) FROM transform.geolocation;  -- expected 19010
