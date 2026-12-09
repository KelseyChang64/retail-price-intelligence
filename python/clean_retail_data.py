#!/usr/bin/env python3
"""
Prepare the global retail product price snapshot for SQLite.

Outputs:
  products.csv
  retailers.csv
  price_observations.csv
  product_categories.csv
  CLEANING_LOG.md
  cleaning_summary.json

No country/currency filtering is performed. Price observations are not deduplicated.
The original source CSV is read only and never overwritten.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from typing import Any

import pandas as pd


PRODUCT_FIELDS = [
    "product_name", "quantity", "product_quantity", "product_quantity_unit",
    "brands", "brands_tags", "categories_tags", "labels_tags",
    "nutriscore_grade", "environmental_score_grade", "nova_group", "product_url",
]
CATEGORY_SOURCE = "categories_tags"
RETAILER_KEY_FIELDS = ["retailer_name", "city", "country_code", "retailer_type"]

PRICE_FIELDS = [
    "source_price_id", "id", "product_code", "retailer_id",
    "price", "currency", "observed_date", "price_is_discounted",
    "price_without_discount", "discount_type", "price_per",
    "source", "record_type", "product_source",
    "location_type", "source_created_at", "source_updated_at",
    "source_url", "source_license", "first_seen_at", "last_seen_at",
    "content_hash", "change_type",
]


def clean_text(value: Any) -> str:
    """Trim surrounding whitespace while preserving the source's textual content."""
    if pd.isna(value):
        return ""
    return str(value).strip()


def completeness_score(row: pd.Series) -> int:
    """Count populated product metadata fields; empty JSON arrays count as missing."""
    score = 0
    json_array_fields = {"brands_tags", "categories_tags", "labels_tags"}
    for col in PRODUCT_FIELDS:
        value = clean_text(row.get(col, ""))
        if value == "":
            continue
        if col in json_array_fields:
            parsed, valid = parse_json_array(value)
            if valid and not parsed:
                continue
        score += 1
    return score


def parse_json_array(value: Any) -> tuple[list[str], bool]:
    """Parse JSON array strings; return unique non-empty strings and parse status."""
    raw = clean_text(value)
    if raw == "":
        return [], True
    try:
        parsed = json.loads(raw)
    except (json.JSONDecodeError, TypeError):
        return [], False
    if not isinstance(parsed, list):
        return [], False
    values = []
    seen = set()
    for item in parsed:
        if item is None:
            continue
        tag = str(item).strip()
        if tag and tag not in seen:
            seen.add(tag)
            values.append(tag)
    return values, True


def make_retailer_id(key: tuple[str, ...]) -> str:
    """Stable ID derived from the complete retailer identity key."""
    raw = "\x1f".join(key).encode("utf-8")
    return "R_" + hashlib.sha256(raw).hexdigest()[:16]


