CREATE SCHEMA IF NOT EXISTS dw;

CREATE OR REPLACE TABLE dw.dim_customer AS
SELECT
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    customer_city,
    customer_state
FROM stg.customers;

CREATE OR REPLACE TABLE dw.dim_product_category AS
WITH categories AS (
    SELECT COALESCE(product_category_name, 'unknown') AS product_category_name
    FROM stg.products
    UNION
    SELECT COALESCE(product_category_name, 'unknown') AS product_category_name
    FROM stg.product_category_translation
)
SELECT
    ROW_NUMBER() OVER (ORDER BY c.product_category_name) AS category_sk,
    c.product_category_name,
    COALESCE(t.product_category_name_english, c.product_category_name) AS product_category_name_english
FROM categories c
LEFT JOIN stg.product_category_translation t
    ON c.product_category_name = t.product_category_name;

CREATE OR REPLACE TABLE dw.dim_product AS
SELECT
    p.product_id,
    c.category_sk,
    COALESCE(p.product_category_name, 'unknown') AS product_category_name,
    COALESCE(c.product_category_name_english, 'unknown') AS product_category_name_english,
    p.product_name_length,
    p.product_description_length,
    p.product_photos_qty,
    p.product_weight_g,
    p.product_length_cm,
    p.product_height_cm,
    p.product_width_cm
FROM stg.products p
LEFT JOIN dw.dim_product_category c
    ON COALESCE(p.product_category_name, 'unknown') = c.product_category_name;

CREATE OR REPLACE TABLE dw.dim_seller AS
SELECT
    seller_id,
    seller_zip_code_prefix,
    seller_city,
    seller_state
FROM stg.sellers;

CREATE OR REPLACE TABLE dw.dim_date AS
WITH bounds AS (
    SELECT
        MIN(CAST(order_purchase_at AS DATE)) AS min_date,
        MAX(CAST(order_purchase_at AS DATE)) AS max_date
    FROM stg.orders
    WHERE order_purchase_at IS NOT NULL
),
dates AS (
    SELECT CAST(date_day AS DATE) AS date_day
    FROM bounds,
    GENERATE_SERIES(bounds.min_date, bounds.max_date, INTERVAL 1 DAY) AS t(date_day)
)
SELECT
    CAST(STRFTIME(date_day, '%Y%m%d') AS INTEGER) AS date_sk,
    date_day,
    EXTRACT(YEAR FROM date_day) AS year,
    EXTRACT(QUARTER FROM date_day) AS quarter,
    EXTRACT(MONTH FROM date_day) AS month,
    STRFTIME(date_day, '%Y-%m') AS year_month,
    EXTRACT(DAY FROM date_day) AS day_of_month,
    EXTRACT(DOW FROM date_day) AS day_of_week
FROM dates;

CREATE OR REPLACE TABLE dw.fct_order_item AS
SELECT
    oi.order_id,
    oi.order_item_id,
    oi.product_id,
    oi.seller_id,
    oi.shipping_limit_at,
    CAST(oi.shipping_limit_at AS DATE) AS shipping_limit_date,
    oi.price,
    oi.freight_value,
    COALESCE(oi.price, 0) + COALESCE(oi.freight_value, 0) AS item_total_value
FROM stg.order_items oi;

CREATE OR REPLACE TABLE dw.fct_payment AS
SELECT
    order_id,
    payment_sequential,
    payment_type,
    payment_installments,
    payment_value
FROM stg.order_payments;

CREATE OR REPLACE TABLE dw.fct_review AS
SELECT
    review_line_id,
    review_id,
    order_id,
    ROW_NUMBER() OVER (
        PARTITION BY order_id
        ORDER BY review_answer_at DESC NULLS LAST, review_creation_at DESC NULLS LAST, review_id
    ) AS review_sequence_desc,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_at,
    review_answer_at
FROM stg.order_reviews;

