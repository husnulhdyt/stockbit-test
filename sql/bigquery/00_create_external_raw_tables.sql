-- Replace PROJECT_ID and BUCKET_NAME before running.
-- Upload the raw Parquet files to: gs://BUCKET_NAME/olist/raw/

CREATE SCHEMA IF NOT EXISTS `PROJECT_ID.olist_raw`
OPTIONS(location = 'US');

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.customers`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/olist_customers_dataset.parquet']
);

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.orders`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/olist_orders_dataset.parquet']
);

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.order_items`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/olist_order_items_dataset.parquet']
);

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.order_payments`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/olist_order_payments_dataset.parquet']
);

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.order_reviews`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/olist_order_reviews_dataset.parquet']
);

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.products`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/olist_products_dataset.parquet']
);

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.sellers`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/olist_sellers_dataset_city.parquet']
);

CREATE OR REPLACE EXTERNAL TABLE `PROJECT_ID.olist_raw.product_category_translation`
OPTIONS (
    format = 'PARQUET',
    uris = ['gs://BUCKET_NAME/olist/raw/product_category_name_translation.parquet']
);
