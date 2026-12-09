-- ============================================================
-- Analysis 02b: duplicate results and impact on later analyses
-- Run after 02_deduplication.sql (U6 also needs Analysis 01)
-- ============================================================

-- U1. Overview
SELECT
    (SELECT COUNT(*) FROM price_observations)                         AS total_rows,
    COUNT(*) FILTER (WHERE dup_rank = 1 AND dup_group_size > 1)       AS duplicate_groups,
    SUM(CASE WHEN dup_group_size > 1 THEN 1 ELSE 0 END)               AS rows_in_duplicate_groups,
    SUM(is_duplicate)                                                 AS rows_flagged_duplicate,
    ROUND(100.0 * SUM(is_duplicate) / (SELECT COUNT(*) FROM price_observations), 2) AS pct_of_rows
FROM observation_flags;

-- U2. How big are the duplicate groups?
SELECT
    CASE WHEN dup_group_size = 2 THEN '2'
         WHEN dup_group_size = 3 THEN '3'
         WHEN dup_group_size BETWEEN 4 AND 5 THEN '4-5'
         WHEN dup_group_size BETWEEN 6 AND 20 THEN '6-20'
         ELSE '21+' END                       AS group_size,
    COUNT(*)                                  AS rows_flagged,
    COUNT(*) FILTER (WHERE dup_rank = 1)      AS groups
FROM observation_flags
WHERE dup_group_size > 1
GROUP BY 1
ORDER BY MIN(dup_group_size);

-- U3. The five largest duplicate groups (same price recorded many times in one day)
SELECT
    o.product_code,
    r.retailer_name,
    o.observed_date,
    o.price,
    o.currency,
    f.dup_group_size
FROM observation_flags AS f
JOIN price_observations AS o ON o.source_price_id = f.source_price_id
JOIN retailers          AS r ON r.retailer_id = o.retailer_id
WHERE f.dup_rank = 1
ORDER BY f.dup_group_size DESC
LIMIT 5;

-- U4. Duplicate rows by country (share of that country's observations)
SELECT
    r.country_code,
    COUNT(*)                                                    AS observations,
    SUM(f.is_duplicate)                                         AS flagged_duplicates,
    ROUND(100.0 * SUM(f.is_duplicate) / COUNT(*), 2)            AS pct_duplicate
FROM observation_flags AS f
JOIN price_observations AS o ON o.source_price_id = f.source_price_id
JOIN retailers          AS r ON r.retailer_id = o.retailer_id
GROUP BY r.country_code
HAVING COUNT(*) >= 4000
ORDER BY flagged_duplicates DESC;

-- U5. Conflicting prices: same product, retailer and day with more than one regular price
WITH day_prices AS (
    SELECT
        product_code, retailer_id, observed_date, currency,
        MIN(price) AS min_price,
        MAX(price) AS max_price
    FROM view_price_observations_dedup
    WHERE retailer_id IS NOT NULL
      AND COALESCE(price_is_discounted, 'False') <> 'True'
    GROUP BY product_code, retailer_id, observed_date, currency
)
SELECT
    COUNT(*)                                                      AS product_retailer_days,
    SUM(max_price > min_price)                                    AS days_with_conflicting_prices,
    ROUND(100.0 * SUM(max_price > min_price) / COUNT(*), 2)       AS pct_conflicting,
    ROUND(AVG(CASE WHEN max_price > min_price
                   THEN 100.0 * (max_price - min_price) / min_price END), 1) AS avg_spread_pct
FROM day_prices;

-- U6. Impact on the price positioning analysis (Analysis 04): France, EUR, regular prices since 2025-01-01.
-- Compare the average price per product and chain with and without duplicates.
WITH base AS (
    SELECT o.product_code, rc.chain, o.price, COALESCE(f.is_duplicate, 0) AS is_duplicate
    FROM price_observations AS o
    JOIN retailers          AS r  ON r.retailer_id  = o.retailer_id
    JOIN retailer_chains    AS rc ON rc.retailer_id = o.retailer_id
    LEFT JOIN observation_flags AS f ON f.source_price_id = o.source_price_id
    WHERE r.country_code = 'FR' AND o.currency = 'EUR'
      AND o.observed_date >= '2025-01-01'
      AND rc.mapped = 1
      AND COALESCE(o.price_is_discounted, 'False') <> 'True'
),
pairs AS (
    SELECT
        product_code, chain,
        AVG(price)                                              AS avg_with_dups,
        AVG(CASE WHEN is_duplicate = 0 THEN price END)          AS avg_without_dups
    FROM base
    GROUP BY product_code, chain
)
SELECT
    COUNT(*)                                                                         AS product_chain_pairs,
    SUM(ABS(avg_with_dups - avg_without_dups) > 0.0001)                              AS pairs_with_changed_average,
    ROUND(100.0 * SUM(ABS(avg_with_dups - avg_without_dups) > 0.0001) / COUNT(*), 2) AS pct_changed,
    ROUND(MAX(100.0 * ABS(avg_with_dups - avg_without_dups) / avg_with_dups), 1)     AS max_change_pct,
    ROUND(AVG(100.0 * ABS(avg_with_dups - avg_without_dups) / avg_with_dups), 3)     AS avg_abs_change_pct
FROM pairs;

-- U7. Impact on discount frequency: France discount rate with and without duplicates
SELECT
    ROUND(100.0 * AVG(o.price_is_discounted = 'True'), 2)                                    AS rate_with_dups_pct,
    ROUND(100.0 * SUM(CASE WHEN COALESCE(f.is_duplicate, 0) = 0 AND o.price_is_discounted = 'True' THEN 1 ELSE 0 END)
                / SUM(CASE WHEN COALESCE(f.is_duplicate, 0) = 0 THEN 1 ELSE 0 END), 2)       AS rate_without_dups_pct
FROM price_observations AS o
JOIN retailers          AS r ON r.retailer_id = o.retailer_id
LEFT JOIN observation_flags AS f ON f.source_price_id = o.source_price_id
WHERE r.country_code = 'FR' AND o.currency = 'EUR';
