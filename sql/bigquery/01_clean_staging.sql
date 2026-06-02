-- Replace PROJECT_ID before running.
-- Cleansing rules:
-- 1. Trim strings and normalize city/state casing.
-- 2. Convert blank strings to NULL.
-- 3. SAFE_CAST string measures and timestamps into typed columns.
-- 4. De-duplicate natural keys for dimensions and composite fact keys.
-- 5. Rename misspelled raw product columns from "lenght" to "length".

CREATE SCHEMA IF NOT EXISTS `PROJECT_ID.olist_stg`
OPTIONS(location = 'US');

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.customers` AS
SELECT * EXCEPT(rn)
FROM (
    SELECT
        NULLIF(TRIM(customer_id), '') AS customer_id,
        NULLIF(TRIM(customer_unique_id), '') AS customer_unique_id,
        SAFE_CAST(NULLIF(TRIM(customer_zip_code_prefix), '') AS INT64) AS customer_zip_code_prefix,
        LOWER(NULLIF(TRIM(customer_city), '')) AS customer_city,
        UPPER(NULLIF(TRIM(customer_state), '')) AS customer_state,
        ROW_NUMBER() OVER (
            PARTITION BY NULLIF(TRIM(customer_id), '')
            ORDER BY NULLIF(TRIM(customer_unique_id), '')
        ) AS rn
    FROM `PROJECT_ID.olist_raw.customers`
    WHERE NULLIF(TRIM(customer_id), '') IS NOT NULL
)
WHERE rn = 1;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.orders` AS
SELECT * EXCEPT(rn)
FROM (
    SELECT
        NULLIF(TRIM(order_id), '') AS order_id,
        NULLIF(TRIM(customer_id), '') AS customer_id,
        LOWER(NULLIF(TRIM(order_status), '')) AS order_status,
        SAFE_CAST(NULLIF(TRIM(order_purchase_timestamp), '') AS TIMESTAMP) AS order_purchase_at,
        SAFE_CAST(NULLIF(TRIM(order_approved_at), '') AS TIMESTAMP) AS order_approved_at,
        SAFE_CAST(NULLIF(TRIM(order_delivered_carrier_date), '') AS TIMESTAMP) AS order_delivered_carrier_at,
        SAFE_CAST(NULLIF(TRIM(order_delivered_customer_date), '') AS TIMESTAMP) AS order_delivered_customer_at,
        SAFE_CAST(NULLIF(TRIM(order_estimated_delivery_date), '') AS TIMESTAMP) AS order_estimated_delivery_at,
        ROW_NUMBER() OVER (
            PARTITION BY NULLIF(TRIM(order_id), '')
            ORDER BY SAFE_CAST(NULLIF(TRIM(order_purchase_timestamp), '') AS TIMESTAMP) DESC
        ) AS rn
    FROM `PROJECT_ID.olist_raw.orders`
    WHERE NULLIF(TRIM(order_id), '') IS NOT NULL
)
WHERE rn = 1;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.products` AS
SELECT * EXCEPT(rn)
FROM (
    SELECT
        NULLIF(TRIM(product_id), '') AS product_id,
        LOWER(NULLIF(TRIM(product_category_name), '')) AS product_category_name,
        SAFE_CAST(NULLIF(TRIM(product_name_lenght), '') AS INT64) AS product_name_length,
        SAFE_CAST(NULLIF(TRIM(product_description_lenght), '') AS INT64) AS product_description_length,
        SAFE_CAST(NULLIF(TRIM(product_photos_qty), '') AS INT64) AS product_photos_qty,
        SAFE_CAST(NULLIF(TRIM(product_weight_g), '') AS INT64) AS product_weight_g,
        SAFE_CAST(NULLIF(TRIM(product_length_cm), '') AS INT64) AS product_length_cm,
        SAFE_CAST(NULLIF(TRIM(product_height_cm), '') AS INT64) AS product_height_cm,
        SAFE_CAST(NULLIF(TRIM(product_width_cm), '') AS INT64) AS product_width_cm,
        ROW_NUMBER() OVER (
            PARTITION BY NULLIF(TRIM(product_id), '')
            ORDER BY LOWER(NULLIF(TRIM(product_category_name), ''))
        ) AS rn
    FROM `PROJECT_ID.olist_raw.products`
    WHERE NULLIF(TRIM(product_id), '') IS NOT NULL
)
WHERE rn = 1;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.sellers` AS
SELECT * EXCEPT(rn)
FROM (
    SELECT
        NULLIF(TRIM(seller_id), '') AS seller_id,
        SAFE_CAST(NULLIF(TRIM(seller_zip_code_prefix), '') AS INT64) AS seller_zip_code_prefix,
        LOWER(NULLIF(TRIM(seller_city), '')) AS seller_city,
        UPPER(NULLIF(TRIM(seller_state), '')) AS seller_state,
        ROW_NUMBER() OVER (
            PARTITION BY NULLIF(TRIM(seller_id), '')
            ORDER BY UPPER(NULLIF(TRIM(seller_state), '')), LOWER(NULLIF(TRIM(seller_city), ''))
        ) AS rn
    FROM `PROJECT_ID.olist_raw.sellers`
    WHERE NULLIF(TRIM(seller_id), '') IS NOT NULL
)
WHERE rn = 1;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.product_category_translation` AS
SELECT * EXCEPT(rn)
FROM (
    SELECT
        LOWER(NULLIF(TRIM(product_category_name), '')) AS product_category_name,
        LOWER(NULLIF(TRIM(product_category_name_english), '')) AS product_category_name_english,
        ROW_NUMBER() OVER (
            PARTITION BY LOWER(NULLIF(TRIM(product_category_name), ''))
            ORDER BY LOWER(NULLIF(TRIM(product_category_name_english), ''))
        ) AS rn
    FROM `PROJECT_ID.olist_raw.product_category_translation`
    WHERE NULLIF(TRIM(product_category_name), '') IS NOT NULL
)
WHERE rn = 1;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.order_items` AS
SELECT * EXCEPT(rn)
FROM (
    SELECT
        NULLIF(TRIM(order_id), '') AS order_id,
        SAFE_CAST(NULLIF(TRIM(order_item_id), '') AS INT64) AS order_item_id,
        NULLIF(TRIM(product_id), '') AS product_id,
        NULLIF(TRIM(seller_id), '') AS seller_id,
        SAFE_CAST(NULLIF(TRIM(shipping_limit_date), '') AS TIMESTAMP) AS shipping_limit_at,
        SAFE_CAST(NULLIF(TRIM(price), '') AS NUMERIC) AS price,
        SAFE_CAST(NULLIF(TRIM(freight_value), '') AS NUMERIC) AS freight_value,
        ROW_NUMBER() OVER (
            PARTITION BY NULLIF(TRIM(order_id), ''), SAFE_CAST(NULLIF(TRIM(order_item_id), '') AS INT64)
            ORDER BY NULLIF(TRIM(product_id), ''), NULLIF(TRIM(seller_id), '')
        ) AS rn
    FROM `PROJECT_ID.olist_raw.order_items`
    WHERE NULLIF(TRIM(order_id), '') IS NOT NULL
      AND SAFE_CAST(NULLIF(TRIM(order_item_id), '') AS INT64) IS NOT NULL
)
WHERE rn = 1;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.order_payments` AS
SELECT * EXCEPT(rn)
FROM (
    SELECT
        NULLIF(TRIM(order_id), '') AS order_id,
        SAFE_CAST(NULLIF(TRIM(payment_sequential), '') AS INT64) AS payment_sequential,
        LOWER(NULLIF(TRIM(payment_type), '')) AS payment_type,
        SAFE_CAST(NULLIF(TRIM(payment_installments), '') AS INT64) AS payment_installments,
        SAFE_CAST(NULLIF(TRIM(payment_value), '') AS NUMERIC) AS payment_value,
        ROW_NUMBER() OVER (
            PARTITION BY NULLIF(TRIM(order_id), ''), SAFE_CAST(NULLIF(TRIM(payment_sequential), '') AS INT64)
            ORDER BY LOWER(NULLIF(TRIM(payment_type), '')), SAFE_CAST(NULLIF(TRIM(payment_value), '') AS NUMERIC) DESC
        ) AS rn
    FROM `PROJECT_ID.olist_raw.order_payments`
    WHERE NULLIF(TRIM(order_id), '') IS NOT NULL
      AND SAFE_CAST(NULLIF(TRIM(payment_sequential), '') AS INT64) IS NOT NULL
)
WHERE rn = 1;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_stg.order_reviews` AS
WITH typed AS (
    SELECT DISTINCT
        NULLIF(TRIM(review_id), '') AS review_id,
        NULLIF(TRIM(order_id), '') AS order_id,
        SAFE_CAST(NULLIF(TRIM(review_score), '') AS INT64) AS review_score,
        NULLIF(TRIM(review_comment_title), '') AS review_comment_title,
        NULLIF(TRIM(review_comment_message), '') AS review_comment_message,
        SAFE_CAST(NULLIF(TRIM(review_creation_date), '') AS TIMESTAMP) AS review_creation_at,
        SAFE_CAST(NULLIF(TRIM(review_answer_timestamp), '') AS TIMESTAMP) AS review_answer_at
    FROM `PROJECT_ID.olist_raw.order_reviews`
    WHERE NULLIF(TRIM(order_id), '') IS NOT NULL
)
SELECT
    TO_HEX(MD5(CONCAT(
        COALESCE(review_id, ''), '|',
        COALESCE(order_id, ''), '|',
        COALESCE(CAST(review_score AS STRING), ''), '|',
        COALESCE(review_comment_title, ''), '|',
        COALESCE(review_comment_message, ''), '|',
        COALESCE(CAST(review_creation_at AS STRING), ''), '|',
        COALESCE(CAST(review_answer_at AS STRING), '')
    ))) AS review_line_id,
    review_id,
    order_id,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_at,
    review_answer_at
FROM typed;
