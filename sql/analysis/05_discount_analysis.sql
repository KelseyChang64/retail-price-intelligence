-- ============================================================
-- Analysis 05: Discount frequency and depth
--
-- Business questions:
--   1. How often are observed prices marked as discounted?
--   2. How deep are the discounts (percent below the original price)?
--   3. Which discount types dominate, and how do chains differ?
--
-- Definitions:
--   discount frequency = discounted observations / all observations
--   discount depth     = (price_without_discount - price) / price_without_discount
--   Depth is only computed where the original price is present and
--   higher than the discounted price ("valid" discounts).
--   Currencies are never mixed: every result is grouped by country
--   and currency, and chain results are limited to one country.
--
-- Uses the cleaned observations (duplicates and outliers removed).
-- Requires: Analyses 01, 02 and 03. Safe to re-run.
-- ============================================================

DROP VIEW  IF EXISTS view_discount_by_country;
DROP VIEW  IF EXISTS view_discount_type_mix;
DROP VIEW  IF EXISTS view_discount_by_chain;
DROP TABLE IF EXISTS discount_observations;

-- Observation-level base table with the depth already computed
CREATE TABLE discount_observations AS
SELECT
    o.source_price_id,
    r.country_code,
    o.currency,
    rc.chain,
    rc.mapped,
    o.observed_date,
    CASE WHEN o.price_is_discounted = 'True' THEN 1 ELSE 0 END                 AS is_discounted,
    COALESCE(o.discount_type, 'NOT SPECIFIED')                                 AS discount_type,
    CASE WHEN o.price_is_discounted = 'True'
          AND o.price_without_discount > o.price
         THEN 1 ELSE 0 END                                                     AS has_valid_depth,
    CASE WHEN o.price_is_discounted = 'True'
          AND o.price_without_discount > o.price
         THEN 100.0 * (o.price_without_discount - o.price) / o.price_without_discount
    END                                                                        AS depth_pct
FROM view_price_observations_clean AS o
JOIN retailers          AS r  ON r.retailer_id  = o.retailer_id
JOIN retailer_chains    AS rc ON rc.retailer_id = o.retailer_id;

CREATE INDEX idx_discobs_country ON discount_observations (country_code, currency);
CREATE INDEX idx_discobs_chain   ON discount_observations (country_code, chain);

-- Country level (only country-currency pairs with enough observations)
CREATE VIEW view_discount_by_country AS
SELECT
    country_code,
    currency,
    COUNT(*)                                                        AS observations,
    SUM(is_discounted)                                              AS discounted,
    ROUND(100.0 * SUM(is_discounted) / COUNT(*), 1)                 AS discount_rate_pct,
    SUM(has_valid_depth)                                            AS with_valid_depth,
    ROUND(AVG(depth_pct), 1)                                        AS avg_depth_pct
FROM discount_observations
GROUP BY country_code, currency
HAVING COUNT(*) >= 4000;

-- Discount type mix (share of discounted observations) by country
CREATE VIEW view_discount_type_mix AS
SELECT
    country_code,
    discount_type,
    COUNT(*)                                                                         AS discounted,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY country_code), 1)      AS share_pct,
    ROUND(AVG(depth_pct), 1)                                                         AS avg_depth_pct
FROM discount_observations
WHERE is_discounted = 1
GROUP BY country_code, discount_type;

-- Chain level: frequency and depth (recognized chains only, one country at a time)
CREATE VIEW view_discount_by_chain AS
SELECT
    country_code,
    chain,
    COUNT(*)                                                        AS observations,
    SUM(is_discounted)                                              AS discounted,
    ROUND(100.0 * SUM(is_discounted) / COUNT(*), 1)                 AS discount_rate_pct,
    SUM(has_valid_depth)                                            AS with_valid_depth,
    ROUND(AVG(depth_pct), 1)                                        AS avg_depth_pct,
    -- depth is only comparable when it rests on at least 100 valid discounts
    CASE WHEN SUM(has_valid_depth) >= 100 THEN 'yes' ELSE 'no' END  AS depth_reliable
FROM discount_observations
WHERE mapped = 1
GROUP BY country_code, chain
HAVING COUNT(*) >= 1000;
