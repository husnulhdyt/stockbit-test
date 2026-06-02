#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import mimetypes
import os
import re
from datetime import date, datetime
from decimal import Decimal
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

import duckdb


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DB_PATH = PROJECT_ROOT / "warehouse" / "olist.duckdb"
SAFE_ID_RE = re.compile(r"^[A-Za-z0-9_-]+$")
STATIC_ALLOWLIST = {
    "index.html",
    "details.html",
    "readme.html",
    "README.md",
    "requirements.txt",
    "api/main.py",
    "scripts/build_warehouse.py",
    "scripts/validate_warehouse.py",
    "docs/architecture.md",
    "docs/data_quality_and_modeling.md",
    "docs/data_warehouse_erd.md",
    "sql/bigquery/00_create_external_raw_tables.sql",
    "sql/bigquery/01_clean_staging.sql",
    "sql/bigquery/02_create_data_warehouse.sql",
    "sql/bigquery/03_sample_analytics.sql",
    "sql/duckdb/01_clean_staging.sql",
    "sql/duckdb/02_create_warehouse.sql",
    "source_data/ERD.png",
}


def json_default(value):
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    raise TypeError(f"Object of type {type(value).__name__} is not JSON serializable")


def rows_as_dicts(cursor):
    columns = [col[0] for col in cursor.description]
    return [dict(zip(columns, row)) for row in cursor.fetchall()]


def parse_limit(params, default=10, maximum=100):
    raw = params.get("limit", [str(default)])[0]
    try:
        value = int(raw)
    except ValueError:
        raise ValueError("limit must be an integer") from None
    return max(1, min(value, maximum))


