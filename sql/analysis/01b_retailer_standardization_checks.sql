-- ============================================================
-- Analysis 01b: validation of the retailer standardization
-- Run after 01_retailer_standardization.sql
-- ============================================================

-- C1. Coverage: how many retailers and observations got a recognized chain?
SELECT
    COUNT(*)                                                    AS retailer_locations,
    SUM(mapped)                                                 AS mapped_locations,
    ROUND(100.0 * SUM(mapped) / COUNT(*), 1)                    AS pct_locations_mapped
FROM retailer_chains;

SELECT
    COUNT(*)                                                    AS observations_with_retailer,
    SUM(rc.mapped)                                              AS observations_mapped,
    ROUND(100.0 * SUM(rc.mapped) / COUNT(*), 1)                 AS pct_observations_mapped
FROM price_observations AS o
JOIN retailer_chains    AS rc ON rc.retailer_id = o.retailer_id;

-- C2. Consolidation among mapped retailers: raw names -> chains
SELECT
    COUNT(DISTINCT retailer_name)                               AS distinct_raw_names,
    COUNT(DISTINCT chain)                                       AS distinct_chains
FROM retailer_chains
WHERE mapped = 1;

-- C3. Top chains by number of observations (all countries, original currencies untouched)
SELECT
    rc.chain,
    COUNT(DISTINCT rc.retailer_id)                              AS store_locations,
    COUNT(DISTINCT rc.retailer_name)                            AS raw_name_variants,
    COUNT(*)                                                    AS observations
FROM price_observations AS o
JOIN retailer_chains    AS rc ON rc.retailer_id = o.retailer_id
WHERE rc.mapped = 1
GROUP BY rc.chain
ORDER BY observations DESC
LIMIT 15;

-- C4. Which raw names were merged into E.Leclerc? (example of the clean-up)
SELECT retailer_name, COUNT(*) AS store_locations
FROM retailer_chains
WHERE chain = 'E.Leclerc'
GROUP BY retailer_name
ORDER BY store_locations DESC
LIMIT 15;

-- C5. Largest unmapped names by observations (candidates for new rules)
SELECT rc.retailer_name, COUNT(*) AS observations
FROM price_observations AS o
JOIN retailer_chains    AS rc ON rc.retailer_id = o.retailer_id
WHERE rc.mapped = 0
GROUP BY rc.retailer_name
ORDER BY observations DESC
LIMIT 15;
