-- ============================================================
-- Analysis 04: Retail price positioning index (France, EUR)
--
-- Business question:
--   For the same product, which retail chains are priced above or
--   below the other chains in the comparison, and by how much?
--
-- Method:
--   1. Scope: cleaned observations, France, EUR only (no currency mixing), observations from
--      2025-01-01 onward (avoids comparing prices years apart), chains
--      recognized in Analysis 01, regular (non-discounted) prices only.
--   2. One price per product per chain = average of its observations.
--   3. Keep products sold by at least 3 chains, so a reference price exists.
--   4. Reference price = median of the chain-level prices for that product.
--   5. Price index = chain price / reference price * 100
--      (100 = median of the chains compared, 110 = 10% above, 90 = 10% below).
--   6. Chain index = median of its product indices (robust to outliers).
--      Chains with fewer than 200 comparable products are not ranked.
--
-- Uses the cleaned observations (duplicates and outliers removed).
-- Requires: Analyses 01 (retailer_chains), 02 and 03 (view_price_observations_clean).
-- Safe to re-run.
-- ============================================================

DROP VIEW  IF EXISTS view_chain_price_positioning;
DROP TABLE IF EXISTS product_chain_price_index;
DROP TABLE IF EXISTS product_chain_prices;

-- Step 1-2: one average regular price per product and chain
CREATE TABLE product_chain_prices AS
SELECT
    o.product_code,
    rc.chain,
    COUNT(*)                         AS observation_count,
    ROUND(AVG(o.price), 4)           AS avg_price
FROM view_price_observations_clean AS o
JOIN retailers          AS r  ON r.retailer_id  = o.retailer_id
JOIN retailer_chains    AS rc ON rc.retailer_id = o.retailer_id
WHERE r.country_code = 'FR'
  AND o.currency = 'EUR'
  AND o.observed_date >= '2025-01-01'
  AND rc.mapped = 1
  AND COALESCE(o.price_is_discounted, 'False') <> 'True'
GROUP BY o.product_code, rc.chain;

CREATE INDEX idx_pcp_product ON product_chain_prices (product_code);

-- Step 3-5: reference price (median across the chains)  and index per product-chain
CREATE TABLE product_chain_price_index AS
WITH ranked AS (
    SELECT
        product_code,
        chain,
        avg_price,
        observation_count,
        ROW_NUMBER() OVER (PARTITION BY product_code ORDER BY avg_price) AS rn,
        COUNT(*)     OVER (PARTITION BY product_code)                    AS n_chains
    FROM product_chain_prices
),
reference AS (
    -- median of an odd or even count of chain prices
    SELECT product_code, ROUND(AVG(avg_price), 4) AS reference_price, MAX(n_chains) AS n_chains
    FROM ranked
    WHERE n_chains >= 3
      AND rn IN ((n_chains + 1) / 2, (n_chains + 2) / 2)
    GROUP BY product_code
)
SELECT
    p.product_code,
    p.chain,
    p.avg_price,
    p.observation_count,
    ref.reference_price,
    ref.n_chains,
    ROUND(100.0 * p.avg_price / ref.reference_price, 1) AS price_index
FROM product_chain_prices AS p
JOIN reference           AS ref ON ref.product_code = p.product_code;

CREATE INDEX idx_pcpi_chain ON product_chain_price_index (chain);

-- Step 6: chain-level positioning (median of product indices)
CREATE VIEW view_chain_price_positioning AS
WITH ranked AS (
    SELECT
        chain,
        price_index,
        ROW_NUMBER() OVER (PARTITION BY chain ORDER BY price_index) AS rn,
        COUNT(*)     OVER (PARTITION BY chain)                       AS n
    FROM product_chain_price_index
),
medians AS (
    SELECT chain, ROUND(AVG(price_index), 1) AS median_index, MAX(n) AS comparable_products
    FROM ranked
    WHERE rn IN ((n + 1) / 2, (n + 2) / 2)
    GROUP BY chain
)
SELECT
    m.chain,
    m.comparable_products,
    m.median_index,
    ROUND(m.median_index - 100, 1)            AS pct_vs_market,
    ROUND((SELECT AVG(price_index) FROM product_chain_price_index x WHERE x.chain = m.chain), 1) AS mean_index,
    ROUND(100.0 * (SELECT AVG(price_index < 100) FROM product_chain_price_index x WHERE x.chain = m.chain), 1) AS pct_products_below_median
FROM medians AS m
WHERE m.comparable_products >= 200;
