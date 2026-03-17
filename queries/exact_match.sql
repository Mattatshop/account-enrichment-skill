-- Step 1: Exact match against sales_accounts_v1
-- Substitute {CONDITIONS} with batched LOWER(name) = 'company' clauses
-- Batch at 50 companies per query
--
-- Example {CONDITIONS}:
--   LOWER(name) = 'signet jewelers' OR LOWER(name) = 'dollar tree' OR LOWER(name) = 'best buy'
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
WHERE ({CONDITIONS})
ORDER BY name
