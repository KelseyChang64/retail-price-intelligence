# Retail Price Intelligence

How do French grocery chains position on price and promotion? This project cleans 288,006 crowd-sourced shelf-price observations with SQL (SQLite), builds a price-positioning index and a discount analysis, and presents the results in a four-page Power BI dashboard.

**Tools:** SQL (SQLite: CTEs, window functions, views), Python (pandas, sqlite3), Power BI

![Overview](docs/images/01_overview.png)

> **Read this first:** the figures below compare the 11 chains that have enough products in this crowd-sourced dataset. They are not a sample of, or a projection to, the whole French market. See [LIMITATIONS.md](LIMITATIONS.md).

## Key findings

| Finding | Evidence |
|---|---|
| **E.Leclerc is the cheapest of the 11 chains compared: 9% below the 11-chain median.** | Index built on 5,159 products across 11 chains; 87% of E.Leclerc's 4,276 comparable products are priced below the cross-chain median. |
| **Spar is the most expensive of the 11 chains compared (25% above the 11-chain median).** | Based on 348 comparable products. Franprix (+19%, 1,380 products), Monoprix (+10%) and Casino (+9%) follow. |
| **Auchan, Carrefour and Intermarché sit at the 11-chain median.** | Index of about 100. Use the mean index and the share of products below median to tell them apart, because medians tie at 100. |
| **The ranking holds on widely stocked products.** | On the 109 products sold by at least 8 of the 11 chains (a rough proxy for everyday items), E.Leclerc is still cheapest (about 16% below) and Spar still most expensive (about 32% above). The middle of the ranking moves. See the sensitivity check below. |
| **Low price does not mean more promotions.** | E.Leclerc's share of discounted prices (2.5%) is mid-pack among 9 chains. Franprix has the highest (6.9%). |
| **Discounts are rare in French prices: 2.4% of observations, average depth 22%.** | The US shows 37.0%, but 66% of US discounts are loyalty-program prices and Safeway alone is about half of US observations, so this reflects how contributors record prices. |
| **Discount depth differs by chain.** | Among French chains with 100+ valid depths: E.Leclerc 28.6%, Monoprix 25.5%, Carrefour 23.7%, Auchan 13.7%, Biocoop 6.1%. |

## Dashboard

| Pricing vs promotion | Discounts |
|---|---|
| ![Pricing vs promotion](docs/images/02_pricing_vs_promotion.png) | ![Discounts](docs/images/03_discounts.png) |

![Data quality](docs/images/04_data_quality.png)

The Power BI file is in [`powerbi/`](powerbi/retail_price_intelligence_dashboard.pbix) (PDF export alongside). Its input tables are in [`powerbi/data/`](powerbi/data).

## Method

The pipeline runs in this order: clean first, then analyse the cleaned view.

1. **Retailer standardization** (`sql/analysis/01_*`): maps 391 raw retailer names to 44 chains with `CASE`/`LIKE` rules. 78.6% of observations that have a retailer (226,037 of 287,611) map to a recognized chain; the rest are mostly independent stores. E.Leclerc alone appears under 38 spelling variants.
2. **Deduplication** (`02_*`): `ROW_NUMBER()` over product, retailer, date, price, currency and discount flag. 7,395 rows (2.57%) are flagged as duplicates. Impact check: 0.81% of product-chain averages changed, by 0.01% on average.
3. **Outlier detection** (`03_*`): flags prices at or above 5x, or at or below 0.2x, the median of the same product and currency. Only products with 5+ prices in one currency can be tested (35.5% of observations); 28 rows are flagged. Relative rules are used because currencies differ (e.g. 604,000 is a normal price in IRR).
4. **Price positioning** (`04_*`): France, EUR, regular (non-discounted) prices since 2025-01-01. Index = chain price / median price of the same product across the chains x 100, so 100 is the median of the chains compared. Chains need 200+ comparable products. Every product has the same weight.
5. **Discount analysis** (`05_*`): share of discounted prices by country, discount type mix, and depth by chain. Depth is computed only where the original price is recorded (about 70% of French discounts).
6. **Sensitivity check** (`06b_*`): repeats the ranking on products sold by many of the chains (see below).

Duplicates and outliers are **flagged, not deleted**: raw data stays intact and every analysis reads `view_price_observations_clean` (280,583 observations).

Design notes and the ER diagram are in [`docs/DESIGN.md`](docs/DESIGN.md); the Python pre-processing is in [`docs/CLEANING_LOG.md`](docs/CLEANING_LOG.md).

