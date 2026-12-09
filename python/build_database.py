#!/usr/bin/env python3
"""Build the SQLite database from the four prepared CSV files.

Usage:
    python python/build_database.py --data-dir <folder with the 4 CSVs> --db retail.db

Blank CSV fields are stored as NULL. product_code is kept as TEXT
(leading zeroes preserved). Foreign keys are enforced during loading.
"""
import argparse
import csv
import sqlite3
from pathlib import Path

TABLE_ORDER = ["products", "retailers", "price_observations", "product_categories"]


def load_table(conn, table, csv_path):
    with open(csv_path, newline="", encoding="utf-8-sig") as f:
        reader = csv.reader(f)
        columns = next(reader)
        placeholders = ",".join("?" * len(columns))
        col_list = ",".join(f'"{c}"' for c in columns)
        sql = f'INSERT INTO "{table}" ({col_list}) VALUES ({placeholders})'
        batch, total = [], 0
        for row in reader:
            batch.append([v if v != "" else None for v in row])
            if len(batch) >= 50_000:
                conn.executemany(sql, batch)
                total += len(batch)
                batch = []
        if batch:
            conn.executemany(sql, batch)
            total += len(batch)
    print(f"  {table}: {total:,} rows")


def main():
    parser = argparse.ArgumentParser(description="Build the retail price SQLite database.")
    parser.add_argument("--data-dir", required=True, help="Folder containing the four CSV files")
    parser.add_argument("--db", default="retail.db", help="Output SQLite file")
    parser.add_argument("--schema", default=str(Path(__file__).resolve().parents[1] / "sql" / "schema.sql"))
    args = parser.parse_args()

    db_path = Path(args.db)
    if db_path.exists():
        db_path.unlink()

    conn = sqlite3.connect(db_path)
    conn.executescript(Path(args.schema).read_text(encoding="utf-8"))
    conn.execute("PRAGMA foreign_keys = ON")

    print("Loading tables:")
    for table in TABLE_ORDER:
        load_table(conn, table, Path(args.data_dir) / f"{table}.csv")
    conn.commit()

    problems = conn.execute("PRAGMA foreign_key_check").fetchall()
    print(f"Foreign key violations: {len(problems)}")
    conn.close()


if __name__ == "__main__":
    main()
