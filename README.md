# Husnul Hidayat - Olist Data Engineering Submission

This workspace contains a complete answer for the Olist analytics platform challenge:

- Frontend reviewer dashboard: `index.html`
- Formatted README page: `readme.html`
- Formatted source-file viewer: `details.html`
- GCP data platform architecture: `docs/architecture.md`
- Data quality and modeling notes: `docs/data_quality_and_modeling.md`
- Data warehouse ERD: `docs/data_warehouse_erd.md`
- BigQuery SQL scripts: `sql/bigquery/`
- Runnable local warehouse SQL: `sql/duckdb/`
- Local API: `api/main.py`

## Reviewer Frontend

Open `index.html` in a browser to review the architecture, data model, validation, SQL previews, API endpoints, and file links from one page. The API section includes a playground that can call the local API and display the JSON response. The Submission Files cards open `details.html`, which renders Markdown and source files in a formatted reader view instead of sending the reviewer to raw files.

For local single-port serving, start the API server and open `http://127.0.0.1:8080`:

```bash
.venv/bin/python api/main.py --host 127.0.0.1 --port 8080
```

## Docker / Coolify

Build and run locally:

```bash
docker build -t olist-data-engineering .
docker run --rm -p 8080:8080 olist-data-engineering
```

For Coolify, deploy this repository with the included `Dockerfile` and expose port `8080`. The container serves the frontend and API from the same process, so the API playground works from the deployed domain.

## Local Setup

The local implementation uses DuckDB because it can read the provided Parquet files directly and is close to BigQuery SQL for this dataset.

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
.venv/bin/python scripts/build_warehouse.py
.venv/bin/python scripts/validate_warehouse.py
```

The built database is:

```text
warehouse/olist.duckdb
```

## API

Start the API:

```bash
.venv/bin/python api/main.py --host 127.0.0.1 --port 8080
```

Available endpoints:

```text
GET /health
GET /orders/{order_id}
GET /analytics/sales-by-month?start_date=2017-01-01&end_date=2018-12-31
GET /analytics/top-products?limit=10
GET /analytics/seller-performance?limit=10
GET /analytics/review-summary
```

Example:

```bash
curl "http://127.0.0.1:8080/analytics/top-products?limit=5"
```

## BigQuery Deployment Order

1. Upload the raw Parquet files to `gs://BUCKET_NAME/olist/raw/`.
2. Replace `PROJECT_ID` and `BUCKET_NAME` in `sql/bigquery/*.sql`.
3. Run `sql/bigquery/00_create_external_raw_tables.sql`.
4. Run `sql/bigquery/01_clean_staging.sql`.
5. Run `sql/bigquery/02_create_data_warehouse.sql`.
6. Run `sql/bigquery/03_sample_analytics.sql` for sample analytical queries.

## Local Validation Summary

The generated warehouse was validated with:

```bash
.venv/bin/python scripts/validate_warehouse.py
```

Key results:

- `dw.fct_order`: 99,441 rows
- `dw.fct_order_item`: 112,650 rows
- `dw.fct_payment`: 103,886 rows
- `dw.fct_review`: 100,000 rows
- Orders without customer dimension: 0
- Items without product dimension: 0
- Items without seller dimension: 0
