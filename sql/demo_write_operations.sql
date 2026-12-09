-- ============================================================
-- Demo: INSERT / UPDATE on price_observations
-- Wrapped in a transaction and rolled back at the end,
-- so running this file never changes the real data.
-- ============================================================

BEGIN TRANSACTION;

-- D1. Add a new observed-price record.
-- The referenced product_code and retailer_id must already exist.
INSERT INTO "price_observations"
    ("source_price_id", "id", "product_code", "retailer_id", "price", "currency", "observed_date")
SELECT
    (SELECT COALESCE(MAX("source_price_id"), 0) + 1 FROM "price_observations"),
    'demo_observation_001',
    (SELECT "product_code" FROM "products" ORDER BY "product_code" LIMIT 1),
    (SELECT "retailer_id" FROM "retailers" ORDER BY "retailer_id" LIMIT 1),
    9.99,
    'CAD',
    '2026-12-05'
WHERE NOT EXISTS (
    SELECT 1 FROM "price_observations" WHERE "id" = 'demo_observation_001'
);

-- D2. Correct the price of the sample observation.
UPDATE "price_observations"
SET "price" = 8.99
WHERE "id" = 'demo_observation_001';

-- D3. Add discount information to the sample observation.
UPDATE "price_observations"
SET "price_is_discounted" = 'True',
    "price_without_discount" = 9.99,
    "discount_type" = 'sale'
WHERE "id" = 'demo_observation_001';

-- Check the result before it is rolled back.
SELECT "id", "price", "currency", "price_is_discounted", "price_without_discount", "discount_type"
FROM "price_observations"
WHERE "id" = 'demo_observation_001';

ROLLBACK;