def main() -> None:
    parser = argparse.ArgumentParser(description="Clean and split global retail price CSV.")
    parser.add_argument("--input", required=True, help="Path to original retail-product-prices.csv")
    parser.add_argument("--output-dir", default="cleaned_global_data", help="Output directory")
    args = parser.parse_args()

    input_path = Path(args.input)
    output_dir = Path(args.output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    if not input_path.exists():
        raise FileNotFoundError(f"Input CSV not found: {input_path}")

    # Read every source column as text so identifiers, leading zeroes, and source values survive.
    df = pd.read_csv(
        input_path,
        dtype=str,
        keep_default_na=False,
        encoding="utf-8-sig",
        low_memory=False,
    )
    raw_rows = len(df)
    raw_columns = list(df.columns)

    required = {
        "id", "source_price_id", "product_code", "price", "currency",
        "observed_date", "retailer_name", "city", "country_code", "retailer_type",
        CATEGORY_SOURCE,
    }
    missing_required_columns = sorted(required - set(df.columns))
    if missing_required_columns:
        raise ValueError(f"Missing required source columns: {missing_required_columns}")

    # Trim surrounding whitespace in text values. Empty strings remain empty strings.
    for col in df.columns:
        df[col] = df[col].map(clean_text)

    # -------------------------
    # Products: one record per non-empty product_code.
    # Select the row with most populated product attributes. Tie-break by latest
    # observed_date, then smallest numeric source_price_id (lexical fallback).
    # -------------------------
    product_source_rows = df[df["product_code"] != ""].copy()
    product_source_rows["_completeness"] = product_source_rows.apply(completeness_score, axis=1)
    product_source_rows["_observed_sort"] = pd.to_datetime(
        product_source_rows["observed_date"], errors="coerce", utc=True
    )
    product_source_rows["_source_price_id_num"] = pd.to_numeric(
        product_source_rows["source_price_id"], errors="coerce"
    )
    product_source_rows = product_source_rows.sort_values(
        by=["product_code", "_completeness", "_observed_sort", "_source_price_id_num", "source_price_id"],
        ascending=[True, False, False, True, True],
        na_position="last",
        kind="mergesort",
    )
    products = product_source_rows.drop_duplicates(subset=["product_code"], keep="first").copy()
    products = products[["product_code"] + PRODUCT_FIELDS].sort_values("product_code", kind="mergesort")
    products_rows = len(products)

    # -------------------------
    # Retailers: exact identity key selected by user.
    # Missing retailer_name means no dimension row and NULL-like blank FK in fact table.
    # Other missing key components remain empty strings in the identity tuple.
    # -------------------------
    retailer_source = df[df["retailer_name"] != ""].copy()
    retailer_source["_retailer_key"] = list(zip(
        retailer_source["retailer_name"],
        retailer_source["city"],
        retailer_source["country_code"],
        retailer_source["retailer_type"],
    ))
    retailer_keys = sorted(set(retailer_source["_retailer_key"].tolist()))
    key_to_id = {key: make_retailer_id(key) for key in retailer_keys}

    # Guard against even theoretical hash-prefix collisions.
    if len(set(key_to_id.values())) != len(key_to_id):
        raise RuntimeError("Retailer ID hash collision detected; increase hash length.")

    retailer_source["retailer_id"] = retailer_source["_retailer_key"].map(key_to_id)
    retailer_meta_fields = ["retailer_name", "retailer_brand", "retailer_type", "location_type", "city", "country", "country_code"]
    retailer_source["_retailer_completeness"] = retailer_source[retailer_meta_fields].apply(
        lambda row: sum(1 for value in row if clean_text(value) != ""), axis=1
    )
    retailer_source = retailer_source.sort_values(
        by=["retailer_id", "_retailer_completeness", "source_price_id"],
        ascending=[True, False, True],
        kind="mergesort",
    )
    retailers = retailer_source.drop_duplicates(subset=["retailer_id"], keep="first")
    retailers = retailers[["retailer_id"] + retailer_meta_fields].sort_values("retailer_id", kind="mergesort")
    retailers_rows = len(retailers)

    # -------------------------
    # Price observations: retain every input row, including candidate duplicates.
    # Keep source IDs and provenance. Missing dimension links remain blank.
    # -------------------------
    observations = df.copy()
    observations["retailer_id"] = [
        key_to_id.get((row["retailer_name"], row["city"], row["country_code"], row["retailer_type"]), "")
        if row["retailer_name"] != "" else ""
        for row in observations[["retailer_name", "city", "country_code", "retailer_type"]].to_dict("records")
    ]
    for col in PRICE_FIELDS:
        if col not in observations.columns:
            observations[col] = ""
    observations = observations[PRICE_FIELDS].copy()
    observations_rows = len(observations)

    # -------------------------
    # Product categories: explode categories_tags JSON arrays.
    # Keep one link per product_code/category_tag. Invalid JSON is counted and logged.
    # -------------------------
    category_pairs = set()
    invalid_category_json_rows = 0
    empty_category_array_rows = 0
    for row in df.loc[df["product_code"] != "", ["product_code", CATEGORY_SOURCE]].itertuples(index=False, name=None):
        product_code, raw_tags = row
        tags, valid = parse_json_array(raw_tags)
        if not valid:
            invalid_category_json_rows += 1
            continue
        if not tags:
            empty_category_array_rows += 1
        for tag in tags:
            category_pairs.add((product_code, tag))

    product_categories = pd.DataFrame(
        sorted(category_pairs), columns=["product_code", "category_tag"]
    )
    categories_rows = len(product_categories)

    # Diagnostics: candidate duplicate signature is descriptive only; no rows removed.
    duplicate_signature = [
        "product_code", "retailer_name", "city", "country_code",
        "observed_date", "price", "price_is_discounted",
    ]
    candidate_duplicate_rows = 0
    if all(col in df.columns for col in duplicate_signature):
        candidate_duplicate_rows = int(df.duplicated(subset=duplicate_signature, keep="first").sum())

    # Basic quality diagnostics.
    def blank_count(column: str) -> int:
        return int((df[column] == "").sum()) if column in df.columns else 0

    price_numeric = pd.to_numeric(df["price"], errors="coerce")
    price_invalid_rows = int(price_numeric.isna().sum())
    price_nonpositive_rows = int((price_numeric.notna() & (price_numeric <= 0)).sum())
    observed_dates = pd.to_datetime(df["observed_date"], errors="coerce", utc=True)
    invalid_date_rows = int(observed_dates.isna().sum())

    # Save CSVs using UTF-8 BOM for convenient Excel compatibility.
    products.to_csv(output_dir / "products.csv", index=False, encoding="utf-8-sig")
    retailers.to_csv(output_dir / "retailers.csv", index=False, encoding="utf-8-sig")
    observations.to_csv(output_dir / "price_observations.csv", index=False, encoding="utf-8-sig")
    product_categories.to_csv(output_dir / "product_categories.csv", index=False, encoding="utf-8-sig")

    # Relational checks performed by the script.
    product_codes = set(products["product_code"])
    retailer_ids = set(retailers["retailer_id"])
    observation_product_codes = set(observations.loc[observations["product_code"] != "", "product_code"])
    observation_retailer_ids = set(observations.loc[observations["retailer_id"] != "", "retailer_id"])
    category_product_codes = set(product_categories["product_code"]) if categories_rows else set()

    summary = {
        "source_file": str(input_path),
        "raw_rows": raw_rows,
        "raw_columns": len(raw_columns),
        "raw_column_names": raw_columns,
        "products_rows": products_rows,
        "unique_nonblank_product_codes": len(product_codes),
        "retailers_rows": retailers_rows,
        "price_observations_rows": observations_rows,
        "product_categories_rows": categories_rows,
        "rows_without_product_code": blank_count("product_code"),
        "rows_without_retailer_name": blank_count("retailer_name"),
        "rows_without_price": blank_count("price"),
        "rows_with_invalid_numeric_price": price_invalid_rows,
        "rows_with_nonpositive_price": price_nonpositive_rows,
        "rows_with_invalid_observed_date": invalid_date_rows,
        "candidate_duplicate_rows_not_removed": candidate_duplicate_rows,
        "invalid_categories_json_rows": invalid_category_json_rows,
        "empty_categories_array_rows": empty_category_array_rows,
        "observation_product_codes_not_in_products": len(observation_product_codes - product_codes),
        "observation_retailer_ids_not_in_retailers": len(observation_retailer_ids - retailer_ids),
        "category_product_codes_not_in_products": len(category_product_codes - product_codes),
        "products_missing_product_name": int((products["product_name"] == "").sum()),
        "products_missing_brands": int((products["brands"] == "").sum()),
        "products_without_category_links": len(product_codes - category_product_codes),
        "retailers_missing_city": int((retailers["city"] == "").sum()),
        "retailers_missing_country_code": int((retailers["country_code"] == "").sum()),
        "retailers_missing_retailer_type": int((retailers["retailer_type"] == "").sum()),
        "distinct_countries": int(df.loc[df["country_code"] != "", "country_code"].nunique()),
        "distinct_currencies": int(df.loc[df["currency"] != "", "currency"].nunique()),
        "price_min": float(price_numeric.min()) if price_numeric.notna().any() else None,
        "price_max": float(price_numeric.max()) if price_numeric.notna().any() else None,
        "observed_date_min": str(observed_dates.min()) if observed_dates.notna().any() else None,
        "observed_date_max": str(observed_dates.max()) if observed_dates.notna().any() else None,
        "product_completeness_fields": PRODUCT_FIELDS,
        "retailer_identity_fields": RETAILER_KEY_FIELDS,
        "price_observations_deduplicated": False,
        "country_filter_applied": False,
        "currency_conversion_applied": False,
    }
    (output_dir / "cleaning_summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8"
    )

    log = f"""# Python Cleaning Log — Global Retail Product Prices

## Source and scope
- Source file: `{input_path.name}`
- Input rows: **{raw_rows:,}**
- Input columns: **{len(raw_columns)}**
- Country filter: none; all countries retained.
- Currency filter/conversion: none; all currencies and original price values retained.

## Transformations performed
1. Read the source CSV as text (`dtype=str`) to protect identifiers and source formatting.
2. Trimmed leading/trailing whitespace from text values. Empty values remain empty.
3. Built `products.csv`: one row per non-empty `product_code`. Selected the source row with the highest count of populated product metadata fields: {", ".join(PRODUCT_FIELDS)}. Ties are resolved by latest parseable `observed_date`, then smallest numeric `source_price_id`, with a stable lexical fallback.
4. Built `retailers.csv`: one row per exact identity tuple `retailer_name + city + country_code + retailer_type`. Missing components other than retailer_name remain blank in the key. Missing retailer_name records do not create a retailer dimension row.
5. Generated deterministic internal retailer IDs (`R_` + truncated SHA-256 of the four-part identity key). These are project-generated keys, not source-system IDs.
6. Built `price_observations.csv`: retained all **{observations_rows:,}** source rows, including candidate duplicates. Kept source IDs, product code, price, currency, observation date, discount fields, and provenance fields. `retailer_id` is blank when retailer_name is missing.
7. Built `product_categories.csv`: parsed `categories_tags` JSON arrays and expanded them to unique `(product_code, category_tag)` pairs.
8. Wrote CSV outputs with UTF-8 BOM for easier opening in spreadsheet software.

## Output row counts
| Output | Rows |
|---|---:|
| products.csv | {products_rows:,} |
| retailers.csv | {retailers_rows:,} |
| price_observations.csv | {observations_rows:,} |
| product_categories.csv | {categories_rows:,} |

## Data-quality findings
- Rows without product_code: {blank_count("product_code"):,}
- Rows without retailer_name: {blank_count("retailer_name"):,}
- Rows without price: {blank_count("price"):,}
- Non-numeric/missing price values: {price_invalid_rows:,}
- Non-positive numeric prices: {price_nonpositive_rows:,}
- Invalid observed_date values: {invalid_date_rows:,}
- Candidate duplicate rows identified by product + retailer + city + country + date + price + discount flag: {candidate_duplicate_rows:,}; **none were removed**.
- Invalid `categories_tags` JSON rows: {invalid_category_json_rows:,}
- Rows with empty category arrays: {empty_category_array_rows:,}
- Price observations with non-empty product_code not linked to Products: {len(observation_product_codes - product_codes):,}
- Price observations with non-empty retailer_id not linked to Retailers: {len(observation_retailer_ids - retailer_ids):,}
- Category links whose product_code is not in Products: {len(category_product_codes - product_codes):,}
- Products missing product_name: {int((products["product_name"] == "").sum()):,}
- Products missing brands: {int((products["brands"] == "").sum()):,}
- Products with no category links: {len(product_codes - category_product_codes):,}
- Retailers missing city: {int((retailers["city"] == "").sum()):,}
- Retailers missing country_code: {int((retailers["country_code"] == "").sum()):,}
- Retailers missing retailer_type: {int((retailers["retailer_type"] == "").sum()):,}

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
"""
    (output_dir / "CLEANING_LOG.md").write_text(log, encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
