-- ============================================================
-- Analysis 01: Retailer name standardization (chain + banner)
--
-- Problem: the same retail chain appears under many spellings and
-- sometimes with the store location in the name, e.g.
--   "E.Leclerc", "E. Leclerc", "Centre Commercial E.Leclerc",
--   "E.Leclerc Levallois", "Carrefour Villeurbanne".
-- Exact-match retailer names therefore split one chain into many.
--
-- Approach (pure SQL):
--   1. Build a normalized text key from retailer_name + retailer_brand
--      (lower-case, accents folded, punctuation removed).
--   2. Map the key to a parent chain and a banner (store format)
--      with ordered CASE rules (first match wins).
--   3. Store the result in retailer_chains, one row per retailer_id.
--      Retailers that match no rule keep mapped = 0 and are
--      never forced into a chain.
-- Limitation: the rules are name-based. The same brand name can belong
-- to different companies in different countries (e.g. Netto, Spar, Match),
-- so "chain" here means brand-level grouping, not legal ownership.
-- Run after sql/schema.sql and the data load. Safe to re-run.
-- ============================================================

DROP VIEW  IF EXISTS view_retailer_name_key;
DROP TABLE IF EXISTS retailer_chains;

-- Step 1: normalized key (accents folded, punctuation -> space, padded with spaces)
CREATE VIEW view_retailer_name_key AS
SELECT
    retailer_id,
    retailer_name,
    retailer_brand,
    ' ' || REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
          REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
          REPLACE(REPLACE(
        LOWER(COALESCE(retailer_name, '') || ' ' || COALESCE(retailer_brand, '')),
        'é','e'),'è','e'),'ê','e'),'ë','e'),'à','a'),'â','a'),'ä','a'),
        'î','i'),'ï','i'),'ô','o'),'ö','o'),'ù','u'),'û','u'),'ü','u'),
        'ç','c'),'ø','o')
    || ' ' AS name_key
FROM retailers;

