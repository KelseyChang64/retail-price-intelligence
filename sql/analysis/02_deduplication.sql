-- ============================================================
-- Analysis 02: Duplicate price observations (flag, do not delete)
--
-- Problem: the cleaning step kept every source row and warned that
-- some observations look duplicated. Here they are investigated in SQL.
--
-- Definition of a candidate duplicate: same product, same retailer,
-- same observation date, same price, same currency and same discount
-- flag. Within each such group the row with the lowest source_price_id
-- is kept (dup_rank = 1); the others are flagged as duplicates.
--
-- Nothing is deleted from price_observations. The flags live in
-- observation_flags and a de-duplicated view is provided for analyses
-- that need one row per observation.
--
-- Note: these rows are not provably errors. They carry different
-- source timestamps and URLs, so some may be independent contributions
-- of the same price on the same day. Flagging keeps that decision open.
-- Safe to re-run.
-- ============================================================

DROP VIEW  IF EXISTS view_price_observations_dedup;
DROP TABLE IF EXISTS observation_flags;

CREATE TABLE observation_flags AS
WITH ranked AS (
    SELECT
        source_price_id,
        ROW_NUMBER() OVER w AS dup_rank,
        COUNT(*)     OVER w AS dup_group_size
    FROM price_observations
    WHERE retailer_id IS NOT NULL
    WINDOW w AS (
        PARTITION BY product_code, retailer_id, observed_date, price, currency,
                     COALESCE(price_is_discounted, '')
        ORDER BY source_price_id
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    )
)
SELECT
    source_price_id,
    dup_rank,
    dup_group_size,
    CASE WHEN dup_rank > 1 THEN 1 ELSE 0 END AS is_duplicate
FROM ranked;

CREATE UNIQUE INDEX idx_observation_flags_id ON observation_flags (source_price_id);

-- One row per distinct observation (observations without a retailer are kept)
CREATE VIEW view_price_observations_dedup AS
SELECT o.*
FROM price_observations AS o
LEFT JOIN observation_flags AS f ON f.source_price_id = o.source_price_id
WHERE COALESCE(f.is_duplicate, 0) = 0;
