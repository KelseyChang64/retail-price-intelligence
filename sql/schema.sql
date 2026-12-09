-- ============================================================
-- Retail Product Intelligence -- database schema (SQLite)
-- Author: Qi Chang
-- Tables: products, retailers, price_observations, product_categories
-- Notes:
--   * Prices keep their ORIGINAL currency; never aggregate across currencies.
--   * Blank CSV fields are loaded as NULL (see python/build_database.py).
--   * This file is safe to re-run (IF NOT EXISTS everywhere).
-- ============================================================

PRAGMA foreign_keys = ON;

-- Create Table "products"
CREATE TABLE IF NOT EXISTS "products" (
    "product_code" TEXT,
    "product_name" TEXT,
    "quantity" TEXT,
    "product_quantity" NUMERIC,
    "product_quantity_unit" TEXT,
    "brands" TEXT,
    "brands_tags" TEXT,
    "categories_tags" TEXT,
    "labels_tags" TEXT,
    "nutriscore_grade" TEXT,
    "environmental_score_grade" TEXT,
    "nova_group" INTEGER,
    "product_url" TEXT,
    PRIMARY KEY ("product_code")
);

-- Create Table "retailers"
CREATE TABLE IF NOT EXISTS "retailers" (
    "retailer_id" TEXT,
    "retailer_name" TEXT NOT NULL,
    "retailer_brand" TEXT,
    "retailer_type" TEXT,
    "location_type" TEXT,
    "city" TEXT,
    "country" TEXT,
    "country_code" TEXT,
    PRIMARY KEY ("retailer_id")
);

-- Create Table "price_observations"
CREATE TABLE IF NOT EXISTS "price_observations" (
    "source_price_id" INTEGER PRIMARY KEY,
    "id" TEXT NOT NULL UNIQUE,
    "product_code" TEXT NOT NULL,
    "retailer_id" TEXT,
    "price" NUMERIC NOT NULL CHECK ("price" >= 0),
    "currency" TEXT NOT NULL,
    "observed_date" TEXT NOT NULL,
    "price_is_discounted" TEXT,
    "price_without_discount" NUMERIC,
    "discount_type" TEXT,
    "price_per" TEXT,
    "source" TEXT,
    "record_type" TEXT,
    "product_source" TEXT,
    "location_type" TEXT,
    "source_created_at" TEXT,
    "source_updated_at" TEXT,
    "source_url" TEXT,
    "source_license" TEXT,
    "first_seen_at" TEXT,
    "last_seen_at" TEXT,
    "content_hash" TEXT,
    "change_type" TEXT CHECK ("change_type" IN ('new', 'updated', 'unchanged')),
    FOREIGN KEY ("product_code") REFERENCES "products" ("product_code"),
    FOREIGN KEY ("retailer_id") REFERENCES "retailers" ("retailer_id")
);

CREATE TABLE IF NOT EXISTS "product_categories" (
    "product_code" TEXT NOT NULL,
    "category_tag" TEXT NOT NULL,
    PRIMARY KEY ("product_code", "category_tag"),
    FOREIGN KEY ("product_code") REFERENCES "products" ("product_code")
);

-- Create Index
CREATE INDEX IF NOT EXISTS idx_price_observations_product_code
    ON price_observations (product_code);

CREATE INDEX IF NOT EXISTS idx_price_observations_retailer_id
    ON price_observations (retailer_id);

CREATE INDEX IF NOT EXISTS idx_price_observations_observed_date
    ON price_observations (observed_date);

CREATE INDEX IF NOT EXISTS idx_price_observations_currency
    ON price_observations (currency);

CREATE INDEX IF NOT EXISTS idx_retailers_country_code
    ON retailers (country_code);

CREATE INDEX IF NOT EXISTS idx_retailers_city
    ON retailers (city);

CREATE INDEX IF NOT EXISTS idx_product_categories_category_tag
    ON product_categories (category_tag);

-- Create  View
-- View overall dataset coverage and discount-data quality.
CREATE VIEW IF NOT EXISTS "view_dataset_overview" AS
SELECT
    (SELECT COUNT(*) FROM "products") AS "product_count",
    (SELECT COUNT(*) FROM "retailers") AS "retailer_count",
    (SELECT COUNT(*) FROM "price_observations") AS "observation_count",
    (SELECT COUNT(*) FROM "product_categories") AS "product_category_links",
    (SELECT COUNT(*) FROM "price_observations" WHERE "price_is_discounted" = 'True') AS "discounted_observations",
    (SELECT COUNT(*) FROM "price_observations" WHERE "retailer_id" IS NULL) AS "observations_without_retailer",
    (SELECT COUNT(*) FROM "price_observations"
        WHERE "price_is_discounted" = 'True'
        AND "price_without_discount" > "price")
        AS "discounted_observations_with_valid_original_price";


-- View retailer coverage by country and retailer type.
CREATE VIEW IF NOT EXISTS "view_retailer_coverage" AS
SELECT
    "retailers"."country",
    "retailers"."country_code",
    "retailers"."retailer_type",
    COUNT(DISTINCT "retailers"."retailer_id") AS "retailer_count",
    COUNT("price_observations"."source_price_id") AS "observation_count"
FROM "retailers"
LEFT JOIN "price_observations"
    ON "price_observations"."retailer_id" = "retailers"."retailer_id"
GROUP BY "retailers"."country", "retailers"."country_code", "retailers"."retailer_type";


-- View comparable observed prices for the same product at each retailer.
-- Currency is part of the grouping to prevent cross-currency comparisons.
CREATE VIEW IF NOT EXISTS "view_product_retailer_prices" AS
SELECT
    "products"."product_code",
    "products"."product_name",
    "retailers"."retailer_id",
    "retailers"."retailer_name",
    "retailers"."city",
    "retailers"."country",
    "price_observations"."currency",
    COUNT(*) AS "observation_count",
    ROUND(AVG("price_observations"."price"), 2) AS "average_price",
    ROUND(MIN("price_observations"."price"), 2) AS "minimum_price",
    ROUND(MAX("price_observations"."price"), 2) AS "maximum_price"
FROM "price_observations"
JOIN "products"
    ON "products"."product_code" = "price_observations"."product_code"
JOIN "retailers"
    ON "retailers"."retailer_id" = "price_observations"."retailer_id"
GROUP BY
    "products"."product_code", "products"."product_name",
    "retailers"."retailer_id", "retailers"."retailer_name", "retailers"."city", "retailers"."country",
    "price_observations"."currency";



