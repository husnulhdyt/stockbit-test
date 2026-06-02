#!/usr/bin/env python3
from __future__ import annotations

import argparse
from pathlib import Path

import duckdb


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_RAW_DIR = PROJECT_ROOT / "source_data"
DEFAULT_DB_PATH = PROJECT_ROOT / "warehouse" / "olist.duckdb"
SQL_FILES = [
    PROJECT_ROOT / "sql" / "duckdb" / "01_clean_staging.sql",
    PROJECT_ROOT / "sql" / "duckdb" / "02_create_warehouse.sql",
]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Build the local Olist DuckDB warehouse.")
    parser.add_argument("--raw-dir", type=Path, default=DEFAULT_RAW_DIR, help="Directory containing raw Olist Parquet files.")
    parser.add_argument("--db-path", type=Path, default=DEFAULT_DB_PATH, help="DuckDB database file to create/update.")
    return parser.parse_args()


def run_sql_file(conn: duckdb.DuckDBPyConnection, sql_path: Path, raw_dir: Path) -> None:
    sql = sql_path.read_text(encoding="utf-8").replace("{{RAW_DIR}}", raw_dir.as_posix())
    conn.execute(sql)


def main() -> None:
    args = parse_args()
    raw_dir = args.raw_dir.resolve()
    db_path = args.db_path.resolve()

    if not raw_dir.exists():
        raise SystemExit(f"Raw data directory not found: {raw_dir}")

    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = duckdb.connect(str(db_path))
    try:
        for sql_path in SQL_FILES:
            run_sql_file(conn, sql_path, raw_dir)

        counts = conn.execute(
            """
            SELECT schema_name, table_name, estimated_size
            FROM duckdb_tables()
            WHERE schema_name IN ('stg', 'dw')
            ORDER BY schema_name, table_name
            """
        ).fetchall()
    finally:
        conn.close()

    print(f"Built warehouse: {db_path}")
    for schema, table, row_count in counts:
        print(f"{schema}.{table}: {row_count}")


if __name__ == "__main__":
    main()
