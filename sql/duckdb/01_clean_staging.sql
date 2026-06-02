CREATE SCHEMA IF NOT EXISTS stg;

CREATE OR REPLACE TABLE stg.customers AS
WITH typed AS (
    SELECT
        NULLIF(TRIM(customer_id), '') AS customer_id,
        NULLIF(TRIM(customer_unique_id), '') AS customer_unique_id,
        TRY_CAST(NULLIF(TRIM(customer_zip_code_prefix), '') AS INTEGER) AS customer_zip_code_prefix,
        LOWER(NULLIF(TRIM(customer_city), '')) AS customer_city,
        UPPER(NULLIF(TRIM(customer_state), '')) AS customer_state
    FROM read_parquet('{{RAW_DIR}}/olist_customers_dataset.parquet')
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY customer_unique_id
        ) AS rn
    FROM typed
    WHERE customer_id IS NOT NULL
)
SELECT
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    customer_city,
    customer_state
FROM deduped
WHERE rn = 1;

CREATE OR REPLACE TABLE stg.orders AS
WITH typed AS (
    SELECT
        NULLIF(TRIM(order_id), '') AS order_id,
        NULLIF(TRIM(customer_id), '') AS customer_id,
        LOWER(NULLIF(TRIM(order_status), '')) AS order_status,
        TRY_CAST(NULLIF(TRIM(order_purchase_timestamp), '') AS TIMESTAMP) AS order_purchase_at,
        TRY_CAST(NULLIF(TRIM(order_approved_at), '') AS TIMESTAMP) AS order_approved_at,
        TRY_CAST(NULLIF(TRIM(order_delivered_carrier_date), '') AS TIMESTAMP) AS order_delivered_carrier_at,
        TRY_CAST(NULLIF(TRIM(order_delivered_customer_date), '') AS TIMESTAMP) AS order_delivered_customer_at,
        TRY_CAST(NULLIF(TRIM(order_estimated_delivery_date), '') AS TIMESTAMP) AS order_estimated_delivery_at
    FROM read_parquet('{{RAW_DIR}}/olist_orders_dataset.parquet')
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY order_purchase_at DESC NULLS LAST
        ) AS rn
    FROM typed
    WHERE order_id IS NOT NULL
)
SELECT
    order_id,
    customer_id,
    order_status,
    order_purchase_at,
    order_approved_at,
    order_delivered_carrier_at,
    order_delivered_customer_at,
    order_estimated_delivery_at
FROM deduped
WHERE rn = 1;

CREATE OR REPLACE TABLE stg.products AS
WITH typed AS (
    SELECT
        NULLIF(TRIM(product_id), '') AS product_id,
        LOWER(NULLIF(TRIM(product_category_name), '')) AS product_category_name,
        TRY_CAST(NULLIF(TRIM(product_name_lenght), '') AS INTEGER) AS product_name_length,
        TRY_CAST(NULLIF(TRIM(product_description_lenght), '') AS INTEGER) AS product_description_length,
        TRY_CAST(NULLIF(TRIM(product_photos_qty), '') AS INTEGER) AS product_photos_qty,
        TRY_CAST(NULLIF(TRIM(product_weight_g), '') AS INTEGER) AS product_weight_g,
        TRY_CAST(NULLIF(TRIM(product_length_cm), '') AS INTEGER) AS product_length_cm,
        TRY_CAST(NULLIF(TRIM(product_height_cm), '') AS INTEGER) AS product_height_cm,
        TRY_CAST(NULLIF(TRIM(product_width_cm), '') AS INTEGER) AS product_width_cm
    FROM read_parquet('{{RAW_DIR}}/olist_products_dataset.parquet')
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY product_id
            ORDER BY product_category_name NULLS LAST
        ) AS rn
    FROM typed
    WHERE product_id IS NOT NULL
)
SELECT
    product_id,
    product_category_name,
    product_name_length,
    product_description_length,
    product_photos_qty,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm
FROM deduped
WHERE rn = 1;

CREATE OR REPLACE TABLE stg.sellers AS
WITH typed AS (
    SELECT
        NULLIF(TRIM(seller_id), '') AS seller_id,
        TRY_CAST(NULLIF(TRIM(seller_zip_code_prefix), '') AS INTEGER) AS seller_zip_code_prefix,
        LOWER(NULLIF(TRIM(seller_city), '')) AS seller_city,
        UPPER(NULLIF(TRIM(seller_state), '')) AS seller_state
    FROM read_parquet('{{RAW_DIR}}/olist_sellers_dataset_city.parquet')
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY seller_id
            ORDER BY seller_state, seller_city
        ) AS rn
    FROM typed
    WHERE seller_id IS NOT NULL
)
SELECT
    seller_id,
    seller_zip_code_prefix,
    seller_city,
    seller_state
