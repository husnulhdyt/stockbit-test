-- Replace PROJECT_ID before running.

-- Monthly sales and delivery performance.
SELECT
    year_month,
    order_count,
    delivered_order_count,
    gross_sales_value,
    payment_value,
    avg_review_score,
    on_time_delivery_rate
FROM `PROJECT_ID.olist_dw.vw_monthly_sales`
WHERE year_month IS NOT NULL
ORDER BY year_month;

-- Top product categories by revenue.
SELECT
    product_category_name_english,
    COUNT(DISTINCT product_id) AS product_count,
    SUM(order_count) AS order_count,
    SUM(item_count) AS item_count,
    SUM(product_revenue) AS product_revenue,
    AVG(avg_review_score) AS avg_review_score
FROM `PROJECT_ID.olist_dw.vw_product_sales`
GROUP BY product_category_name_english
ORDER BY product_revenue DESC
LIMIT 20;

-- Seller leaderboard.
SELECT
    seller_id,
    seller_city,
    seller_state,
    order_count,
    item_count,
    product_revenue,
    avg_review_score
FROM `PROJECT_ID.olist_dw.vw_seller_performance`
ORDER BY product_revenue DESC
LIMIT 20;

-- Review distribution.
SELECT
    review_score,
    COUNT(*) AS review_count,
    ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_reviews
FROM `PROJECT_ID.olist_dw.fct_review`
WHERE review_score IS NOT NULL
GROUP BY review_score
ORDER BY review_score;