CREATE OR REPLACE TABLE dw.fct_order AS
WITH item_agg AS (
    SELECT
        order_id,
        COUNT(*) AS order_item_count,
        COUNT(DISTINCT product_id) AS distinct_product_count,
        COUNT(DISTINCT seller_id) AS distinct_seller_count,
        SUM(COALESCE(price, 0)) AS order_price_value,
        SUM(COALESCE(freight_value, 0)) AS order_freight_value
    FROM stg.order_items
    GROUP BY order_id
),
payment_agg AS (
    SELECT
        order_id,
        COUNT(*) AS payment_count,
        STRING_AGG(DISTINCT payment_type, ', ' ORDER BY payment_type) AS payment_types,
        MAX(payment_installments) AS max_payment_installments,
        SUM(COALESCE(payment_value, 0)) AS payment_value
    FROM stg.order_payments
    GROUP BY order_id
),
review_agg AS (
    SELECT
        order_id,
        COUNT(*) AS review_count,
        AVG(review_score) AS avg_review_score
    FROM stg.order_reviews
    WHERE review_score IS NOT NULL
    GROUP BY order_id
),
latest_review AS (
    SELECT
        order_id,
        review_score AS latest_review_score
    FROM (
        SELECT
            order_id,
            review_score,
            ROW_NUMBER() OVER (
                PARTITION BY order_id
                ORDER BY review_answer_at DESC NULLS LAST, review_creation_at DESC NULLS LAST, review_id
            ) AS rn
        FROM stg.order_reviews
        WHERE review_score IS NOT NULL
    )
    WHERE rn = 1
)
SELECT
    o.order_id,
    o.customer_id,
    CAST(STRFTIME(CAST(o.order_purchase_at AS DATE), '%Y%m%d') AS INTEGER) AS purchase_date_sk,
    o.order_status,
    o.order_purchase_at,
    o.order_approved_at,
    o.order_delivered_carrier_at,
    o.order_delivered_customer_at,
    o.order_estimated_delivery_at,
    DATE_DIFF('day', o.order_purchase_at, o.order_delivered_customer_at) AS delivery_days,
    DATE_DIFF('day', o.order_estimated_delivery_at, o.order_delivered_customer_at) AS delivery_delay_days,
    CASE
        WHEN o.order_delivered_customer_at IS NULL THEN NULL
        WHEN o.order_estimated_delivery_at IS NULL THEN NULL
        ELSE o.order_delivered_customer_at <= o.order_estimated_delivery_at
    END AS delivered_on_time,
    COALESCE(i.order_item_count, 0) AS order_item_count,
    COALESCE(i.distinct_product_count, 0) AS distinct_product_count,
    COALESCE(i.distinct_seller_count, 0) AS distinct_seller_count,
    COALESCE(i.order_price_value, 0) AS order_price_value,
    COALESCE(i.order_freight_value, 0) AS order_freight_value,
    COALESCE(i.order_price_value, 0) + COALESCE(i.order_freight_value, 0) AS order_total_value,
    COALESCE(p.payment_count, 0) AS payment_count,
    p.payment_types,
    p.max_payment_installments,
    COALESCE(p.payment_value, 0) AS payment_value,
    COALESCE(r.review_count, 0) AS review_count,
    r.avg_review_score,
    lr.latest_review_score
FROM stg.orders o
LEFT JOIN item_agg i
    ON o.order_id = i.order_id
LEFT JOIN payment_agg p
    ON o.order_id = p.order_id
LEFT JOIN review_agg r
    ON o.order_id = r.order_id
LEFT JOIN latest_review lr
    ON o.order_id = lr.order_id;

CREATE OR REPLACE VIEW dw.vw_monthly_sales AS
SELECT
    d.year_month,
    COUNT(*) AS order_count,
    SUM(CASE WHEN o.order_status = 'delivered' THEN 1 ELSE 0 END) AS delivered_order_count,
    SUM(o.order_item_count) AS item_count,
    SUM(o.order_total_value) AS gross_sales_value,
    SUM(o.payment_value) AS payment_value,
    AVG(o.avg_review_score) AS avg_review_score,
    AVG(CASE WHEN o.delivered_on_time THEN 1.0 WHEN o.delivered_on_time = FALSE THEN 0.0 ELSE NULL END) AS on_time_delivery_rate
FROM dw.fct_order o
LEFT JOIN dw.dim_date d
    ON o.purchase_date_sk = d.date_sk
GROUP BY d.year_month;

CREATE OR REPLACE VIEW dw.vw_product_sales AS
SELECT
    p.product_id,
    p.product_category_name_english,
    COUNT(DISTINCT oi.order_id) AS order_count,
    COUNT(*) AS item_count,
    SUM(oi.price) AS product_revenue,
    SUM(oi.freight_value) AS freight_value,
    AVG(r.review_score) AS avg_review_score
FROM dw.fct_order_item oi
LEFT JOIN dw.dim_product p
    ON oi.product_id = p.product_id
LEFT JOIN dw.fct_review r
    ON oi.order_id = r.order_id
   AND r.review_sequence_desc = 1
GROUP BY p.product_id, p.product_category_name_english;

CREATE OR REPLACE VIEW dw.vw_seller_performance AS
SELECT
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT oi.order_id) AS order_count,
    COUNT(*) AS item_count,
    SUM(oi.price) AS product_revenue,
    SUM(oi.freight_value) AS freight_value,
    AVG(r.review_score) AS avg_review_score
FROM dw.fct_order_item oi
LEFT JOIN dw.dim_seller s
    ON oi.seller_id = s.seller_id
LEFT JOIN dw.fct_review r
    ON oi.order_id = r.order_id
   AND r.review_sequence_desc = 1
GROUP BY s.seller_id, s.seller_city, s.seller_state;