-- Step 2 + 3: ordered rules -> parent chain and banner
CREATE TABLE retailer_chains AS
WITH cleaned AS (
    SELECT
        retailer_id, retailer_name, retailer_brand,
        REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(name_key, '.', ' '), '''', ' '), '-', ' '), ',', ' '), '  ', ' ') AS k
    FROM view_retailer_name_key
),
chain_rules AS (
    SELECT
        retailer_id, retailer_name, retailer_brand, k,
        CASE
            -- 'Leclerc' is also a common street name (e.g. Rue Général Leclerc)
            WHEN k LIKE '% leclerc %' AND k NOT LIKE '% rue %'          THEN 'E.Leclerc'
            WHEN k LIKE '% auchan %'                                    THEN 'Auchan'
            WHEN k LIKE '% carrefour %'                                 THEN 'Carrefour'
            WHEN k LIKE '% intermarche %'                               THEN 'Intermarché'
            WHEN k LIKE '% super u %' OR k LIKE '% u express %'
              OR k LIKE '% hyper u %' OR k LIKE '% utile %'             THEN 'Système U'
            WHEN k LIKE '% monoprix %' OR k LIKE '% monop %'            THEN 'Monoprix'
            WHEN k LIKE '% franprix %'                                  THEN 'Franprix'
            WHEN k LIKE '% casino %' OR k LIKE '% geant %'
              OR k LIKE '% vival %'                                     THEN 'Casino Group'
            WHEN k LIKE '% spar %'                                      THEN 'Spar'
            WHEN k LIKE '% lidl %'                                      THEN 'Lidl'
            WHEN k LIKE '% aldi %'                                      THEN 'Aldi'
            WHEN k LIKE '% netto %'                                     THEN 'Netto'
            WHEN k LIKE '% kaufland %'                                  THEN 'Kaufland'
            WHEN k LIKE '% edeka %'                                     THEN 'EDEKA'
            WHEN k LIKE '% rewe %'                                      THEN 'REWE'
            WHEN k LIKE '% delhaize %'                                  THEN 'Delhaize'
            WHEN k LIKE '% biocoop %'                                   THEN 'Biocoop'
            WHEN k LIKE '% naturalia %'                                 THEN 'Naturalia'
            WHEN k LIKE '% bio c bon %'                                 THEN 'Bio c'' Bon'
            WHEN k LIKE '% match %'                                     THEN 'Match'
            WHEN k LIKE '% cora %'                                      THEN 'Cora'
            WHEN k LIKE '% leader price %'                              THEN 'Leader Price'
            WHEN k LIKE '% picard %'                                    THEN 'Picard'
            WHEN k LIKE '% grand frais %'                               THEN 'Grand Frais'
            WHEN k LIKE '% g20 %'                                       THEN 'G20'
            WHEN k LIKE '% costco %'                                    THEN 'Costco'
            WHEN k LIKE '% walmart %'                                   THEN 'Walmart'
            WHEN k LIKE '% safeway %'                                   THEN 'Safeway'
            WHEN k LIKE '% whole foods %'                               THEN 'Whole Foods Market'
            WHEN k LIKE '% trader joe s %'                              THEN 'Trader Joe''s'
            WHEN k LIKE '% sprouts %'                                   THEN 'Sprouts Farmers Market'
            WHEN k LIKE '% smart & final %'                             THEN 'Smart & Final'
            WHEN k LIKE '% kiwi %'                                      THEN 'Kiwi'
            WHEN k LIKE '% rema 1000 %'                                 THEN 'Rema 1000'
            WHEN k LIKE '% bunnpris %'                                  THEN 'Bunnpris'
            WHEN k LIKE '% willys %'                                    THEN 'Willys'
            WHEN k LIKE '% la vie claire %'                             THEN 'La Vie Claire'
            WHEN k LIKE '% satoriz %'                                   THEN 'Satoriz'
            WHEN k LIKE '% city gross %'                                THEN 'City Gross'
            WHEN k LIKE '% grocery outlet %'                            THEN 'Grocery Outlet'
            WHEN k LIKE '% target %'                                    THEN 'Target'
            WHEN k LIKE '% migros %'                                    THEN 'Migros'
            WHEN k LIKE '% circle k %'                                  THEN 'Circle K'
            WHEN k LIKE '% 99 ranch market %'                           THEN '99 Ranch Market'
            ELSE NULL
        END AS chain
    FROM cleaned
)
SELECT
    retailer_id,
    retailer_name,
    COALESCE(chain, retailer_name)               AS chain,
    CASE
        WHEN chain = 'E.Leclerc'   AND k LIKE '% drive %'          THEN 'E.Leclerc Drive'
        WHEN chain = 'E.Leclerc'   AND k LIKE '% express %'        THEN 'E.Leclerc Express'
        WHEN chain = 'E.Leclerc'                                   THEN 'E.Leclerc'
        WHEN chain = 'Auchan'      AND k LIKE '% supermarche %'    THEN 'Auchan Supermarché'
        WHEN chain = 'Auchan'      AND k LIKE '% city %'           THEN 'Auchan City'
        WHEN chain = 'Auchan'                                      THEN 'Auchan'
        WHEN chain = 'Carrefour'   AND k LIKE '% market %'         THEN 'Carrefour Market'
        WHEN chain = 'Carrefour'   AND k LIKE '% city %'           THEN 'Carrefour City'
        WHEN chain = 'Carrefour'   AND k LIKE '% express %'        THEN 'Carrefour Express'
        WHEN chain = 'Carrefour'   AND k LIKE '% contact %'        THEN 'Carrefour Contact'
        WHEN chain = 'Carrefour'                                   THEN 'Carrefour'
        WHEN chain = 'Intermarché' AND k LIKE '% hyper %'          THEN 'Intermarché Hyper'
        WHEN chain = 'Intermarché' AND k LIKE '% super %'          THEN 'Intermarché Super'
        WHEN chain = 'Intermarché' AND k LIKE '% express %'        THEN 'Intermarché Express'
        WHEN chain = 'Intermarché' AND k LIKE '% contact %'        THEN 'Intermarché Contact'
        WHEN chain = 'Intermarché'                                 THEN 'Intermarché'
        WHEN chain = 'Système U'   AND k LIKE '% u express %'      THEN 'U Express'
        WHEN chain = 'Système U'   AND k LIKE '% hyper u %'        THEN 'Hyper U'
        WHEN chain = 'Système U'   AND k LIKE '% utile %'          THEN 'Utile'
        WHEN chain = 'Système U'                                   THEN 'Super U'
        WHEN chain IS NOT NULL                                     THEN chain
        ELSE retailer_name
    END                                           AS banner,
    CASE WHEN chain IS NULL THEN 0 ELSE 1 END     AS mapped
FROM chain_rules;

CREATE UNIQUE INDEX idx_retailer_chains_id ON retailer_chains (retailer_id);
CREATE INDEX idx_retailer_chains_chain      ON retailer_chains (chain);
