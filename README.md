# Account Enrichment Skill

A [Pi](https://github.com/mariozechner/pi-coding-agent) skill that enriches company lists with Shopify SFDC data — AE owner, segment, territory, region, and account type.

Built for event registrant lists (WIRLS, NRF, Shoptalk), ABM target lists, or any company list that needs AE/territory enrichment.

## What It Does

Takes a list of company names (from a Google Sheet, CSV, or inline) and for each company:

1. **Finds the SFDC account owner (AE)** — the named sales rep working that account
2. **Identifies the account type** — Customer, Prospect, Churned, Agency, Partner
3. **Returns the segment** — Global Account, Enterprise, Large, Mid-Mkt, SMB
4. **Returns region + territory** — AMER/EMEA/APAC with full territory code
5. **Classifies non-SFDC companies** — Coach/Consultant, Exec Search, Personal Brand, Agency, Non-Profit, Small Brand, etc.

**Zero blanks.** Every company gets at least a category label.

## Pipeline

```
Input: List of company names (+ optional titles)
  │
  ├── Step 1: Alias lookup + Exact BQ match   → ~60-70% hit rate
  ├── Step 2: Fuzzy match (normalized names)   → +10-15%
  ├── Step 3: Partner table check              → +2-5%
  ├── Step 4: Tag unowned (Dev Admin accounts) → metadata enrichment
  └── Step 5: Heuristic classification         → remaining ~15-20%
  │
Output: Every row enriched. Zero blanks.
```

## Installation

### As a Pi skill (recommended)

Clone this repo into your Pi skills directory:

```bash
cd ~/.pi/agent/skills
git clone https://github.com/shopify-playground/account-enrichment-skill account-enrichment
```

Or add it as a git-based skill:

```bash
cd ~/.pi/agent/git/github.com/shopify-playground
git clone https://github.com/shopify-playground/account-enrichment-skill
```

Then symlink:

```bash
ln -s ~/.pi/agent/git/github.com/shopify-playground/account-enrichment-skill ~/.pi/agent/skills/account-enrichment
```

### Prerequisites

- Pi coding agent with BigQuery access
- `bq` CLI authenticated to Shopify's BigQuery (`shopify-dw` project)
- The [ent-data-schema](https://github.com/shopify-playground/shop-pi-fy/tree/main/skills/ent-data-schema) skill (for table context)

## Usage

Just ask your Pi agent:

> "Enrich this registrant list with AE assignments"
> "Who owns these accounts?" + paste a list
> "Here's the WIRLS attendee sheet — add territory and AE data"

The skill triggers on: `enrich`, `registrant`, `attendee`, `AE assignment`, `territory lookup`, `account lookup`, `who owns`, `match to SFDC`, `event list`

## Files

| File | Purpose |
|------|---------|
| `SKILL.md` | Full pipeline instructions, BQ query templates, gotchas |
| `aliases.yaml` | Known company name → SFDC name mappings (~50 entries). **This grows with each event.** |
| `heuristics.yaml` | Classification rules for non-SFDC companies |
| `queries/exact_match.sql` | Step 1 BQ template |
| `queries/fuzzy_match.sql` | Step 2 BQ template |
| `queries/partner_check.sql` | Step 3 BQ template |

## Contributing Aliases

The alias table is the most valuable part of this skill. It's institutional knowledge that grows with every event. **After each enrichment run, PR your new aliases back to main.**

### Workflow

1. Run an enrichment against a new event list
2. Review the output — spot any wrong AE matches or companies that fell through to heuristic classification when they should have matched SFDC
3. Add corrections to `aliases.yaml`
4. PR back to main so the next person's run is automatically better

### Alias Format

```yaml
"Build-A-Bear":
  sfdc_names: ["Build-A-Bear"]                    # SFDC account name(s) to search
  variants: ["Build A Bear", "Build-A-Bear Workshop"]  # registrant name variants
  ae: "Ivka Shepard"                               # fallback AE if BQ returns Dev Admin
  note: "5+ registrant name variants observed."    # optional context
```

### When to Add an Alias

- **Wrong AE matched** — the fuzzy search hit a different sub-account (e.g., APAC instead of AMER). Add the alias with the correct SFDC name.
- **No match found** — a real company fell through to "Small Brand" heuristic. Search BQ manually, find the right account, add the alias.
- **Abbreviation/acronym** — registrant wrote "ABG" but SFDC has "Authentic Brands Group". Map it.
- **Parent/subsidiary** — registrant wrote "dd's Discounts" but AE is on "Ross Stores". Map it.

Each event run typically discovers 20-30 new aliases. After 3-4 events, coverage converges toward 95%+ accuracy on recurring Enterprise attendee companies.

## Accuracy

Tested against WIRLS 2026 (414 registrants, 300 unique companies):

| Metric | Result |
|--------|--------|
| Companies with named AE | 171/300 (57%) |
| Companies with segment/territory | 214/300 (71%) |
| Companies with any enrichment | 300/300 (100%) |
| Heuristic classification | 86/300 (29%) |

The remaining ~30% without named AEs are coaches, consultants, personal brands, non-profits, and small brands not in SFDC — correctly classified by the heuristic engine.

## Key Gotchas

- **Never `SELECT *` from `sales_accounts_v1`** — the `primary_contact_email` column has a privacy policy tag
- **Apostrophes break SQL** — use `REGEXP_CONTAINS(name, r"(?i)Kohl.s")` for Kohl's, Lowe's, David's
- **Common words match wrong accounts** — "Best Buy" matches "Best Buy Liquors". Score-based dedup handles this.
- **Multi-region duplicates** — HATCH, H&M, Sephora have accounts in AMER/EMEA/APAC. Scoring prefers AMER + Customer + Enterprise.
- **Batch BQ queries at 50 companies** — larger batches timeout
