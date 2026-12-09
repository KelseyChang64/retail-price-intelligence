-- ============================================================
-- Analysis 03b: outlier results and impact checks
-- Run after 03_outlier_detection.sql
-- ============================================================

-- O1. Coverage and flag counts
SELECT
    (SELECT COUNT(*) FROM view_price_observations_dedup)        AS distinct_observations,
    COUNT(*)                                                    AS assessable_observations,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM view_price_observations_dedup), 1) AS pct_assessable,
    SUM(is_outlier)                                             AS outliers_flagged,
    SUM(outlier_type = 'HIGH')                                  AS high,
    SUM(outlier_type = 'LOW')                                   AS low,
    ROUND(100.0 * SUM(is_outlier) / COUNT(*), 2)                AS pct_of_assessable
FROM price_outlier_flags;

-- O2. Outliers by country
SELECT
    r.country_code,
    COUNT(*)                                                    AS assessable,
    SUM(f.is_outlier)                                           AS outliers,
    ROUND(100.0 * SUM(f.is_outlier) / COUNT(*), 2)              AS pct_outlier
FROM price_outlier_flags AS f
JOIN price_observations  AS o ON o.source_price_id = f.source_price_id
JOIN retailers           AS r ON r.retailer_id = o.retailer_id
GROUP BY r.country_code
HAVING COUNT(*) >= 4000
ORDER BY outliers DESC;

-- O3. The ten most extreme high prices (price vs. product median)
SELECT
    o.product_code,
    r.retailer_name,
    o.currency,
    o.price,
    f.median_price,
    f.ratio_to_median
FROM price_outlier_flags AS f
JOIN price_observations  AS o ON o.source_price_id = f.source_price_id
JOIN retailers           AS r ON r.retailer_id = o.retailer_id
WHERE f.outlier_type = 'HIGH'
ORDER BY f.ratio_to_median DESC
LIMIT 10;

-- O4. Which chains have the most flagged prices? (France)
SELECT
    rc.chain,
    COUNT(*)                                                    AS assessable,
    SUM(f.is_outlier)                                           AS outliers,
    ROUND(100.0 * SUM(f.is_outlier) / COUNT(*), 2)              AS pct_outlier
FROM price_outlier_flags AS f
JOIN price_observations  AS o  ON o.source_price_id = f.source_price_id
JOIN retailers           AS r  ON r.retailer_id = o.retailer_id
JOIN retailer_chains     AS rc ON rc.retailer_id = o.retailer_id
WHERE r.country_code = 'FR' AND rc.mapped = 1
GROUP BY rc.chain
HAVING COUNT(*) >= 2000
ORDER BY pct_outlier DESC;

-- O5. Impact: France, EUR, regular prices since 2025-01-01.
-- Average price per product and chain, with vs. without flagged outliers.
WITH base AS (
    SELECT o.product_code, rc.chain, o.price, COALESCE(f.is_outlier, 0) AS is_outlier
    FROM view_price_observations_dedup AS o
    JOIN retailers         AS r  ON r.retailer_id  = o.retailer_id
    JOIN retailer_chains   AS rc ON rc.retailer_id = o.retailer_id
    LEFT JOIN price_outlier_flags AS f ON f.source_price_id = o.source_price_id
    WHERE r.country_code = 'FR' AND o.currency = 'EUR'
      AND o.observed_date >= '2025-01-01'
      AND rc.mapped = 1
      AND COALESCE(o.price_is_discounted, 'False') <> 'True'
),
pairs AS (
    SELECT
        product_code, chain,
        AVG(price)                                              AS avg_with_outliers,
        AVG(CASE WHEN is_outlier = 0 THEN price END)            AS avg_without_outliers
    FROM base
    GROUP BY product_code, chain
    HAVING SUM(is_outlier = 0) > 0
)
SELECT
    COUNT(*)                                                                                   AS product_chain_pairs,
    SUM(ABS(avg_with_outliers - avg_without_outliers) > 0.0001)                                AS pairs_with_changed_average,
    ROUND(100.0 * SUM(ABS(avg_with_outliers - avg_without_outliers) > 0.0001) / COUNT(*), 2)   AS pct_changed,
    ROUND(MAX(100.0 * ABS(avg_with_outliers - avg_without_outliers) / avg_with_outliers), 1)   AS max_change_pct
FROM pairs;
