# Python Cleaning Log — Global Retail Product Prices

## Source and scope
- Source file: `retail-product-prices.csv`
- Input rows: **288,006**
- Input columns: **40**
- Country filter: none; all countries retained.
- Currency filter/conversion: none; all currencies and original price values retained.

## Transformations performed
1. Read the source CSV as text (`dtype=str`) to protect identifiers and source formatting.
2. Trimmed leading/trailing whitespace from text values. Empty values remain empty.
3. Built `products.csv`: one row per non-empty `product_code`. Selected the source row with the highest count of populated product metadata fields: product_name, quantity, product_quantity, product_quantity_unit, brands, brands_tags, categories_tags, labels_tags, nutriscore_grade, environmental_score_grade, nova_group, product_url. Ties are resolved by latest parseable `observed_date`, then smallest numeric `source_price_id`, with a stable lexical fallback.
4. Built `retailers.csv`: one row per exact identity tuple `retailer_name + city + country_code + retailer_type`. Missing components other than retailer_name remain blank in the key. Missing retailer_name records do not create a retailer dimension row.
5. Generated deterministic internal retailer IDs (`R_` + truncated SHA-256 of the four-part identity key). These are project-generated keys, not source-system IDs.
6. Built `price_observations.csv`: retained all **288,006** source rows, including candidate duplicates. Kept source IDs, product code, price, currency, observation date, discount fields, and provenance fields. `retailer_id` is blank when retailer_name is missing.
7. Built `product_categories.csv`: parsed `categories_tags` JSON arrays and expanded them to unique `(product_code, category_tag)` pairs.
8. Wrote CSV outputs with UTF-8 BOM for easier opening in spreadsheet software.

## Output row counts
| Output | Rows |
|---|---:|
| products.csv | 135,238 |
| retailers.csv | 5,608 |
| price_observations.csv | 288,006 |
| product_categories.csv | 658,140 |

## Data-quality findings
- Rows without product_code: 0
- Rows without retailer_name: 395
- Rows without price: 0
- Non-numeric/missing price values: 0
- Non-positive numeric prices: 0
- Invalid observed_date values: 0
- Candidate duplicate rows identified by product + retailer + city + country + date + price + discount flag: 7,404; **none were removed**.
- Invalid `categories_tags` JSON rows: 0
- Rows with empty category arrays: 52,237
- Price observations with non-empty product_code not linked to Products: 0
- Price observations with non-empty retailer_id not linked to Retailers: 0
- Category links whose product_code is not in Products: 0
- Products missing product_name: 23,346
- Products missing brands: 28,606
- Products with no category links: 39,093
- Retailers missing city: 139
- Retailers missing country_code: 88
- Retailers missing retailer_type: 5

## Important limitations and cautions
- Product completeness means the number of populated product metadata fields, not factual correctness.
- Product selection is a representative-row choice, not a merge of all product metadata versions.
- Retailer identity is exact-match only. Spelling variants, abbreviations, or different punctuation may create separate retailer IDs.
- If city/country/type is missing, distinct real-world stores can potentially be grouped together when the other key fields match.
- Missing retailer names remain unlinked rather than being assigned a fictional "Unknown" retailer.
- Candidate duplicate price observations are retained by design. SQL should investigate them before any deletion decision.
- Price values remain in their original currencies; do not aggregate unlike currencies as if they were equivalent.
- The source is observed-price data, not point-of-sale transactions; it does not support sales volume, revenue, inventory, margin, or market-share claims.
- SQLite should store `product_code` as TEXT. Preserve source values and do not strip leading zeroes.
- Blank CSV fields may need explicit NULL handling during SQLite import; verify import behavior.

## Files
- `products.csv`
- `retailers.csv`
- `price_observations.csv`
- `product_categories.csv`
- `cleaning_summary.json`
