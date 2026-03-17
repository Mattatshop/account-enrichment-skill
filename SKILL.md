---
name: account-enrichment
description: >
  Enrich a list of company names with Shopify SFDC data: AE owner,
  segment, territory, region, account type. Handles name normalization,
  fuzzy matching, partner detection, and heuristic classification for
  non-SFDC companies. Use when someone shares a registrant list, attendee
  list, or any company list that needs AE/territory enrichment.
  Triggers on: enrich, registrant, attendee, AE assignment, territory lookup,
  account lookup, who owns, match to SFDC, event list, WIRLS, NRF, Shoptalk.
---

# Account Enrichment

## When to Use
- Event registrant lists (WIRLS, NRF, Shoptalk, etc.)
- ABM target lists needing AE assignment
- Any company list that needs SFDC enrichment
- Genesis or anyone asks "who owns these accounts"

## Input Formats
1. **Google Sheet URL** — specify which column has company names (default: A) and optional Title column
2. **Inline list** — company names pasted into chat
3. **CSV file path** — local file

## Output Columns
| Column | Description |
|--------|-------------|
| AE (Owner) | Named sales rep from SFDC. "Unassigned" if Dev Admin. "—" if not in SFDC. |
| Type | Customer / Prospect / Churned / Agency / Investor |
| Segment | Global Account / Enterprise / Large / Mid-Mkt / SMB / Partner / or category label |
| Region | AMER / EMEA / APAC |
| Territory | Full territory code (e.g. AMER_Enterprise_All_Lifestyle_A_All_06) |

## Pipeline — Execute Steps 1-5 In Order

### Step 1: Exact Match
Query `sales_accounts_v1` with exact `LOWER(name)` matching.

```sql
-- Template: queries/exact_match.sql
-- Substitute {CONDITIONS} with batched LOWER(name) = 'company' clauses
SELECT name, account_owner, account_type, record_type,
       territory_segment, territory_region, territory_name, service_model
FROM `shopify-dw.sales.sales_accounts_v1`
WHERE ({CONDITIONS})
ORDER BY name
```

**Batching:** 50 companies per query. Build conditions as:
```sql
LOWER(name) = 'signet jewelers' OR LOWER(name) = 'dollar tree' OR ...
```

**Scoring** — when multiple rows match the same company, pick the best:
- account_owner is a real person (not Dev Admin/Unassigned/Integration User): +100
- account_type = 'Customer': +50
- account_type = 'Prospect': +30
- account_type = 'Churned': +5 (deprioritize churned accounts)
- territory_region = 'AMER': +15 (prefer AMER for US-based events)
- territory_segment in ('Enterprise', 'Global Account'): +15 (prefer highest segment)
- territory_segment is populated and not 'Unassigned': +20
- territory_name is populated: +10

### Step 2: Fuzzy Match
For companies not matched in Step 1, normalize names and retry with LIKE patterns.

**Normalization rules:**
1. Strip trailing suffixes: `, Inc.`, `, Inc`, ` Inc.`, ` Inc`, `, LLC`, ` LLC`, `, Ltd.`, ` Ltd.`, ` Ltd`, ` Corporation`, ` Corp.`, ` Corp`, ` Co.`, ` Co`, ` Group`, ` Holdings`, ` Global`, ` Worldwide`
2. Strip leading `The `
3. Replace `&` with `and` (and vice versa for retry)
4. Remove all punctuation except hyphens
5. Collapse whitespace
6. Lowercase

**Then query:**
```sql
-- Template: queries/fuzzy_match.sql
SELECT name, account_owner, account_type, record_type,
       territory_segment, territory_region, territory_name, service_model
FROM `shopify-dw.sales.sales_accounts_v1`
WHERE ({LIKE_CONDITIONS})
ORDER BY name
```

Build LIKE conditions as: `LOWER(name) LIKE '{normalized}%'`

**Fuzzy match guard:** After getting results, verify the match is plausible — the normalized SFDC name must share at least 60% of words with the normalized registrant name, OR one must be a prefix of the other with >50% length overlap. This prevents "Beth Ward Studios" from matching "Beth's Bakery" etc.

