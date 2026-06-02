# Data Quality And Modeling Notes

## Raw Data Profile

The supplied archive contains Parquet files, not CSV files. The same ingestion and cleansing approach applies for CSV, but the local implementation reads the provided Parquet files directly.

| Raw table | Rows | Important notes |
| --- | ---: | --- |
| `olist_customers_dataset` | 99,441 | `customer_id` is unique. |
| `olist_orders_dataset` | 99,441 | `order_id` is unique. 2,965 orders have no customer delivery timestamp, mainly non-delivered statuses. |
| `olist_order_items_dataset` | 112,650 | `(order_id, order_item_id)` is unique. |
| `olist_order_payments_dataset` | 103,886 | `(order_id, payment_sequential)` is unique. |
| `olist_order_reviews_dataset` | 100,000 | `review_id` repeats 802 times; `order_id` repeats 555 times. Modeled as a line-level review fact. |
| `olist_products_dataset` | 32,951 | `product_id` is unique. 610 products have no category. |
| `olist_sellers_dataset_city` | 3,095 | `seller_id` is unique. |
| `product_category_name_translation` | 71 | Product category translation lookup. |

## Cleansing Rules

- Trim all string identifiers and convert blank strings to `NULL`.
- Normalize city names to lower case and state codes to upper case.
- Cast dates/timestamps from strings into timestamp types.
- Cast numeric measures into integer or decimal/numeric types.
- Rename misspelled product columns from `lenght` to `length`.
- De-duplicate dimension natural keys and composite fact keys with deterministic `ROW_NUMBER` rules.
- Preserve repeated reviews by generating `review_line_id`; do not collapse them into the order fact.
- Map missing product categories to `unknown` in the product category dimension.

## Warehouse Grain

| Table | Grain |
| --- | --- |
| `dw.dim_customer` | One row per raw `customer_id`. |
| `dw.dim_product_category` | One row per normalized product category. |
| `dw.dim_product` | One row per `product_id`. |
| `dw.dim_seller` | One row per `seller_id`. |
| `dw.dim_date` | One row per purchase date. |
| `dw.fct_order` | One row per `order_id`. |
| `dw.fct_order_item` | One row per `(order_id, order_item_id)`. |
| `dw.fct_payment` | One row per `(order_id, payment_sequential)`. |
| `dw.fct_review` | One row per distinct review event. |

## Local Validation Result

After building the local DuckDB warehouse:

| Check | Result |
| --- | ---: |
| `dw.fct_order` rows | 99,441 |
| `dw.fct_order_item` rows | 112,650 |
| `dw.fct_payment` rows | 103,886 |
| `dw.fct_review` rows | 100,000 |
| Orders without customer dimension | 0 |
| Items without product dimension | 0 |
| Items without seller dimension | 0 |
| Gross sales value | 15,843,510.24 |
| Payment value | 16,008,872.12 |
| Delivered orders | 96,478 |

`payment_value` is higher than item plus freight value because payments include voucher and multi-payment behavior that does not always reconcile one-to-one with the item totals.
