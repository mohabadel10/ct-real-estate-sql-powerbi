# Connecticut Real Estate Sales Analysis: SQL (MySQL)

Cleaning, profiling and analysing **1.19 million Connecticut property sales** (October 2001 to September 2025) in MySQL. This is the SQL half of the project. The cleaned data feeds a Power BI dashboard (see the Power BI README).

---

## Dataset

| | |
|---|---|
| **Source** | State of Connecticut open data portal (data.ct.gov), *Real Estate Sales 2001-2024* |
| **Size** | 1,188,943 rows, 14 columns |
| **Coverage** | 169 towns, assessment years 2001 to 2024 (each runs October to September) |
| **Content** | One row per recorded sale: town, address, sale date, assessed value, sale amount, sales ratio, property type |

**Tools:** MySQL 8.0, MySQL Workbench.

---

## Workflow

| Stage | What I did |
|---|---|
| 1. Setup | Created the database and a raw staging table with every column as text, so the import cannot fail or drop rows |
| 2. Import | Loaded the CSV with `LOAD DATA LOCAL INFILE` and checked the row count and sample rows |
| 3. Profiling | Read-only checks to find problems before changing anything (see below) |
| 4. Cleaning | Worked on a copy, so the raw table is never modified |
| 5. Types and missing values | Converted text to `DECIMAL` and `DATE`, blanks to `NULL`, fixed bad dates and placeholder values |
| 6. Feature engineering | Added date parts, a unified property category, price bands and quality flags |
| 7. Indexes | Indexed the columns used for filtering and grouping |
| 8. Exploratory analysis | Sales and price by year, town, property type, month |
| 9. Window functions and data quality | Year-over-year change, moving average, rankings, completeness check, matched-town price index |
| 10. Views for reporting | A view with only trusted rows, plus the price index and data-quality tables, exported to CSV for Power BI |

---

## Data profiling: what I found before cleaning

| Check | Finding |
|---|---|
| Is `serial_number` unique? | No. 1.19M rows but only 106,789 distinct serials. **Serial + list year + town** is the real unique key, and there are 0 duplicate rows |
| Blank property types | 32% of rows. They are blank for **every** sale from 2001 to 2005, so it is a gap in the source, not random |
| Sale amount range | $0 to **$5,000,000,000**. 1,935 sales were under $1,000 |
| Longest text value | One address was exactly 255 characters, the column limit. It was a single corrupted CSV row (a stray quote) |
| Smallest town | A "town" called `***Unknown***` with 1 row. Connecticut has 169 towns, the data had 170 |
| Date format | Every non-blank date matched `MM/DD/YYYY` |

---

## Cleaning log

Raw rows imported: **1,188,943**. Rows removed: **1,939** (0.16%). Clean table: **1,187,004 rows**.

| Rule | Why | Rows (from profiling) |
|---|---|---|
| Corrupted row (address at 255 characters) | A stray quote merged several records | 1 |
| Town = `***Unknown***` | Not a real town | 1 |
| Blank sale date | Cannot be placed in time | 2 |
| Sale amount under $1,000 | Not market sales (1,810 were exactly $0) | 1,935 |
| Sale amount of $5 billion | Data-entry error | 1 |
| Assessed value $26.8M vs sale price $15,000 | Impossible ratio | 1 |

Some rows matched more than one rule, which is why the counts add up to slightly more than 1,939.

**Fixes (rows kept, values corrected):**

- **353 dates had a 2-digit year** (`0023-10-04` instead of `2023-10-04`). Confirmed against the list year, then fixed by adding 2000.
- **7,348 placeholder assessed values** (0 or 1, meaning "not recorded") were set to `NULL`, together with their sales ratio. The sales themselves were kept.
- Blank text values were converted to `NULL`, and all text was trimmed.

---

## Quality flags

Suspicious rows are **flagged, not deleted**, so the decisions stay visible and reversible.

| Flag | Rule | Rows |
|---|---|---|
| `is_date_suspect` | Sale date outside October 2001 to September 2025, or more than 1 year from its list year | 71 |
| `is_bulk_sale` | 2 or more parcels with the same town, date and price, and a price of $5M or more (one deal recorded once per parcel) | 612 |
| `is_outlier` | Residential sale of $50M or more | 31 |
| `is_incomplete_town_year` | Rows from a town and year with under 25% of that town's normal sales | 640 |

