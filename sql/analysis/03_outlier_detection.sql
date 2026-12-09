-- ============================================================
-- Analysis 03: Price outlier detection (flag, do not delete)
--
-- Why relative, not absolute: prices are stored in their original
-- currencies (EUR, USD, IRR, LAK ...), and the data has no unit field
-- (price_per is empty). A fixed cutoff such as "price > 1000" would
-- wrongly flag normal prices in weak currencies (e.g. 604,000 IRR).
-- Outliers are therefore judged against the same product's other
-- prices in the same currency.
--
-- Rule: within a product + currency group of at least 5 distinct
-- observations (duplicates removed), flag a price that is
--   HIGH: 5 times the group median or more, or
--   LOW : one fifth of the group median or less.
-- Groups with fewer than 5 observations cannot be assessed and are
-- not flagged. Flagged rows stay in the database.
--
-- Requires: Analysis 02 (view_price_observations_dedup). Safe to re-run.
-- ============================================================

DROP VIEW  IF EXISTS view_price_observations_clean;
DROP TABLE IF EXISTS price_outlier_flags;
DROP TABLE IF EXISTS tmp_outlier_ranked;

-- Step 1: rank each observation inside its product + currency group.
-- (Stored as a helper table first: SQLite is much faster this way than
--  with one nested statement over the de-duplicated view.)
CREATE TABLE tmp_outlier_ranked AS
SELECT
    source_price_id, product_code, currency, price,
    ROW_NUMBER() OVER (PARTITION BY product_code, currency ORDER BY price) AS rn,
    COUNT(*)     OVER (PARTITION BY product_code, currency)               AS n
FROM view_price_observations_dedup;

CREATE INDEX idx_tmp_outlier_group ON tmp_outlier_ranked (product_code, currency);

-- Step 2: median per group (groups of at least 5 only), then compare each price to it
CREATE TABLE price_outlier_flags AS
WITH medians AS (
    SELECT product_code, currency, AVG(price) AS median_price, MAX(n) AS group_size
    FROM tmp_outlier_ranked
    WHERE rn IN ((n + 1) / 2, (n + 2) / 2)
    GROUP BY product_code, currency
    HAVING MAX(n) >= 5
)
SELECT
    b.source_price_id,
    m.group_size,
    ROUND(m.median_price, 4)                         AS median_price,
    ROUND(b.price / m.median_price, 3)               AS ratio_to_median,
    CASE
        WHEN b.price >= 5.0 * m.median_price THEN 'HIGH'
        WHEN b.price <= 0.2 * m.median_price THEN 'LOW'
    END                                              AS outlier_type,
    CASE
        WHEN b.price >= 5.0 * m.median_price
          OR b.price <= 0.2 * m.median_price THEN 1 ELSE 0
    END                                              AS is_outlier
FROM tmp_outlier_ranked AS b
JOIN medians            AS m ON m.product_code = b.product_code AND m.currency = b.currency;

DROP TABLE tmp_outlier_ranked;

CREATE UNIQUE INDEX idx_outlier_flags_id ON price_outlier_flags (source_price_id);

-- Cleaned observations: duplicates and flagged outliers removed from the view
CREATE VIEW view_price_observations_clean AS
SELECT d.*
FROM view_price_observations_dedup AS d
LEFT JOIN price_outlier_flags      AS f ON f.source_price_id = d.source_price_id
WHERE COALESCE(f.is_outlier, 0) = 0;
