-- Replace PROJECT_ID before running.

CREATE SCHEMA IF NOT EXISTS `PROJECT_ID.olist_dw`
OPTIONS(location = 'US');

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.dim_customer`
CLUSTER BY customer_state, customer_city AS
SELECT
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    customer_city,
    customer_state
FROM `PROJECT_ID.olist_stg.customers`;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.dim_product_category` AS
WITH categories AS (
    SELECT COALESCE(product_category_name, 'unknown') AS product_category_name
    FROM `PROJECT_ID.olist_stg.products`
    UNION DISTINCT
    SELECT COALESCE(product_category_name, 'unknown') AS product_category_name
    FROM `PROJECT_ID.olist_stg.product_category_translation`
)
SELECT
    ROW_NUMBER() OVER (ORDER BY c.product_category_name) AS category_sk,
    c.product_category_name,
    COALESCE(t.product_category_name_english, c.product_category_name) AS product_category_name_english
FROM categories c
LEFT JOIN `PROJECT_ID.olist_stg.product_category_translation` t
    ON c.product_category_name = t.product_category_name;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.dim_product`
CLUSTER BY product_category_name_english AS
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
FROM `PROJECT_ID.olist_stg.products` p
LEFT JOIN `PROJECT_ID.olist_dw.dim_product_category` c
    ON COALESCE(p.product_category_name, 'unknown') = c.product_category_name;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.dim_seller`
CLUSTER BY seller_state, seller_city AS
SELECT
    seller_id,
    seller_zip_code_prefix,
    seller_city,
    seller_state
FROM `PROJECT_ID.olist_stg.sellers`;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.dim_date` AS
WITH bounds AS (
    SELECT
        MIN(DATE(order_purchase_at)) AS min_date,
        MAX(DATE(order_purchase_at)) AS max_date
    FROM `PROJECT_ID.olist_stg.orders`
    WHERE order_purchase_at IS NOT NULL
)
SELECT
    CAST(FORMAT_DATE('%Y%m%d', date_day) AS INT64) AS date_sk,
    date_day,
    EXTRACT(YEAR FROM date_day) AS year,
    EXTRACT(QUARTER FROM date_day) AS quarter,
    EXTRACT(MONTH FROM date_day) AS month,
    FORMAT_DATE('%Y-%m', date_day) AS year_month,
    EXTRACT(DAY FROM date_day) AS day_of_month,
    EXTRACT(DAYOFWEEK FROM date_day) AS day_of_week
FROM bounds, UNNEST(GENERATE_DATE_ARRAY(min_date, max_date)) AS date_day;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.fct_order_item`
PARTITION BY DATE(shipping_limit_at)
CLUSTER BY seller_id, product_id AS
SELECT
    oi.order_id,
    oi.order_item_id,
    oi.product_id,
    oi.seller_id,
    oi.shipping_limit_at,
    DATE(oi.shipping_limit_at) AS shipping_limit_date,
    oi.price,
    oi.freight_value,
    COALESCE(oi.price, 0) + COALESCE(oi.freight_value, 0) AS item_total_value
FROM `PROJECT_ID.olist_stg.order_items` oi;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.fct_payment`
CLUSTER BY payment_type AS
SELECT
    order_id,
    payment_sequential,
    payment_type,
    payment_installments,
    payment_value
FROM `PROJECT_ID.olist_stg.order_payments`;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.fct_review`
PARTITION BY DATE(review_creation_at)
CLUSTER BY review_score AS
SELECT
    review_line_id,
    review_id,
    order_id,
    ROW_NUMBER() OVER (
        PARTITION BY order_id
        ORDER BY review_answer_at DESC, review_creation_at DESC, review_id
    ) AS review_sequence_desc,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_at,
    review_answer_at
FROM `PROJECT_ID.olist_stg.order_reviews`;

