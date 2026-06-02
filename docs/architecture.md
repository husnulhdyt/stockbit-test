# GCP Analytics Platform Architecture

## Target Layers

| Layer | GCP tools | Why |
| --- | --- | --- |
| Source ingestion | Datastream, Storage Transfer Service, Cloud Run, Cloud Functions, Pub/Sub, Dataflow, Cloud Composer | Covers CDC from RDBMS, scheduled file ingestion, partner API pulls, and streaming ingestion with managed orchestration. |
| Raw storage | Cloud Storage, BigLake, BigQuery external tables | Keeps immutable source data cheap, auditable, and queryable before transformation. |
| Cleansing and warehouse | BigQuery, Dataform or dbt, Dataflow for streaming/heavy transforms | BigQuery is the analytical warehouse; Dataform/dbt gives versioned SQL transformations, lineage, tests, and deployment control. |
| Serving and presentation | Looker, Looker Studio, Connected Sheets, BigQuery scheduled queries, Pub/Sub, Cloud Monitoring | Supports dashboards, reports, analyst self-service, and alerting from curated marts. |
| Governance and operations | Dataplex, Data Catalog, Cloud Logging, Cloud Monitoring, Secret Manager, IAM, Cloud KMS, Sensitive Data Protection | Provides discovery, quality checks, lineage, observability, secrets, access control, encryption, and PII handling. |

## Ingestion Design

RDBMS:

- Use Datastream for CDC into BigQuery or Cloud Storage when low-latency replication is required.
- Land CDC events into a raw dataset or raw Cloud Storage path with source system, table, and ingestion timestamp metadata.
- Use Dataform/dbt incremental models to merge CDC into clean staging and warehouse tables.

Files: CSV, Sheets, Parquet, Avro:

- Land files in Cloud Storage under a structured path such as `gs://bucket/raw/source/table/load_date=YYYY-MM-DD/`.
- Use Storage Transfer Service for external buckets and scheduled drops.
- Use Eventarc plus Cloud Run or Cloud Functions for validation and ingestion metadata.
- Use BigQuery external tables for Parquet/Avro when direct query is acceptable; load into native BigQuery tables when performance, governance, and cost predictability matter.

Partner APIs:

- Use Cloud Run jobs for API extraction because they package dependencies cleanly and can be retried.
- Store credentials in Secret Manager.
- Schedule and orchestrate with Cloud Composer for multi-step workflows, or Cloud Scheduler for simple pulls.
- Write responses to Cloud Storage raw JSON first, then transform into typed BigQuery staging tables.

Streaming systems: Kafka and Pub/Sub:

- Use Pub/Sub as the event backbone on GCP.
- Use Dataflow streaming jobs for validation, enrichment, deduplication, and writes into BigQuery.
- For Kafka sources, use a Kafka-to-Pub/Sub connector or Dataflow Kafka IO, depending on network and ownership constraints.

## Storage And Transformation Pattern

Use a medallion-style layout:

- Bronze/raw: immutable Cloud Storage objects and/or BigQuery external tables. No destructive cleanup.
- Silver/staging: typed, deduplicated, conformed BigQuery tables. This layer fixes strings, dates, numeric types, and business keys.
- Gold/data warehouse: dimensional facts and dimensions optimized for analytics.
- Marts: narrow reporting tables/views for dashboards, alerts, and APIs.

Recommended BigQuery practices:

- Partition large fact tables by event date, such as `order_purchase_at` or streaming event date.
- Cluster facts by common filter/join keys, such as status, customer, seller, and product.
- Keep repeated business logic in Dataform/dbt models rather than dashboard SQL.
- Add freshness, uniqueness, not-null, accepted-values, and relationship tests.

## Presentation

Reports and dashboards:

- Use Looker for governed semantic modeling and metrics.
- Use Looker Studio for lightweight dashboarding.
- Use Connected Sheets for analyst exploration over approved marts.

Alerts:

- Use BigQuery scheduled queries to compute alert conditions.
- Publish alert rows to Pub/Sub or trigger Cloud Functions/Cloud Run for Slack, email, or incident workflows.
- Use Cloud Monitoring for pipeline health, job failures, and data freshness SLOs.

Analytical results:

- Store curated outputs in BigQuery marts.
- Serve application/API access through Cloud Run services using service accounts with least-privilege BigQuery roles.
- For ML or advanced analytics, use BigQuery ML or Vertex AI with features sourced from the gold/mart layer.

## Olist Implementation Scope

For this repository:

- Raw layer: provided Parquet files in `source_data/`.
- Local warehouse: DuckDB database in `warehouse/olist.duckdb`.
- BigQuery target SQL: `sql/bigquery/`.
- Local executable SQL: `sql/duckdb/`.
- API: standard-library HTTP API in `api/main.py` reading from the local warehouse.
