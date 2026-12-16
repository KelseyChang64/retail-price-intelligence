# Design Document

By Qi Chang

Video overview: <URL https://youtu.be/C0gun60j-qQ>

## Scope

Retail Product Intelligence is a relational database project for exploring observed retail product prices alongside product catalogue, category, retailer, and location information.

The database uses four prepared CSV files derived from the global retail-product-prices.csv snapshot:
* Products, including product information
* Retailers, including retailer information
* Price_observations, each row represents a single price observation
* Product_categories, including product/category pair. A product can belong to multiple categories, and a category can contain multiple products.

All countries and currencies are retained. Prices are stored with their original currency. No currency conversion, country filtering, or automatic outlier removal is performed.

Python was used before the SQL stage to profile the source file and prepare the four relational CSVs. For this SQL project, the four CSVs are the import inputs. The database work begins with importing and validating those files, then continues through relational analysis using SQLite.

The prepared data retains all 288,006 source price-observation rows. Candidate duplicate observations identified during profiling were not deleted; they remain available for SQL investigation.

## Functional Requirements

Retail Product Intelligence allows users to explore retail products, observed prices, product categories, and retailer coverage through a relational database.

Users should be able to:

* Explore dataset coverage: View the overall number of products, retailers, price observations, product-category links, and key discount-data indicators.
* Analyze product categories: Identify the product categories containing the largest number of products.
* Compare observed prices: Examine price differences for a selected product across retailers, using the same currency for comparison.
* Analyze retailer coverage: Identify countries and retailer types with the highest numbers of observed price records.
* Manage price observations: Insert new price observations and update existing price and discount information.

## Representation

### Entities

The database includes the following entities:

#### Products

The `products` table includes:
* `product_code`, which specifies the product code as `TEXT`. This column serves as the `PRIMARY KEY`.
* `product_name`, which specifies the product's name as `TEXT`. `TEXT` is appropriate for descriptive product names. No `UNIQUE` constraint is applied because different products or package variations may share the same name.
* `quantity`, which stores the original human-readable product quantity information as `TEXT`.
* `product_quantity`, which specifies the numeric quantity of the product as `NUMERIC`.
* `product_quantity_unit`, which specifies the unit associated with `product_quantity`, such as grams (g) or millilitres (ml), as `TEXT`.
* `brands`, which specifies the product's brand name as `TEXT`.
* `brands_tags`, which stores standardized brand tags as `TEXT`.
* `categories_tags`, which stores the product's category tags as `TEXT`. The source represents this information as a serialized array. A separate `product_categories` table is also included to support relational category analysis.
* `labels_tags`, which stores product label tags as `TEXT`, such as labels identifying organic or other product characteristics when available.
* `nutriscore_grade`,  which stores the product's Nutri-Score grade as `TEXT`. The grade is represented by a letter or a descriptive value in the source dataset. No strict `CHECK` constraint is applied because the prepared data contains unexpected values that should remain available for data-quality analysis.
* `environmental_score_grade`, which stores the product's environmental score grade as `TEXT`.
* `nova_group`, which specifies the product's NOVA food processing group as `INTEGER`.
* `product_url`, which stores the source URL associated with the product as `TEXT`.

#### Retailers

The `retailers` table includes:
* `retailer_id`, which specifies the internally generated identifier for each retailer record as `TEXT`. This column serves as the `PRIMARY KEY`. The identifier is generated during Python data preparation using the retailer name, city, country code, and retailer type. It is stored as `TEXT` because it is a generated alphanumeric identifier rather than a sequential numeric value.
* `retailer_name`, which specifies the retailer's name as `TEXT`. A `NOT NULL` constraint ensures that every record in this table has a retailer name. No `UNIQUE` constraint is applied because the same retailer name may represent multiple locations.
* `retailer_brand`, which specifies the retailer's brand information as `TEXT`. This field may be missing when the source does not provide it.
* `retailer_type`, which specifies the type of retailer or place as `TEXT`, such as a `supermarket`, `pharmacy`, or `convenience store`. No fixed `CHECK` constraint is applied because the source contains a broad range of classifications that may change over time.
* `location_type`, which specifies the source location classification as `TEXT`, such as `OSM` or `ONLINE`. No fixed `CHECK` constraint is applied to allow additional source classifications in future data releases.
* `city`, which specifies the city associated with the retailer as `TEXT`.
* `country`, which specifies the country associated with the retailer as `TEXT`.
* `country_code`, which specifies the retailer's country code as `TEXT`. `TEXT` is used because country codes are identifiers rather than numerical values.

