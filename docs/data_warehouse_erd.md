# Olist Data Warehouse ERD

```mermaid
erDiagram
    DIM_CUSTOMER ||--o{ FCT_ORDER : places
    DIM_DATE ||--o{ FCT_ORDER : purchase_date
    FCT_ORDER ||--o{ FCT_ORDER_ITEM : contains
    FCT_ORDER ||--o{ FCT_PAYMENT : paid_by
    FCT_ORDER ||--o{ FCT_REVIEW : reviewed_by
    DIM_PRODUCT_CATEGORY ||--o{ DIM_PRODUCT : groups
    DIM_PRODUCT ||--o{ FCT_ORDER_ITEM : sold_as
    DIM_SELLER ||--o{ FCT_ORDER_ITEM : fulfills

    DIM_CUSTOMER {
        string customer_id PK
        string customer_unique_id
        int customer_zip_code_prefix
        string customer_city
        string customer_state
    }

    DIM_DATE {
        int date_sk PK
        date date_day
        int year
        int quarter
        int month
        string year_month
        int day_of_month
        int day_of_week
    }

    DIM_PRODUCT_CATEGORY {
        int category_sk PK
        string product_category_name
        string product_category_name_english
    }

    DIM_PRODUCT {
        string product_id PK
        int category_sk FK
        string product_category_name
        string product_category_name_english
        int product_name_length
        int product_description_length
        int product_photos_qty
        int product_weight_g
        int product_length_cm
        int product_height_cm
        int product_width_cm
    }

    DIM_SELLER {
        string seller_id PK
        int seller_zip_code_prefix
        string seller_city
        string seller_state
    }

    FCT_ORDER {
        string order_id PK
        string customer_id FK
        int purchase_date_sk FK
        string order_status
        timestamp order_purchase_at
        timestamp order_approved_at
        timestamp order_delivered_carrier_at
        timestamp order_delivered_customer_at
        timestamp order_estimated_delivery_at
        int delivery_days
        int delivery_delay_days
        boolean delivered_on_time
        int order_item_count
        numeric order_price_value
        numeric order_freight_value
        numeric order_total_value
        numeric payment_value
        numeric avg_review_score
    }

    FCT_ORDER_ITEM {
        string order_id FK
        int order_item_id
        string product_id FK
        string seller_id FK
        timestamp shipping_limit_at
        numeric price
        numeric freight_value
        numeric item_total_value
    }

    FCT_PAYMENT {
        string order_id FK
        int payment_sequential
        string payment_type
        int payment_installments
        numeric payment_value
    }

    FCT_REVIEW {
        string review_line_id PK
        string review_id
        string order_id FK
        int review_sequence_desc
        int review_score
        string review_comment_title
        string review_comment_message
        timestamp review_creation_at
        timestamp review_answer_at
    }
```

Notes:

- `fct_order` is the order-level analytical fact and pre-aggregates item, payment, and review measures to prevent revenue duplication in reporting.
- `fct_order_item`, `fct_payment`, and `fct_review` preserve line-level detail.
- Reviews are modeled with `review_line_id` because the raw data contains repeated `review_id` and repeated `order_id` values.
- `customer_id` is used as the order customer key. `customer_unique_id` remains available for customer-level repeat-purchase analysis.
