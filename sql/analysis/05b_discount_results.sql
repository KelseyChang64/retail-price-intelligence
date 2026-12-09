-- ============================================================
-- Analysis 05b: discount results and data-quality checks
-- Run after 05_discount_analysis.sql
-- ============================================================

-- D1. Discount frequency and depth by country (original currencies kept separate)
SELECT * FROM view_discount_by_country ORDER BY observations DESC;

-- D2. Discount type mix, France and United States
SELECT country_code, discount_type, discounted, share_pct, avg_depth_pct
FROM view_discount_type_mix
WHERE country_code IN ('FR', 'US')
ORDER BY country_code, discounted DESC;

-- D3. France: chains by discount frequency
SELECT chain, observations, discounted, discount_rate_pct, with_valid_depth, avg_depth_pct, depth_reliable
FROM view_discount_by_chain
WHERE country_code = 'FR'
ORDER BY discount_rate_pct DESC;

-- D4. United States: chains by discount frequency
SELECT chain, observations, discounted, discount_rate_pct, with_valid_depth, avg_depth_pct, depth_reliable
FROM view_discount_by_chain
WHERE country_code = 'US'
ORDER BY discount_rate_pct DESC;

-- D5. Data quality: how many discounted records have a usable original price?
SELECT
    country_code,
    SUM(is_discounted)                                                        AS discounted,
    SUM(has_valid_depth)                                                      AS usable_for_depth,
    ROUND(100.0 * SUM(has_valid_depth) / SUM(is_discounted), 1)               AS pct_usable
FROM discount_observations
GROUP BY country_code
HAVING SUM(is_discounted) >= 1000
ORDER BY discounted DESC;

-- D6. Depth sanity check: extreme discounts above 80% in France (likely entry errors or clearance)
SELECT
    SUM(depth_pct > 80)                                        AS discounts_over_80pct,
    COUNT(depth_pct)                                           AS valid_discounts,
    ROUND(100.0 * SUM(depth_pct > 80) / COUNT(depth_pct), 1)   AS pct_over_80
FROM discount_observations
WHERE country_code = 'FR' AND currency = 'EUR';
