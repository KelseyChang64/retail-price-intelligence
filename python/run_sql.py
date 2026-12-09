#!/usr/bin/env python3
"""Run a .sql file against the SQLite database and print every query result.

Usage:
    python python/run_sql.py --db retail.db sql/analysis/01_retailer_standardization.sql
    python python/run_sql.py --db retail.db sql/analysis/01b_retailer_standardization_checks.sql
    python python/run_sql.py --db retail.db sql/queries.sql --export-dir results

--export-dir saves each query result as a CSV (handy for Power BI).
"""
import argparse
import csv
import sqlite3
from pathlib import Path


def split_statements(text):
    """Split a SQL script into complete statements (handles triggers/semicolons in strings)."""
    buffer, statements = "", []
    for line in text.splitlines(keepends=True):
        buffer += line
        if sqlite3.complete_statement(buffer):
            statements.append(buffer.strip())
            buffer = ""
    if buffer.strip():
        statements.append(buffer.strip())
    return statements


def print_table(columns, rows, limit):
    shown = rows[:limit]
    widths = [max(len(str(c)), *(len(str(r[i])) for r in shown)) if shown else len(str(c))
              for i, c in enumerate(columns)]
    print("  " + " | ".join(str(c).ljust(w) for c, w in zip(columns, widths)))
    print("  " + "-+-".join("-" * w for w in widths))
    for r in shown:
        print("  " + " | ".join(str(v).ljust(w) for v, w in zip(r, widths)))
    if len(rows) > limit:
        print(f"  ... {len(rows) - limit} more rows")


def main():
    parser = argparse.ArgumentParser(description="Run a SQL file and show query results.")
    parser.add_argument("sql_file")
    parser.add_argument("--db", default="retail.db")
    parser.add_argument("--limit", type=int, default=20, help="Max rows printed per query")
    parser.add_argument("--export-dir", help="Save each query result as CSV in this folder")
    args = parser.parse_args()

    conn = sqlite3.connect(args.db)
    conn.execute("PRAGMA foreign_keys = ON")
    export_dir = Path(args.export_dir) if args.export_dir else None
    if export_dir:
        export_dir.mkdir(parents=True, exist_ok=True)

    stem = Path(args.sql_file).stem
    result_no = 0
    for statement in split_statements(Path(args.sql_file).read_text(encoding="utf-8")):
        first_line = next((l for l in statement.splitlines() if l.strip() and not l.strip().startswith("--")), "")
        cursor = conn.execute(statement)
        if cursor.description is None:
            continue  # CREATE / INSERT / UPDATE ... nothing to display
        result_no += 1
        columns = [d[0] for d in cursor.description]
        rows = cursor.fetchall()
        print(f"\n[{result_no}] {first_line.strip()[:80]}  ({len(rows)} rows)")
        print_table(columns, rows, args.limit)
        if export_dir:
            out = export_dir / f"{stem}_{result_no}.csv"
            with open(out, "w", newline="", encoding="utf-8-sig") as f:
                writer = csv.writer(f)
                writer.writerow(columns)
                writer.writerows(rows)
    conn.commit()
    conn.close()


if __name__ == "__main__":
    main()