#### Price_observations

The `price_observations` table includes:
* `source_price_id`, which specifies the original price observation identifier as `INTEGER`. This column serves as the `PRIMARY KEY` because each source price observation has a unique numeric identifier.
* `id`, which stores the source record's hash identifier as `TEXT`. A `UNIQUE` constraint ensures that no two observations share the same source hash.
* `product_code`, which identifies the product associated with the price observation as `TEXT`. This column has a `NOT NULL` constraint because every price observation in the prepared dataset must be associated with a product. It is also a `FOREIGN KEY` referencing `products`(`product_code`).
* `retailer_id`, which identifies the retailer associated with the price observation as `TEXT`. It is a `FOREIGN KEY` referencing `retailers`(`retailer_id`). This field is allowed to be `NULL` because some source observations do not contain retailer information.
* `price`, which specifies the observed product price as `NUMERIC`. This type supports numerical comparisons and aggregations. A `NOT NULL` constraint ensures that every imported observation has a price, while a `CHECK` constraint requires the price to be greater or equal than zero.
* `currency`, which specifies the currency in which the price was observed as `TEXT`. A `NOT NULL` constraint ensures that each price is associated with a currency. This is important because prices in different currencies should not be directly compared or aggregated as equivalent amounts.
* `observed_date`, which specifies the date on which the price was observed as `TEXT`. SQLite does not have a dedicated date storage class, and ISO-formatted date strings can be used with SQLite date functions. A `NOT NULL` constraint ensures that every observation has an observation date.
* `price_is_discounted`, which indicates whether the observed price was marked as discounted in the source dataset. It is stored as `TEXT` to preserve the original True and False values during import.
* `price_without_discount`, which stores the price before discount, when available, as `NUMERIC`. This allows numerical comparison with the observed price.
* `discount_type`, which specifies the type of discount, when provided, as `TEXT`.
* `price_per`, which stores the source's price-per information as `TEXT`. It is retained for completeness, although this field is missing throughout the supplied snapshot.
* `source`, which specifies the system from which the price observation originated as `TEXT`.
* `record_type`, which specifies the type of source record as `TEXT`.
* `product_source`, which identifies the source of the associated product information as `TEXT`.
* `location_type`, which specifies the source classification of the observation's location as `TEXT`.
* `source_created_at`, which stores the source record's creation timestamp as `TEXT`.
* `source_updated_at`, which stores the source record's last update timestamp as `TEXT`.
* `source_url`, which stores the URL associated with the source observation as `TEXT`.
* `source_license`, which stores the license information associated with the source record as `TEXT`.
* `first_seen_at`, which stores the first-seen timestamp in the dataset snapshot as `TEXT`.
* `last_seen_at`, which stores the most recent seen timestamp in the dataset snapshot as `TEXT`.
* `content_hash`, which stores a hash used to identify or track the record's content as `TEXT`.
* `change_type`, which specifies the record's change status in the source snapshot as `TEXT`, such as `new`, `updated`, or `unchanged`. This field describes changes to the data record, not changes in the product's price.

#### Product_categories

The "product_categories" table includes:
* `product_code`, which identifies the product associated with a category tag as `TEXT`. This column is a `FOREIGN KEY` referencing `products`(`product_code`). It is also part of the table's composite `PRIMARY KEY`.
* `category_tag`, which specifies one standardized product category tag as `TEXT`. This column is also part of the composite `PRIMARY KEY`.

A composite PRIMARY KEY on (product_code, category_tag) ensures that the same category tag cannot be assigned to the same product more than once.

This table is necessary because one product can belong to multiple categories, while one category can be associated with many products. Separating these relationships into a bridge table avoids storing multiple category values in a single relational field and makes category-based SQL queries easier to write.

### Relationships

![ER Diagram](diagram.png)

The four tables are connected through the following relationships:
* One product can have many price observations. Each price observation must reference one product.
* One retailer/location can be associated with many price observations. A price observation may have no retailer reference if the retailer information is missing.
* One product can have many category tags. Each product/category relationship is stored as a separate row in product_categories.

## Optimizations

