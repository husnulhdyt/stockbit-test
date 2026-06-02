#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
from decimal import Decimal
from pathlib import Path

import duckdb


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DB_PATH = PROJECT_ROOT / "warehouse" / "olist.duckdb"


def to_jsonable(value):
    if isinstance(value, Decimal):
        return float(value)
    return value


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Validate key Olist warehouse checks.")
    parser.add_argument("--db-path", type=Path, default=DEFAULT_DB_PATH, help="DuckDB database path.")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    conn = duckdb.connect(str(args.db_path))
    try:
        checks = {
            "dw.fct_order rows": "SELECT COUNT(*) FROM dw.fct_order",
            "dw.fct_order_item rows": "SELECT COUNT(*) FROM dw.fct_order_item",
            "dw.fct_payment rows": "SELECT COUNT(*) FROM dw.fct_payment",
            "dw.fct_review rows": "SELECT COUNT(*) FROM dw.fct_review",
            "orders without customer dimension": """
                SELECT COUNT(*)
                FROM dw.fct_order o
                LEFT JOIN dw.dim_customer c ON o.customer_id = c.customer_id
                WHERE c.customer_id IS NULL
            """,
            "items without product dimension": """
                SELECT COUNT(*)
                FROM dw.fct_order_item oi
                LEFT JOIN dw.dim_product p ON oi.product_id = p.product_id
                WHERE p.product_id IS NULL
            """,
            "items without seller dimension": """
                SELECT COUNT(*)
                FROM dw.fct_order_item oi
                LEFT JOIN dw.dim_seller s ON oi.seller_id = s.seller_id
                WHERE s.seller_id IS NULL
            """,
            "gross sales value": "SELECT SUM(order_total_value) FROM dw.fct_order",
            "payment value": "SELECT SUM(payment_value) FROM dw.fct_order",
            "delivered orders": "SELECT COUNT(*) FROM dw.fct_order WHERE order_status = 'delivered'",
        }
        result = {name: conn.execute(sql).fetchone()[0] for name, sql in checks.items()}
        monthly_sample = conn.execute(
            """
            SELECT *
            FROM dw.vw_monthly_sales
            WHERE year_month IS NOT NULL
            ORDER BY year_month
            LIMIT 5
            """
        ).fetchall()
    finally:
        conn.close()

    payload = {
        "checks": {key: to_jsonable(value) for key, value in result.items()},
        "monthly_sales_sample": [tuple(to_jsonable(v) for v in row) for row in monthly_sample],
    }
    print(json.dumps(payload, indent=2, default=str))


if __name__ == "__main__":
    main()