FROM deduped
WHERE rn = 1;

CREATE OR REPLACE TABLE stg.product_category_translation AS
WITH typed AS (
    SELECT
        LOWER(NULLIF(TRIM(product_category_name), '')) AS product_category_name,
        LOWER(NULLIF(TRIM(product_category_name_english), '')) AS product_category_name_english
    FROM read_parquet('{{RAW_DIR}}/product_category_name_translation.parquet')
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY product_category_name
            ORDER BY product_category_name_english
        ) AS rn
    FROM typed
    WHERE product_category_name IS NOT NULL
)
SELECT
    product_category_name,
    product_category_name_english
FROM deduped
WHERE rn = 1;

CREATE OR REPLACE TABLE stg.order_items AS
WITH typed AS (
    SELECT
        NULLIF(TRIM(order_id), '') AS order_id,
        TRY_CAST(NULLIF(TRIM(order_item_id), '') AS INTEGER) AS order_item_id,
        NULLIF(TRIM(product_id), '') AS product_id,
        NULLIF(TRIM(seller_id), '') AS seller_id,
        TRY_CAST(NULLIF(TRIM(shipping_limit_date), '') AS TIMESTAMP) AS shipping_limit_at,
        TRY_CAST(NULLIF(TRIM(price), '') AS DECIMAL(18, 2)) AS price,
        TRY_CAST(NULLIF(TRIM(freight_value), '') AS DECIMAL(18, 2)) AS freight_value
    FROM read_parquet('{{RAW_DIR}}/olist_order_items_dataset.parquet')
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY order_id, order_item_id
            ORDER BY product_id, seller_id
        ) AS rn
    FROM typed
    WHERE order_id IS NOT NULL
      AND order_item_id IS NOT NULL
)
SELECT
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_at,
    price,
    freight_value
FROM deduped
WHERE rn = 1;

CREATE OR REPLACE TABLE stg.order_payments AS
WITH typed AS (
    SELECT
        NULLIF(TRIM(order_id), '') AS order_id,
        TRY_CAST(NULLIF(TRIM(payment_sequential), '') AS INTEGER) AS payment_sequential,
        LOWER(NULLIF(TRIM(payment_type), '')) AS payment_type,
        TRY_CAST(NULLIF(TRIM(payment_installments), '') AS INTEGER) AS payment_installments,
        TRY_CAST(NULLIF(TRIM(payment_value), '') AS DECIMAL(18, 2)) AS payment_value
    FROM read_parquet('{{RAW_DIR}}/olist_order_payments_dataset.parquet')
),
deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY order_id, payment_sequential
            ORDER BY payment_type, payment_value DESC NULLS LAST
        ) AS rn
    FROM typed
    WHERE order_id IS NOT NULL
      AND payment_sequential IS NOT NULL
)
SELECT
    order_id,
    payment_sequential,
    payment_type,
    payment_installments,
    payment_value
FROM deduped
WHERE rn = 1;

CREATE OR REPLACE TABLE stg.order_reviews AS
WITH typed AS (
    SELECT DISTINCT
        NULLIF(TRIM(review_id), '') AS review_id,
        NULLIF(TRIM(order_id), '') AS order_id,
        TRY_CAST(NULLIF(TRIM(review_score), '') AS INTEGER) AS review_score,
        NULLIF(TRIM(review_comment_title), '') AS review_comment_title,
        NULLIF(TRIM(review_comment_message), '') AS review_comment_message,
        TRY_CAST(NULLIF(TRIM(review_creation_date), '') AS TIMESTAMP) AS review_creation_at,
        TRY_CAST(NULLIF(TRIM(review_answer_timestamp), '') AS TIMESTAMP) AS review_answer_at
    FROM read_parquet('{{RAW_DIR}}/olist_order_reviews_dataset.parquet')
)
SELECT
    MD5(CONCAT_WS(
        '|',
        COALESCE(review_id, ''),
        COALESCE(order_id, ''),
        COALESCE(CAST(review_score AS VARCHAR), ''),
        COALESCE(review_comment_title, ''),
        COALESCE(review_comment_message, ''),
        COALESCE(CAST(review_creation_at AS VARCHAR), ''),
        COALESCE(CAST(review_answer_at AS VARCHAR), '')
    )) AS review_line_id,
    review_id,
    order_id,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_at,
    review_answer_at
FROM typed
WHERE order_id IS NOT NULL;
