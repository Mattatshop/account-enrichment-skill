-- Step 3: Check for Shopify partners among unmatched companies
-- Substitute {CONDITIONS} with LOWER(name) LIKE patterns
-- Batch at 50 companies per query
--
-- Partner account_type values:
--   Agency, Investor, Reseller, System Integrator, Technology Partner
--
-- Example {CONDITIONS}:
--   LOWER(name) LIKE 'chameleon collective%' OR LOWER(name) LIKE 'clarkston%'
--
-- NEVER use SELECT * — primary_contact_email has a privacy policy tag

SELECT
  name,
  account_owner,
  account_type,
  record_type
FROM `shopify-dw.sales.sales_accounts_v1`
WHERE record_type = 'Partner'
  AND ({CONDITIONS})
ORDER BY name