The bulk-sale and outlier thresholds are **judgment calls**, not facts proven by the data.

---

## Key finding: records are missing from the source file

I built a full grid of every town and every assessment year (169 towns x 24 years = 4,056 combinations) and compared each one with the town's own average.

- **524 town-years are incomplete**: 492 have no sales at all and 32 are partial.
- Between **11 and 31 towns** are affected in every year, including some of the largest (for example Stamford has no records for 2007, and Greenwich has none for 2001, 2005, 2015 and 2021).
- The gaps are **in the raw file itself**, not caused by cleaning. I confirmed this by counting raw rows for an empty town-year (0 rows).
- The cause is unknown.

**Impact:** raw yearly totals and averages are not comparable across years, because a different set of towns is missing each year. So I did not use raw statewide averages for trends.

**Solution: a matched-town price index.** For single-family homes, each year is compared only with the previous year, using only towns that have complete data in both years (at least 20 sales each). Town changes are weighted by sales and chained together (2006 = 100):

| Assessment year | Matched towns | Price index |
|---|---|---|
| 2006 | n/a | 100.0 |
| 2011 (low point) | 98 | 76.1 |
| 2015 | 121 | 78.1 |
| 2019 | 113 | 90.8 |
| 2020 | 127 | 107.9 |
| 2024 | 108 | 149.4 |

From 2019 to 2024 the index rose about **64.5%**. It uses averages (medians are calculated in Power BI), covers only towns with 20+ sales, and "2024" means October 2024 to September 2025.

---

## SQL techniques used

- **Window functions:** `LAG()` for year-over-year change, `AVG() OVER` for a 3-year moving average, `SUM() OVER` for a running total, `RANK() OVER (PARTITION BY ...)` for yearly town rankings, `COUNT() OVER (PARTITION BY ...)` to detect bulk sales
- **CTEs** for step-by-step queries
- **`CASE`** for property categories, price bands and quality flags
- **`CROSS JOIN` + `LEFT JOIN`** to build a complete town x year grid and expose missing combinations
- **Data cleaning functions:** `STR_TO_DATE`, `NULLIF`, `TRIM`, `CAST`, `REGEXP`
- **Duplicate detection** with `MD5(CONCAT_WS(...))` fingerprints
- **Performance:** indexes, and running window functions only on the rows that need them (a first version timed out on 1.19M rows)
- **Views** and `SELECT ... INTO OUTFILE` to prepare and export reporting tables

---

## Database objects

| Object | Purpose |
|---|---|
| `stg_ct_sales_raw` | Raw data, all text, never modified |
| `ct_sales_work` | Working copy used for cleaning |
| `ct_sales_clean` | Typed, cleaned table with all flags and new columns (1,187,004 rows) |
| `dq_town_year` | Data-completeness table (4,056 rows, 524 incomplete) |
| `price_index_sf` | Matched-town price index (19 rows) |
| `vw_sales_fact` | **Trusted sales only** (all four flags = 0): **1,185,676 rows**, 169 towns, used by Power BI |

---

## Limitations

- The reporting data contains **trusted sales, not all Connecticut sales**, because flagged and incomplete rows are excluded.
- A few real sales were lost with the corrupted CSV row. The number is small compared with 1.19M rows.
- Property type is blank for all of 2001 to 2005, so property-type analysis should start in 2007.
- Flag thresholds (bulk sale, outlier, under $1,000) are my own judgment.
- The assessed-to-sale ratio for single-family homes fell from about 0.70 (2014 to 2019) to about 0.51 (2022 to 2024). I read this as assessments lagging behind price growth, but that is an interpretation, not something the data proves.

---

## How to reproduce

1. Download the CSV from data.ct.gov (*Real Estate Sales 2001-2024*).
2. In the import script, change the file path in `LOAD DATA LOCAL INFILE` to where you saved it, and enable `local_infile` on the server and in Workbench.
3. Run the scripts in order, from setup to the final views.
4. Export `vw_sales_fact`, `price_index_sf` and `dq_town_year` to CSV (I used `SELECT ... INTO OUTFILE` because the MySQL connector for Power BI was unavailable on my machine) and load them in Power BI.