CREATE OR REPLACE TABLE `PROJECT_ID.olist_dw.fct_order`
PARTITION BY DATE(order_purchase_at)
CLUSTER BY order_status, customer_id AS
WITH item_agg AS (
    SELECT
        order_id,
        COUNT(*) AS order_item_count,
        COUNT(DISTINCT product_id) AS distinct_product_count,
        COUNT(DISTINCT seller_id) AS distinct_seller_count,
        SUM(COALESCE(price, 0)) AS order_price_value,
        SUM(COALESCE(freight_value, 0)) AS order_freight_value
    FROM `PROJECT_ID.olist_stg.order_items`
    GROUP BY order_id
),
payment_agg AS (
    SELECT
        order_id,
        COUNT(*) AS payment_count,
        STRING_AGG(DISTINCT payment_type, ', ' ORDER BY payment_type) AS payment_types,
        MAX(payment_installments) AS max_payment_installments,
        SUM(COALESCE(payment_value, 0)) AS payment_value
    FROM `PROJECT_ID.olist_stg.order_payments`
    GROUP BY order_id
),
review_agg AS (
    SELECT
        order_id,
        COUNT(*) AS review_count,
        AVG(review_score) AS avg_review_score
    FROM `PROJECT_ID.olist_stg.order_reviews`
    WHERE review_score IS NOT NULL
    GROUP BY order_id
),
latest_review AS (
    SELECT order_id, review_score AS latest_review_score
    FROM (
        SELECT
            order_id,
            review_score,
            ROW_NUMBER() OVER (
                PARTITION BY order_id
                ORDER BY review_answer_at DESC, review_creation_at DESC, review_id
            ) AS rn
        FROM `PROJECT_ID.olist_stg.order_reviews`
        WHERE review_score IS NOT NULL
    )
    WHERE rn = 1
)
SELECT
    o.order_id,
    o.customer_id,
    CAST(FORMAT_DATE('%Y%m%d', DATE(o.order_purchase_at)) AS INT64) AS purchase_date_sk,
    o.order_status,
    o.order_purchase_at,
    o.order_approved_at,
    o.order_delivered_carrier_at,
    o.order_delivered_customer_at,
    o.order_estimated_delivery_at,
    DATE_DIFF(DATE(o.order_delivered_customer_at), DATE(o.order_purchase_at), DAY) AS delivery_days,
    DATE_DIFF(DATE(o.order_delivered_customer_at), DATE(o.order_estimated_delivery_at), DAY) AS delivery_delay_days,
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
FROM `PROJECT_ID.olist_stg.orders` o
LEFT JOIN item_agg i
    ON o.order_id = i.order_id
LEFT JOIN payment_agg p
    ON o.order_id = p.order_id
LEFT JOIN review_agg r
    ON o.order_id = r.order_id
LEFT JOIN latest_review lr
    ON o.order_id = lr.order_id;

CREATE OR REPLACE VIEW `PROJECT_ID.olist_dw.vw_monthly_sales` AS
SELECT
    d.year_month,
    COUNT(*) AS order_count,
    SUM(IF(o.order_status = 'delivered', 1, 0)) AS delivered_order_count,
    SUM(o.order_item_count) AS item_count,
    SUM(o.order_total_value) AS gross_sales_value,
    SUM(o.payment_value) AS payment_value,
    AVG(o.avg_review_score) AS avg_review_score,
    AVG(CASE WHEN o.delivered_on_time THEN 1.0 WHEN o.delivered_on_time = FALSE THEN 0.0 ELSE NULL END) AS on_time_delivery_rate
FROM `PROJECT_ID.olist_dw.fct_order` o
LEFT JOIN `PROJECT_ID.olist_dw.dim_date` d
    ON o.purchase_date_sk = d.date_sk
GROUP BY d.year_month;

CREATE OR REPLACE VIEW `PROJECT_ID.olist_dw.vw_product_sales` AS
SELECT
    p.product_id,
    p.product_category_name_english,
    COUNT(DISTINCT oi.order_id) AS order_count,
    COUNT(*) AS item_count,
    SUM(oi.price) AS product_revenue,
    SUM(oi.freight_value) AS freight_value,
    AVG(r.review_score) AS avg_review_score
FROM `PROJECT_ID.olist_dw.fct_order_item` oi
LEFT JOIN `PROJECT_ID.olist_dw.dim_product` p
    ON oi.product_id = p.product_id
LEFT JOIN `PROJECT_ID.olist_dw.fct_review` r
    ON oi.order_id = r.order_id
   AND r.review_sequence_desc = 1
GROUP BY p.product_id, p.product_category_name_english;

CREATE OR REPLACE VIEW `PROJECT_ID.olist_dw.vw_seller_performance` AS
SELECT
    s.seller_id,
    s.seller_city,
    s.seller_state,
    COUNT(DISTINCT oi.order_id) AS order_count,
    COUNT(*) AS item_count,
    SUM(oi.price) AS product_revenue,
    SUM(oi.freight_value) AS freight_value,
    AVG(r.review_score) AS avg_review_score
FROM `PROJECT_ID.olist_dw.fct_order_item` oi
LEFT JOIN `PROJECT_ID.olist_dw.dim_seller` s
    ON oi.seller_id = s.seller_id
LEFT JOIN `PROJECT_ID.olist_dw.fct_review` r
    ON oi.order_id = r.order_id
   AND r.review_sequence_desc = 1
GROUP BY s.seller_id, s.seller_city, s.seller_state;
