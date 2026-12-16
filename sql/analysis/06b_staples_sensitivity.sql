-- ============================================================
-- Analysis 06b: sensitivity check, ranking on widely stocked products
--
-- Question raised:
--   The chain ranking (04) gives every product the same weight. Would the
--   ranking change if we looked only at items shoppers are most likely to buy
--   every week?
--
-- Limitation:
--   The data has no purchase frequency or sales, so a real basket weighted by
--   how often customers buy each item cannot be built. As a rough proxy for
--   everyday staples, this check keeps only the products that are sold by many
--   of the ranked chains and repeats the ranking on them. It is a sensitivity
--   check, not a basket price.
--
-- Method:
--   1. Ranked chains = the chains in view_chain_price_positioning (200+ comparable products).
--   2. For each product, count how many ranked chains sell it.
--   3. Keep products sold by at least N ranked chains (N = 8, 7, 5).
--   4. Chain value = median of its product price indices on that subset
--      (same index as Analysis 04: 100 = median of the chains compared).
--   5. Chains with fewer than 30 products in a subset are not shown.
--
-- Requires: Analysis 04. Only reads tables and views. Safe to re-run.
-- ============================================================

-- R1. How many products are sold by N of the ranked chains
WITH base AS (
    SELECT i.chain, i.product_code
    FROM product_chain_price_index AS i
    JOIN view_chain_price_positioning AS v ON v.chain = i.chain
),
coverage AS (
    SELECT product_code, COUNT(DISTINCT chain) AS chains_carrying
    FROM base
    GROUP BY product_code
)
SELECT chains_carrying, COUNT(*) AS products
FROM coverage
GROUP BY chains_carrying
ORDER BY chains_carrying DESC;

-- R2. Chain ranking on widely stocked products (cheapest first within each subset)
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
ORDER BY min_chains DESC, median_index;
