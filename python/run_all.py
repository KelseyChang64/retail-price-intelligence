#!/usr/bin/env python3
"""Run the whole analysis pipeline in order: sql/analysis/01 ... 05.

Usage:
    python python/run_all.py --db retail.db
    python python/run_all.py --db retail.db --export-dir results

Files without a "b" (01_, 02_, ...) build tables and views and print nothing.
Files with a "b" (01b_, 02b_, ...) print their result tables; with
--export-dir every result is also saved as a CSV (useful for Power BI).
Run build_database.py first. Every step is safe to re-run.
"""
import argparse
import csv
import re
import sqlite3
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from run_sql import print_table, split_statements  # noqa: E402


def main():
    parser = argparse.ArgumentParser(description="Run the full SQL analysis pipeline.")
    parser.add_argument("--db", default="retail.db")
    parser.add_argument("--analysis-dir", default=str(Path(__file__).resolve().parents[1] / "sql" / "analysis"))
    parser.add_argument("--limit", type=int, default=20, help="Max rows printed per result")
    parser.add_argument("--export-dir", help="Save each printed result as CSV in this folder")
    args = parser.parse_args()

    files = sorted(Path(args.analysis_dir).glob("*.sql"))
    if not files:
        raise SystemExit(f"No .sql files found in {args.analysis_dir}")

    conn = sqlite3.connect(args.db)
    conn.execute("PRAGMA foreign_keys = ON")
    export_dir = Path(args.export_dir) if args.export_dir else None
    if export_dir:
        export_dir.mkdir(parents=True, exist_ok=True)

    for path in files:
        shows_results = re.match(r"^\d+b_", path.name) is not None
        print(f"\n{'=' * 70}\n{path.name}\n{'=' * 70}")
        result_no = 0
        for statement in split_statements(path.read_text(encoding="utf-8")):
            cursor = conn.execute(statement)
            if cursor.description is None or not shows_results:
                if cursor.description is not None:
                    cursor.fetchall()
                continue
            result_no += 1
            columns = [d[0] for d in cursor.description]
            rows = cursor.fetchall()
            print(f"\n[{result_no}] ({len(rows)} rows)")
            print_table(columns, rows, args.limit)
            if export_dir:
                out = export_dir / f"{path.stem}_{result_no}.csv"
                with open(out, "w", newline="", encoding="utf-8-sig") as f:
                    writer = csv.writer(f)
                    writer.writerow(columns)
                    writer.writerows(rows)
        conn.commit()
    conn.close()
    print("\nPipeline finished.")


if __name__ == "__main__":
    main()
