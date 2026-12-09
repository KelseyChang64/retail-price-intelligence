-- ============================================================
-- Basic exploration queries (read-only)
-- Deeper business analyses live in sql/analysis/
-- ============================================================

-- Q1. What is the overall size and basic coverage of the dataset?
SELECT * FROM "view_dataset_overview";

-- Q2. Which product categories contain the most products?
SELECT "category_tag", COUNT(DISTINCT "product_code") AS "product_count"
FROM "product_categories"
GROUP BY "category_tag"
ORDER BY "product_count" DESC
LIMIT 10;

-- Q3. For one product, how do observed prices differ across retailers?
-- Compare only the same product and currency.
-- Example: Nutella (product_code 3017620422003), observed in EUR.
-- Change the product_code / currency to explore other products.
SELECT "retailer_name", "city", "country", "currency", "observation_count", "average_price", "minimum_price", "maximum_price"
FROM "view_product_retailer_prices"
WHERE "product_code" = '3017620422003'
  AND "currency" = 'EUR'
ORDER BY "average_price"
LIMIT 10;

-- Q4. Which countries and retailer types have the widest data coverage?
SELECT "country", "country_code", "retailer_type", "retailer_count", "observation_count"
FROM "view_retailer_coverage"
ORDER BY "observation_count" DESC
LIMIT 10;
