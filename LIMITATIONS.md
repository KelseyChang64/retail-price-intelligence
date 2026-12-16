# Limitations

What this project can and cannot say. The short version: it compares shelf prices recorded by contributors across 11 French chains. It does not describe the whole French market, what customers buy, or what retailers earn.

## What the data is

- **Source:** [Open Prices](https://prices.openfoodfacts.org/) (Open Food Facts), where contributors record the price they see on a shelf or receipt.
- **Not a random sample.** Contributors choose which shops and products to record. No sampling design was used, and no weighting, projection or extrapolation was applied.
- **Not sales data.** There are no transactions, volumes, revenue, margin, inventory or market-share figures, and nothing here supports such claims.

## How to read the main results

- **"Median" means the median of the chains compared.** In the price index, 100 is the median price of a product across the chains that sell it in this dataset (at least 3 chains per product). "9% below the median" for E.Leclerc therefore means 9% below the 11-chain median, not 9% below the French market. (Some table and column names, such as `pct_vs_market`, are kept from the first version so the Power BI file keeps working.)
- **Only 11 chains are ranked.** A chain needs 200+ comparable products. Smaller chains and independent stores are not ranked.
- **Coverage is uneven.** Chain results rest on different numbers of comparable products (E.Leclerc 4,276, Franprix 1,380, Spar 348). Chains with fewer products are less certain, and chains that mostly record different products are compared on different items.
- **Every product has the same weight.** The index is not a shopping-basket price. A rarely bought item counts as much as a staple. There is no purchase-frequency or sales information in the data to weight by.
- **The staples check is only a proxy.** `sql/analysis/06b_staples_sensitivity.sql` keeps products that are sold by many chains (8+ of 11 gives 109 products) as a stand-in for everyday items. Being sold by many chains is not the same as being bought often. The subsets are small, and the middle of the ranking moves between subsets.
- **Median ties.** Several chains tie at an index of exactly 100. The dashboard uses the mean index and the share of products below the median to separate them.

## Scope choices

- **Regular prices only.** The positioning index uses non-discounted prices.
- **France, EUR, since 2025-01-01.** Older observations are excluded to avoid comparing prices years apart. Prices are averaged per product and chain.
- **One currency at a time.** No currency conversion; every comparison stays inside one currency.
- **Chain mapping uses rules.** 391 raw retailer names are mapped to 44 chains with ordered `CASE`/`LIKE` rules. 78.6% of observations that have a retailer map to a chain, and the rest are mostly independent stores. Rules can miss unusual spellings.

## Discounts

- "Share of prices discounted" counts observations flagged as discounted. It is **not promotion intensity** and not a measure of how often a chain runs promotions.
- The France vs US gap (2.4% vs 37.0%) is partly **recording behaviour**: about 66% of US discounts are loyalty-program prices, and one chain (Safeway) is about half of US observations.
- Discount depth is calculated only where the original price is recorded (about 70% of French discounts). Chains with few valid depths are marked unreliable.

## Cleaning

- Duplicates (7,395 rows, 2.57%) and outliers (28 rows) are **flagged, not deleted**. Analyses read `view_price_observations_clean` (280,583 observations).
- Outliers are found with a relative rule (5x or 1/5 of the same product's median in one currency). Only products with 5+ prices in one currency can be tested (35.5% of observations), so prices that cannot be tested are not checked.
- The effect of cleaning was measured: deduplication changed 0.81% of product-chain averages, by 0.01% on average.

## What would improve it

- Purchase-frequency or sales-weighted data (for example from a retailer or a household panel) to build a real weekly-basket comparison.
- A larger and more even set of observations per chain, ideally with matched products across all chains.
- Unit prices (price per kg or litre), which are not reliably available in this dataset.