**Apostrophe handling:** For names with apostrophes (Kohl's, Lowe's, David's), use:
```sql
REGEXP_CONTAINS(name, r"(?i)Kohl.s")
```

**Check aliases.yaml** before querying — known aliases provide the correct SFDC name to search, but still query BQ with that name to get live segment/territory/region data. The alias `ae` field is a fallback if BQ returns Dev Admin. Aliases don't skip the query — they fix the name mismatch so the exact/fuzzy query hits the RIGHT account.

**Same scoring as Step 1.** When LIKE returns many results (e.g. "Best Buy" matches "Best Buy Liquors"), the scoring naturally picks the real account (the one with a named AE and Enterprise segment).

### Step 3: Partner Check
For still-unmatched companies, check for Shopify partners:

```sql
-- Template: queries/partner_check.sql
SELECT name, account_owner, account_type, record_type
FROM `shopify-dw.sales.sales_accounts_v1`
WHERE record_type = 'Partner'
  AND ({CONDITIONS})
ORDER BY name
```

Partner `account_type` values: Agency, Investor, Reseller, System Integrator, Technology Partner.

Output: Type = account_type from partner record, Segment = "Partner".

### Step 4: Unowned Bucket
Any company found in Steps 1-3 where `account_owner` is Dev Admin, Unassigned, Integration User, Salesforce Admin, or API User:
- Set AE = "Unassigned"
- Still populate segment/territory/region from the SFDC record
- This tells the team: account exists in SFDC but needs rep assignment

### Step 5: Heuristic Classification
For companies with zero SFDC match (not Merchant, not Partner), classify using company name + registrant title. Read `heuristics.yaml` for the full rule set.

**Priority order** (first match wins):
1. `not_applicable` — exact names like "N/A", "TBA", or title equals company name
2. `former_exec` — name starts with "Former" or "ex-"
3. `non_profit` — name contains "Foundation", "Association", "Fair Trade"
4. `academic` — name contains "University", "School of", "Center for"
5. `exec_search` — name contains "Search" AND title contains "Partner" or "Managing Director"
6. `coach_consultant` — name contains "Coaching", "Consulting", "Advisory", or title contains "Coach", "Facilitator", "Consultant"
7. `agency` — name contains "Agency", "Collective", or company is a known agency
8. `personal_brand` — title contains "Author", "Speaker", "Podcast", or name contains "Studios" with solo founder title
9. `non_retail` — known non-retail industries (Philip Morris, energy, medical)
10. `small_brand` — default fallback for everything else

Output: AE = "—", Type = "—", Segment = category label, Region = "—", Territory = ""

## Gotchas — Read Before Every Run

### ⚠️ Never SELECT * from sales_accounts_v1
The `primary_contact_email` column has a privacy policy tag. Always list columns explicitly.

### ⚠️ Common Words Match Wrong Accounts
"Best Buy" matches "Best Buy Liquors", "Best Buy Tire Centers", etc. "Express" matches "Express Flooring". "Gap" matches nothing useful. **Always use score-based dedup.** The real account almost always has: a named AE, Customer or Enterprise-level segment, and an AMER territory.

### ⚠️ Apostrophes Break SQL
Kohl's, Lowe's, David's, Macy's — the apostrophe in the name breaks standard SQL string escaping. Use `REGEXP_CONTAINS(name, r"(?i)Kohl.s")` instead of `LOWER(name) = 'kohl''s'`.

### ⚠️ Multi-Region Duplicates
Companies like HATCH, H&M, Fanatics, Sephora have SFDC accounts in AMER, EMEA, and APAC. Prefer AMER unless the registrant is clearly international. Within AMER, prefer Customer > Prospect, Enterprise > SMB.

### ⚠️ Parent/Subsidiary Confusion
- DSW and Designer Brands = same company (Alexandra Seigenberg owns both)
- dd's Discounts is a subsidiary of Ross Stores (Aaron Holl)
- ABG = Authentic Brands Group (Haley Bergin)
- Build-A-Bear has 5+ name variants in registrant data
- Signet Jewelers has 10+ variants (Signet, SIGNET JEWELERS, Signet Jewelers INC, R2Net / Signet, etc.)

### ⚠️ Batch Size
Keep BQ queries to 50 companies per batch. Larger batches hit query length limits or timeout on LIKE patterns.

### ⚠️ This Skill Uses ent-data-schema Tables
Read the ent-data-schema skill for table FQNs and required filters. The primary table here is `sales_accounts_v1` which is NOT in the scorecard/mart layer — it's raw SFDC data.

## Workflow Summary

```
Input: List of company names (+ optional titles)
  │
  ├── Step 1: Exact match → ~60-70% hit rate
  ├── Step 2: Fuzzy match → +10-15%
  ├── Step 3: Partner check → +2-5%
  ├── Step 4: Tag unowned → metadata for matched but unassigned
  └── Step 5: Heuristic classify → remaining ~15-20%
  │
Output: Every row has at least a Segment/Category label. Zero blanks.
```

## Example Usage

User: "Genesis shared a WIRLS registrant list — can you enrich it with AE assignments?"

1. Read the Google Sheet
2. Extract company names (and titles if available)
3. Run Steps 1-5
4. Show inline summary: "414 registrants. 280 with named AE, 30 unassigned, 15 partners, 89 classified."
5. Write to sheet on approval