Several indexes were created to improve the performance of queries that frequently filter or join records using specific columns:
* `idx_price_observations_product_code`: Indexes `product_code` in the `price_observations` table. This helps retrieve price observations for a specific product and supports joins with the products table.
* `idx_price_observations_retailer_id`: Indexes `retailer_id` in `price_observations`. This improves queries that retrieve observations from a specific retailer and supports joins with the retailers table.
* `idx_price_observations_observed_date`: Indexes `observed_date` to improve date-based filtering and time-series analysis.
* `idx_price_observations_currency`: Indexes `currency` to make it more efficient to filter observations by currency, which is important because prices in different currencies should not be directly compared.
* `idx_retailers_country_code`: Indexes `country_code` to support filtering retailers by country.
* `idx_retailers_city`: Indexes `city` to support location-based analysis.
* `idx_product_categories_category_tag`: Indexes `category_tag` to improve searches for products belonging to a particular category.

These indexes were selected because their columns are expected to be frequently used in joins and filtering conditions. Indexes were not created for every column because they require additional storage and can increase the cost of inserting, updating, and deleting records.

The `IF NOT EXISTS` clause is used when creating indexes so that the schema script can be executed repeatedly without raising an error when an index with the same name already exists.

## Limitations

The database has several limitations resulting from both the source dataset and the design decisions made during data preparation:
* `No sales or transaction data`: The database stores observed product prices, not actual sales transactions. It cannot directly represent sales volume, revenue, profit, inventory levels, or customer purchasing behavior.
* `No currency conversion`: Observations retain their original currencies. Prices from different currencies cannot be directly compared without an additional exchange-rate dataset and conversion logic.
* `Incomplete product information`: Some products have missing brand, category, quantity, or other descriptive attributes. The database allows several of these fields to be NULL, so analyses based on these attributes may not cover every product.
* `Incomplete retailer information`: Some price observations do not have an identifiable retailer. In these cases, retailer_id is NULL, which means those observations cannot be associated with a retailer in retailer-level analysis.
* `Simplified retailer identification`: Retailers are identified using a combination of retailer name, city, country code, and retailer type. This approach may not always distinguish individual store branches accurately, especially when location information is missing or inconsistent.
* `Limited product history`: The products table stores one selected descriptive record for each product code. If product attributes change over time, this design does not preserve a complete history of those changes.
* `No standardized unit pricing`: Product quantities and units are not consistently available. As a result, reliable price-per-unit comparisons may not be possible for all products.
* `Snapshot-based data`: The database represents the observations available in the supplied dataset. It does not guarantee continuous price monitoring or provide a complete history of every product's prices.

These limitations mean that the database is primarily designed for analyzing observed product prices across products, retailers, locations, currencies, and observation dates. It is not designed to replace a point-of-sale, inventory management, or financial reporting system.


## Database Source

This project uses the Retail Product Catalog & Observed Prices (2026-09-01) dataset published by WebTruffle.

The dataset is based on data from Open Prices and Open Food Facts, with location data from OpenStreetMap.

The dataset is distributed under the Open Database License (ODbL 1.0).


## Analysis layer (added after the CS50 submission)

The four core tables above are never modified. The SQL files in `sql/analysis/` run in numbered order and add derived tables and views on top of them. Files ending in `b` only report results.

| Step | Object created | Purpose |
|---|---|---|
| 01 | `retailer_chains` | Maps each retailer to a chain and banner, so that spelling variants of one chain are grouped |
| 02 | `observation_flags`, `view_price_observations_dedup` | Flags candidate duplicate observations; nothing is deleted |
| 03 | `price_outlier_flags`, `view_price_observations_clean` | Flags prices far from the same product's median; the clean view excludes duplicates and outliers |
| 04 | `product_chain_prices`, `product_chain_price_index`, `view_chain_price_positioning` | Price positioning index by chain (France, EUR) |
| 05 | `discount_observations` and discount views | Discount frequency and depth by country and chain |
| 06b | (results only) | Sensitivity check: repeats the chain ranking on products sold by many chains, a rough proxy for everyday items |

Design choices:
- **Flag, do not delete.** Duplicates and outliers are marked in separate tables, and the cleaned data is exposed as a view. The original rows stay available, and the effect of cleaning is measured in `02b` and `03b`.
- **Cleaning comes before analysis.** Steps 04 and 05 read `view_price_observations_clean`.
- **No currency mixing.** Every price comparison stays inside one currency; the positioning analysis is limited to France / EUR.
- **Observed prices, not sales.** The data supports price and discount analysis only, not sales volume, revenue, inventory or margin.
- **Comparisons are within the data.** "Median" in the positioning index means the median of the chains compared, not the whole French market. See `LIMITATIONS.md`.

Run the whole pipeline with `python python/run_all.py --db retail.db`.
