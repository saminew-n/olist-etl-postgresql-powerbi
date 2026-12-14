-- =====================================================================
-- Olist E-Commerce ETL Project  |  PostgreSQL
-- 01_extract.sql  :  Create layers + raw (extract) tables
-- Author: Sami Khalid Obeid
-- =====================================================================
-- Layers:
--   extract   -> raw data exactly as in the CSV files (all TEXT)
--   transform -> cleaned data with proper types and constraints
--   load      -> star schema (fact + dimensions) for Power BI
-- =====================================================================

CREATE SCHEMA extract;
CREATE SCHEMA transform;
CREATE SCHEMA load;

-- ---------------------------------------------------------------------
-- Raw tables: every column is TEXT so the load never fails and the
-- original values (e.g. zip codes with leading zeros) are kept as-is.
-- Column order matches the CSV files.
-- ---------------------------------------------------------------------

CREATE TABLE extract.customer (
    customer_id               TEXT,
    customer_unique_id        TEXT,
    customer_zip_code_prefix  TEXT,
    customer_city             TEXT,
    customer_state            TEXT
);

CREATE TABLE extract.orders (
    order_id                       TEXT,
    customer_id                    TEXT,
    order_status                   TEXT,
    order_purchase_timestamp       TEXT,
    order_approved_at              TEXT,
    order_delivered_carrier_date   TEXT,
    order_delivered_customer_date  TEXT,
    order_estimated_delivery_date  TEXT
);

CREATE TABLE extract.order_item (
    order_id             TEXT,
    order_item_id        TEXT,
    product_id           TEXT,
    seller_id            TEXT,
    shipping_limit_date  TEXT,
    price                TEXT,
    freight_value        TEXT
);

CREATE TABLE extract.order_payment (
    order_id              TEXT,
    payment_sequential    TEXT,
    payment_type          TEXT,
    payment_installments  TEXT,
    payment_value         TEXT
);

CREATE TABLE extract.order_reviews (
    review_id                TEXT,
    order_id                 TEXT,
    review_score             TEXT,
    review_comment_title     TEXT,
    review_comment_message   TEXT,
    review_creation_date     TEXT,
    review_answer_timestamp  TEXT
);

-- Note: "lenght" is misspelled in the source file and kept as-is here.
CREATE TABLE extract.product (
    product_id                  TEXT,
    product_category_name       TEXT,
    product_name_lenght         TEXT,
    product_description_lenght  TEXT,
    product_photos_qty          TEXT,
    product_weight_g            TEXT,
    product_length_cm           TEXT,
    product_height_cm           TEXT,
    product_width_cm            TEXT
);

CREATE TABLE extract.sellers (
    seller_id               TEXT,
    seller_zip_code_prefix  TEXT,
    seller_city             TEXT,
    seller_state            TEXT
);

CREATE TABLE extract.category_name (
    product_category_name          TEXT,
    product_category_name_english  TEXT
);

CREATE TABLE extract.geolocation (
    geolocation_zip_code_prefix  TEXT,
    geolocation_lat              TEXT,
    geolocation_lng              TEXT,
    geolocation_city             TEXT,
    geolocation_state            TEXT
);

-- ---------------------------------------------------------------------
-- Load the CSV files.
-- In pgAdmin: right-click each table -> Import/Export Data -> Import,
-- Format = csv, Header = ON, Delimiter = ',', Quote = '"'.
-- Or run these lines in the psql tool (change the folder if needed):
-- ---------------------------------------------------------------------
-- \copy extract.customer       FROM 'C:/data sql/olist_customers_dataset.csv'           WITH (FORMAT csv, HEADER true);
-- \copy extract.orders         FROM 'C:/data sql/olist_orders_dataset.csv'              WITH (FORMAT csv, HEADER true);
-- \copy extract.order_item     FROM 'C:/data sql/olist_order_items_dataset.csv'         WITH (FORMAT csv, HEADER true);
-- \copy extract.order_payment  FROM 'C:/data sql/olist_order_payments_dataset.csv'      WITH (FORMAT csv, HEADER true);
-- \copy extract.order_reviews  FROM 'C:/data sql/olist_order_reviews_dataset.csv'       WITH (FORMAT csv, HEADER true);
-- \copy extract.product        FROM 'C:/data sql/olist_products_dataset.csv'            WITH (FORMAT csv, HEADER true);
-- \copy extract.sellers        FROM 'C:/data sql/olist_sellers_dataset.csv'             WITH (FORMAT csv, HEADER true);
-- \copy extract.category_name  FROM 'C:/data sql/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true);
-- \copy extract.geolocation    FROM 'C:/data sql/olist_geolocation_dataset.csv'         WITH (FORMAT csv, HEADER true);

-- ---------------------------------------------------------------------
-- Validation: actual vs expected row counts (all must match)
-- ---------------------------------------------------------------------
SELECT 'customer' AS table_name, COUNT(*) AS actual, 99441 AS expected FROM extract.customer
UNION ALL SELECT 'orders',         COUNT(*), 99441   FROM extract.orders
UNION ALL SELECT 'order_item',     COUNT(*), 112650  FROM extract.order_item
UNION ALL SELECT 'order_payment',  COUNT(*), 103886  FROM extract.order_payment
UNION ALL SELECT 'order_reviews',  COUNT(*), 99224   FROM extract.order_reviews
UNION ALL SELECT 'product',        COUNT(*), 32951   FROM extract.product
UNION ALL SELECT 'sellers',        COUNT(*), 3095    FROM extract.sellers
UNION ALL SELECT 'geolocation',    COUNT(*), 1000163 FROM extract.geolocation
UNION ALL SELECT 'category_name',  COUNT(*), 71      FROM extract.category_name;
