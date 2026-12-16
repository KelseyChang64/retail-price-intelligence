#!/usr/bin/env python3
"""Export small, dashboard-ready tables from the analysis for Power BI.

Usage (after build_database.py and all of sql/analysis/01 ... 06 have been run):
    python python/export_powerbi.py --db retail.db --out powerbi/data

Power BI reads these CSVs, not the 300 MB database, so the dashboard file
stays small and can be shared on GitHub.
"""
import argparse
import csv
import sqlite3
from pathlib import Path

EXPORTS = {
    "chain_price_positioning": """
        SELECT chain, comparable_products, median_index, pct_vs_market, mean_index, pct_products_below_median
        FROM view_chain_price_positioning ORDER BY median_index""",
    "chain_strategy": """
        SELECT v.chain, v.comparable_products, v.median_index, v.pct_vs_market, v.mean_index,
               d.observations AS discount_observations, d.discount_rate_pct, d.avg_depth_pct, d.depth_reliable
        FROM view_chain_price_positioning AS v
        JOIN view_discount_by_chain       AS d ON d.chain = v.chain AND d.country_code = 'FR'
        ORDER BY v.median_index""",
    "product_price_index": """
        SELECT i.chain, i.product_code, i.price_index
        FROM product_chain_price_index AS i
        JOIN view_chain_price_positioning AS v ON v.chain = i.chain""",
    "staples_sensitivity": """
        WITH base AS (
            SELECT i.chain, i.product_code, i.price_index
            FROM product_chain_price_index AS i
            JOIN view_chain_price_positioning AS v ON v.chain = i.chain
        ),
        coverage AS (
            SELECT product_code, COUNT(DISTINCT chain) AS chains_carrying
            FROM base
            GROUP BY product_code
        ),
        cutoffs (min_chains) AS (
            VALUES (8), (7), (5)
        ),
        scoped AS (
            SELECT c.min_chains, b.chain, b.price_index
            FROM base      AS b
            JOIN coverage  AS cv ON cv.product_code = b.product_code
            JOIN cutoffs   AS c  ON cv.chains_carrying >= c.min_chains
        ),
        ranked AS (
            SELECT
                min_chains,
                chain,
                price_index,
                ROW_NUMBER() OVER (PARTITION BY min_chains, chain ORDER BY price_index) AS rn,
                COUNT(*)     OVER (PARTITION BY min_chains, chain)                      AS n
            FROM scoped
        )
        SELECT
            min_chains                              AS sold_by_at_least_n_chains,
            chain,
            MAX(n)                                  AS products,
            ROUND(AVG(price_index), 1)              AS median_index,
            ROUND(AVG(price_index) - 100, 1)        AS pct_vs_median
        FROM ranked
        WHERE rn IN ((n + 1) / 2, (n + 2) / 2)
        GROUP BY min_chains, chain
        HAVING MAX(n) >= 30
        ORDER BY min_chains DESC, median_index""",
    "discount_by_country": """
        SELECT country_code, currency, observations, discounted, discount_rate_pct, avg_depth_pct
        FROM view_discount_by_country ORDER BY observations DESC""",
    "discount_by_chain": """
        SELECT country_code, chain, observations, discounted, discount_rate_pct,
               with_valid_depth, avg_depth_pct, depth_reliable
        FROM view_discount_by_chain WHERE country_code IN ('FR', 'US')
        ORDER BY country_code, discount_rate_pct DESC""",
    "discount_type_mix": """
        SELECT country_code, discount_type, discounted, share_pct, avg_depth_pct
        FROM view_discount_type_mix WHERE country_code IN ('FR', 'US')
        ORDER BY country_code, discounted DESC""",
    "chain_coverage": """
        SELECT rc.chain,
               COUNT(DISTINCT rc.retailer_id)   AS store_locations,
               COUNT(DISTINCT rc.retailer_name) AS raw_name_variants,
               COUNT(*)                         AS observations
        FROM price_observations AS o
        JOIN retailer_chains AS rc ON rc.retailer_id = o.retailer_id
        WHERE rc.mapped = 1
        GROUP BY rc.chain ORDER BY observations DESC""",
    "data_quality_summary": """
        SELECT 1 AS step_order, 'Raw price observations' AS metric, COUNT(*) AS value FROM price_observations
        UNION ALL
        SELECT 2, 'Raw retailer names merged: names', COUNT(DISTINCT retailer_name) FROM retailer_chains WHERE mapped = 1
        UNION ALL
        SELECT 3, 'Raw retailer names merged: chains', COUNT(DISTINCT chain) FROM retailer_chains WHERE mapped = 1
        UNION ALL
        SELECT 4, 'Observations mapped to a chain',
               SUM(rc.mapped) FROM price_observations o JOIN retailer_chains rc ON rc.retailer_id = o.retailer_id
        UNION ALL
        SELECT 5, 'Duplicate rows flagged', SUM(is_duplicate) FROM observation_flags
        UNION ALL
        SELECT 6, 'Price outliers flagged', SUM(is_outlier) FROM price_outlier_flags
        UNION ALL
        SELECT 7, 'Clean observations used in analysis', COUNT(*) FROM view_price_observations_clean""",
}


def main():
    parser = argparse.ArgumentParser(description="Export Power BI input tables.")
    parser.add_argument("--db", default="retail.db")
    parser.add_argument("--out", default="powerbi/data")
    args = parser.parse_args()

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(args.db)
    for name, sql in EXPORTS.items():
        cursor = conn.execute(sql)
        columns = [d[0] for d in cursor.description]
        rows = cursor.fetchall()
        path = out / f"{name}.csv"
        with open(path, "w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(columns)
            writer.writerows(rows)
        print(f"{path}: {len(rows):,} rows")
    conn.close()


if __name__ == "__main__":
    main()