## Sensitivity check: does the ranking hold for everyday items?

The positioning index gives every product the same weight, so a rarely bought item counts as much as milk or eggs. A shopper cares more about the 20 to 30 items bought every week. The data has **no purchase frequency or sales figures**, so a true basket weighted by how often each item is bought cannot be built here.

As a rough proxy for everyday items, `sql/analysis/06b_staples_sensitivity.sql` keeps only the products sold by many of the 11 chains and repeats the ranking on them. This is a sensitivity check, not a basket price.

Price vs the 11-chain median (%, negative = cheaper):

| Chain | All comparable products (04) | Sold by 5+ chains (1,418 products) | Sold by 8+ chains (109 products) |
|---|---|---|---|
| E.Leclerc | -9.0 | -12.4 | -15.9 |
| Intermarché | 0.0 | -3.4 | -9.6 |
| Auchan | 0.0 | -0.8 | -4.9 |
| Système U | +0.5 | 0.0 | -2.7 |
| Match | 0.0 | 0.0 | -0.2 (30 products) |
| G20 | +4.7 | +3.9 | +2.0 |
| Carrefour | 0.0 | 0.0 | +2.3 |
| Monoprix | +9.9 | +11.0 | +8.8 |
| Casino Group | +9.2 | +15.1 | +23.0 (46 products) |
| Franprix | +19.4 | +22.7 | +23.4 |
| Spar | +25.0 | +30.9 | +32.0 |

What it shows:
- The two ends of the ranking do not change: E.Leclerc stays cheapest and Spar stays most expensive, and the gaps get wider on widely stocked products.
- The middle of the ranking is less stable. Intermarché moves clearly below the median, and Casino moves from about +9% to about +23%.
- The subsets are small (109 products at the strictest cut, and 30 to 46 for Match and Casino), so treat the middle of the ranking with care.

Run `python python/run_all.py --db retail.db` to reproduce the tables (`06b_staples_sensitivity_1.csv` and `_2.csv` with `--export-dir`). The same result is exported to `powerbi/data/staples_sensitivity.csv`.

## Limitations

The main points are below; the full list is in [LIMITATIONS.md](LIMITATIONS.md).

- Prices are **crowd-sourced observations**, not sales, margin or inventory data. They describe shelf prices that contributors recorded, not what customers bought.
- The data is **not a random sample**, and nothing was weighted or projected. "Median" always means the median of the chains compared, not the French market.
- Coverage is uneven across chains and products, so chain indices rest on different numbers of comparable products (Spar 348, Franprix 1,380, E.Leclerc 4,276).
- The positioning index weights every product equally. It is not a shopping-basket price; the sensitivity check above is only a rough proxy.
- Median ties at 100 are a method artifact; the dashboard uses the average index where chains need to be separated.
- "Share of prices discounted" counts observations flagged as discounted. It is not promotion intensity, and cross-country gaps are partly recording behaviour.
- Currencies are never mixed or converted; all price comparisons are within one currency.
- Observations are crowd-sourced, not a random sample, and are not weighted by store count or sales, so results describe this dataset rather than the whole French market.

## Reproduce

The four raw CSVs (about 288K price rows) are too large to store here, so `*.csv` and `*.db` are git-ignored. `sample_data/` holds a 2,000-row sample showing the structure.

```bash
pip install -r python/requirements.txt

# 1. build the SQLite database from the four CSVs (products, retailers, price_observations, product_categories)
python python/build_database.py --data-dir <folder with the 4 CSVs> --db retail.db

# 2. run the cleaning and analysis SQL in order (01 -> 06b)
python python/run_all.py --db retail.db

# 3. export the tables used by Power BI
python python/export_powerbi.py --db retail.db --out powerbi/data
```

Open `powerbi/retail_price_intelligence_dashboard.pbix` in Power BI Desktop; if prompted, point the data sources at `powerbi/data/`.

## Data source and licence

Price data comes from [Open Prices](https://prices.openfoodfacts.org/), part of Open Food Facts, and is available under the [Open Database Licence (ODbL)](https://opendatacommons.org/licenses/odbl/1-0/). Contains information from Open Food Facts contributors. This repository's derived tables and code follow the same attribution requirement.

## Author

Qi Chang, M.Eng. System Design Engineering, University of Waterloo. [www.linkedin.com/in/qi-chang-kelsey]
