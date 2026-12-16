-- ============================================================
-- Analysis 04b: results and robustness checks for price positioning
-- Run after 04_price_positioning.sql
-- ============================================================

-- R1. Scope of the comparison
SELECT
    COUNT(DISTINCT product_code)  AS products_compared,
    COUNT(DISTINCT chain)         AS chains_in_base,
    COUNT(*)                      AS product_chain_prices
FROM product_chain_price_index;

-- R2. Chain ranking: cheapest to most expensive (index 100 = median of the chains compared)
SELECT chain, comparable_products, median_index, pct_vs_market, mean_index, pct_products_below_median
FROM view_chain_price_positioning
ORDER BY median_index;

-- R3. Robustness: repeat the ranking using only products sold by 4+ chains
WITH strong AS (
    SELECT product_code FROM product_chain_price_index GROUP BY product_code HAVING MAX(n_chains) >= 4
),
ranked AS (
    SELECT i.chain, i.price_index,
           ROW_NUMBER() OVER (PARTITION BY i.chain ORDER BY i.price_index) AS rn,
           COUNT(*)     OVER (PARTITION BY i.chain)                        AS n
    FROM product_chain_price_index AS i
    JOIN strong ON strong.product_code = i.product_code
)
SELECT chain, MAX(n) AS comparable_products, ROUND(AVG(price_index), 1) AS median_index
FROM ranked
WHERE rn IN ((n + 1) / 2, (n + 2) / 2)
GROUP BY chain
HAVING MAX(n) >= 100
ORDER BY median_index;

-- R4. Sanity check: indices outside 50-200 (possible entry errors)
SELECT
    SUM(price_index < 50 OR price_index > 200)                              AS extreme_indices,
    COUNT(*)                                                                AS total_indices,
    ROUND(100.0 * SUM(price_index < 50 OR price_index > 200) / COUNT(*), 2) AS pct_extreme
FROM product_chain_price_index;
