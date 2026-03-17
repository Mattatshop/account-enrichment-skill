-- Step 2: Fuzzy match for companies not found in exact match
-- Substitute {LIKE_CONDITIONS} with normalized LIKE patterns
-- Batch at 50 companies per query
--
-- Example {LIKE_CONDITIONS}:
--   LOWER(name) LIKE 'build-a-bear%' OR LOWER(name) LIKE 'build a bear%'
--
-- For names with apostrophes, use REGEXP_CONTAINS instead of LIKE:
--   REGEXP_CONTAINS(name, r"(?i)Kohl.s")
--   REGEXP_CONTAINS(name, r"(?i)Lowe.s")
--   REGEXP_CONTAINS(name, r"(?i)David.s Bridal")
--
-- NEVER use SELECT * — primary_contact_email has a privacy policy tag

SELECT
  name,
  account_owner,
  account_type,
  record_type,
  territory_segment,
  territory_region,
  territory_name,
  service_model
FROM `shopify-dw.sales.sales_accounts_v1`
WHERE ({LIKE_CONDITIONS})
ORDER BY name