class OlistHandler(BaseHTTPRequestHandler):
    db_path: Path = DEFAULT_DB_PATH

    def send_cors_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")

    def send_json(self, payload, status=HTTPStatus.OK):
        body = json.dumps(payload, default=json_default, indent=2).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_cors_headers()
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def send_error_json(self, status, message):
        self.send_json({"error": message}, status=status)

    def send_static_file(self, path, include_body=True):
        relative_path = "index.html" if path in {"", "/"} else unquote(path).lstrip("/")
        if relative_path not in STATIC_ALLOWLIST:
            self.send_error_json(HTTPStatus.NOT_FOUND, "endpoint not found")
            return

        file_path = (PROJECT_ROOT / relative_path).resolve()
        if not file_path.is_relative_to(PROJECT_ROOT) or not file_path.exists():
            self.send_error_json(HTTPStatus.NOT_FOUND, "static file not found")
            return

        content = file_path.read_bytes()
        content_type = mimetypes.guess_type(str(file_path))[0] or "application/octet-stream"
        if file_path.suffix in {".md", ".sql", ".py"}:
            content_type = "text/plain; charset=utf-8"
        elif file_path.suffix == ".html":
            content_type = "text/html; charset=utf-8"

        self.send_response(HTTPStatus.OK)
        self.send_header("Content-Type", content_type)
        self.send_cors_headers()
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        if include_body:
            self.wfile.write(content)

    def connect(self):
        if not self.db_path.exists():
            raise FileNotFoundError(f"Warehouse database not found: {self.db_path}")
        return duckdb.connect(str(self.db_path), read_only=True)

    def do_OPTIONS(self):  # noqa: N802
        self.send_response(HTTPStatus.NO_CONTENT)
        self.send_cors_headers()
        self.end_headers()

    def do_HEAD(self):  # noqa: N802
        parsed = urlparse(self.path)
        path = parsed.path.rstrip("/") or "/"
        self.send_static_file(path, include_body=False)

    def do_GET(self):  # noqa: N802
        parsed = urlparse(self.path)
        path = parsed.path.rstrip("/") or "/"
        params = parse_qs(parsed.query)

        try:
            if path == "/health":
                self.send_json({"status": "ok", "warehouse": str(self.db_path)})
            elif path.startswith("/orders/"):
                self.get_order(path.removeprefix("/orders/"))
            elif path == "/analytics/sales-by-month":
                self.get_sales_by_month(params)
            elif path == "/analytics/top-products":
                self.get_top_products(params)
            elif path == "/analytics/seller-performance":
                self.get_seller_performance(params)
            elif path == "/analytics/review-summary":
                self.get_review_summary()
            else:
                self.send_static_file(path)
        except FileNotFoundError as exc:
            self.send_error_json(HTTPStatus.SERVICE_UNAVAILABLE, str(exc))
        except ValueError as exc:
            self.send_error_json(HTTPStatus.BAD_REQUEST, str(exc))
        except duckdb.Error as exc:
            self.send_error_json(HTTPStatus.INTERNAL_SERVER_ERROR, str(exc))

    def get_order(self, order_id):
        if not SAFE_ID_RE.match(order_id):
            raise ValueError("invalid order_id")

        with self.connect() as conn:
            order = rows_as_dicts(
                conn.execute(
                    """
                    SELECT
                        o.*,
                        c.customer_unique_id,
                        c.customer_city,
                        c.customer_state
                    FROM dw.fct_order o
                    LEFT JOIN dw.dim_customer c ON o.customer_id = c.customer_id
                    WHERE o.order_id = ?
                    """,
                    [order_id],
                )
            )
            if not order:
                self.send_error_json(HTTPStatus.NOT_FOUND, "order not found")
                return

            items = rows_as_dicts(
                conn.execute(
                    """
                    SELECT
                        oi.order_item_id,
                        oi.product_id,
                        p.product_category_name_english,
                        oi.seller_id,
                        s.seller_city,
                        s.seller_state,
                        oi.price,
                        oi.freight_value,
                        oi.item_total_value
                    FROM dw.fct_order_item oi
                    LEFT JOIN dw.dim_product p ON oi.product_id = p.product_id
                    LEFT JOIN dw.dim_seller s ON oi.seller_id = s.seller_id
                    WHERE oi.order_id = ?
                    ORDER BY oi.order_item_id
                    """,
                    [order_id],
                )
            )
            payments = rows_as_dicts(
                conn.execute(
                    """
                    SELECT payment_sequential, payment_type, payment_installments, payment_value
                    FROM dw.fct_payment
                    WHERE order_id = ?
                    ORDER BY payment_sequential
                    """,
                    [order_id],
                )
            )
            reviews = rows_as_dicts(
                conn.execute(
                    """
                    SELECT review_id, review_sequence_desc, review_score, review_creation_at, review_answer_at
                    FROM dw.fct_review
                    WHERE order_id = ?
                    ORDER BY review_sequence_desc
                    """,
                    [order_id],
                )
            )

        self.send_json({"order": order[0], "items": items, "payments": payments, "reviews": reviews})

    def get_sales_by_month(self, params):
        start_date = params.get("start_date", [None])[0]
        end_date = params.get("end_date", [None])[0]
        filters = ["year_month IS NOT NULL"]
        values = []
        if start_date:
            filters.append("year_month >= STRFTIME(CAST(? AS DATE), '%Y-%m')")
            values.append(start_date)
        if end_date:
            filters.append("year_month <= STRFTIME(CAST(? AS DATE), '%Y-%m')")
            values.append(end_date)

        with self.connect() as conn:
            rows = rows_as_dicts(
                conn.execute(
                    f"""
                    SELECT *
                    FROM dw.vw_monthly_sales
                    WHERE {' AND '.join(filters)}
                    ORDER BY year_month
                    """,
                    values,
                )
            )
        self.send_json({"data": rows})

    def get_top_products(self, params):
        limit = parse_limit(params)
        with self.connect() as conn:
            rows = rows_as_dicts(
                conn.execute(
                    """
                    SELECT *
                    FROM dw.vw_product_sales
                    ORDER BY product_revenue DESC NULLS LAST
                    LIMIT ?
                    """,
                    [limit],
                )
            )
        self.send_json({"data": rows})

    def get_seller_performance(self, params):
        limit = parse_limit(params)
        with self.connect() as conn:
            rows = rows_as_dicts(
                conn.execute(
                    """
                    SELECT *
                    FROM dw.vw_seller_performance
                    ORDER BY product_revenue DESC NULLS LAST
                    LIMIT ?
                    """,
                    [limit],
                )
            )
        self.send_json({"data": rows})

    def get_review_summary(self):
        with self.connect() as conn:
            rows = rows_as_dicts(
                conn.execute(
                    """
                    SELECT
                        review_score,
                        COUNT(*) AS review_count,
                        ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_reviews
                    FROM dw.fct_review
                    WHERE review_score IS NOT NULL
                    GROUP BY review_score
                    ORDER BY review_score
                    """
                )
            )
        self.send_json({"data": rows})

    def log_message(self, fmt, *args):
        return


def parse_args():
    parser = argparse.ArgumentParser(description="Serve the Olist warehouse API.")
    parser.add_argument("--host", default=os.environ.get("HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("PORT", "8080")))
    parser.add_argument(
        "--db-path",
        type=Path,
        default=Path(os.environ.get("OLIST_WAREHOUSE_PATH", DEFAULT_DB_PATH)),
    )
    return parser.parse_args()


def main():
    args = parse_args()
    OlistHandler.db_path = args.db_path.resolve()
    server = ThreadingHTTPServer((args.host, args.port), OlistHandler)
    print(f"Serving Olist API on http://{args.host}:{args.port}")
    print(f"Warehouse: {OlistHandler.db_path}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping Olist API")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
