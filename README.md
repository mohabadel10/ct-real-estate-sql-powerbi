# Connecticut Real Estate Sales Dashboard (Power BI)

An interactive Power BI dashboard built on the Connecticut Real Estate Sales 2001-2024 dataset (data.ct.gov), about 1.19 million rows of real-world data. The data was cleaned in MySQL first. This page covers the Power BI part: the data model, DAX measures, report pages and findings.

**SQL part of the project:** [SQL README](sql/README.md)

## Dashboard preview

### Overview
![Overview](images/01_overview.png)

### Market Analysis
![Market Analysis](images/02_market_analysis.png)

### Property Features
![Property Features](images/03_property_features.png)

### Data Quality
![Data Quality](images/04_data_quality.png)

## Important: what the numbers represent

- The dashboard shows **trusted sales only** (1,185,676 rows), not all Connecticut sales. Rows that were wrongly dated, bulk-recorded, extreme outliers or in incomplete town-years were excluded in SQL.
- Yearly trends use **assessment years** (list years, October to September), not calendar years. Calendar months are used only for seasonality.
- The source file is **missing whole town-years** (for example Stamford 2006, 2007, 2012 and 2017). No year has all 169 towns. **Raw yearly totals and averages are therefore not comparable across years**, and this dashboard does not present them as trends.

## Data and tools

| Item | Detail |
|---|---|
| Source | Real Estate Sales 2001-2024, data.ct.gov (14 columns, 1,188,943 rows) |
| Cleaning | MySQL 8.0 (Workbench) |
| Reporting | Power BI Desktop, Import mode |
| Language | DAX, Power Query (M) |

**Cleaning summary (done in SQL):**

| Step | Rows |
|---|---|
| Imported | 1,188,943 |
| Removed as errors | 1,939 |
| Clean rows | 1,187,004 |
| Flagged and excluded (suspect dates, bulk sales, outliers, incomplete town-years; flags overlap) | 1,328 |
| **Trusted rows used in the dashboard** | **1,185,676** |

Other cleaning steps: 353 mistyped dates fixed (for example year 0023 corrected to 2023), and placeholder assessed values below $100 set to NULL. See the SQL README for the code.

## Data loading note

The MySQL connector in Power BI Desktop failed on my machine, so I exported the final view and tables from MySQL with `SELECT ... INTO OUTFILE` and loaded the CSV files in Power BI. The files are `sales_fact.csv` (from the view `vw_sales_fact`), `price_index_sf.csv` and `dq_town_year.csv`.

## Data model

| Table | Role |
|---|---|
| `sales_fact` | One row per trusted sale: town, sale date, assessment year, property category, price band, assessed value, sale amount, sales ratio |
| `dim_date` | Date table built in Power Query (2001-2025). Assessment Year = year minus 1 for months before October. Marked as the date table |
| `dim_town` | 169 towns, built from `dq_town_year` |
| `dq_town_year` | Town and year reporting status (used for the Data Quality page) |
| `price_index_sf` | Matched-town single-family price index by year (2006 = 100). Deliberately not connected, so slicers don't change it |
| `_Measures` | Holds all measures |

**Relationships (all single direction):** `dim_date[Date]` to `sales_fact[sale_date]`, `dim_town[town]` to `sales_fact[town]`, `dim_town[town]` to `dq_town_year[town]`.

## DAX

**Calculated columns**
- `dim_date[Season]` and `Season Order` (Winter, Spring, Summer, Fall, sorted in that order)
- `sales_fact[Ratio Segment]` (under 0.50, 0.50 to 0.69, 0.70 to 0.99, 1.00 and above, no ratio)

**Measures**

| Group | Measures |
|---|---|
| Basics | Total Sales, Total Volume, Average Price, Towns Reporting |
| Medians | Median Price, Median Sales Ratio |
| Ranking | Town Rank by Median Price (towns with 20+ sales only), Town Rank by Sales Count |
| Time intelligence | Median Price LY, Median Price YoY %, Sales LY, Sales YoY %, Sales Previous Month, Sales MoM % |
| KPI and formatting | Share Under 0.50 Ratio, YoY Color, Median Price YoY Label, Selected Town |

Design choices:
- **Medians instead of averages** for prices, so a few extreme sales don't distort the result.
- **YoY measures return blank** instead of -100% when a year has no data.
- **Rankings only include towns with 20 or more sales**, so tiny samples don't top the list.

## Report pages

| Page | Question it answers |
|---|---|
| Overview | How have single-family prices changed over time? (matched-town price index) |
| Market Analysis | Which towns are most expensive, and how do prices and sales change by year and season? |
| Property Features | What kinds of properties sell, at what prices, and how do assessed values compare to sale prices? (2007-2024) |
| Data Quality | How much data was cleaned, and where are the gaps in the source file? |

Two hidden pages add interactivity: a **tooltip page** (hover a town in the Top 10 table to see its sales, median price and ratio) and a **drill-through page** (right-click a town to see all its years).

## Key findings

1. **Prices:** On a matched-town index for single-family homes (2006 = 100), prices fell to a low of 76.1 in 2011, stayed near 78 in 2015, and reached 149.4 in 2024. That is about +64.5% from 2019 (90.8) to 2024. The index compares the same towns across years (towns with 20+ sales in both years, 81 to 127 towns per year).
2. **Most expensive towns:** In 2023, among towns with 20+ sales, the highest median prices were in Greenwich ($1,950,000), Westport ($1,700,000) and Ridgefield ($881,000).
3. **Assessed values vs sale prices:** Across 2007-2024, 19.7% of sales with a ratio had an assessed-to-sale ratio under 0.50. In 2023 it was 51.9%. My interpretation is that assessments lag behind rising prices; I did not test this.
4. **Property mix (known type, 2007-2024):** Single-family homes dominate (534,012 sales, median $282,000), followed by condos (144,391 sales, median $193,000).
5. **Seasonality:** Summer is the busiest season over all years (362,507 sales) and winter the quietest (240,969). Read this as a pattern, not exact counts, because of the missing town-years.
6. **Coverage:** Between 127 and 158 towns have trusted sales in any year; none has all 169.

## Limitations

- Missing town-years come from the source file and could not be repaired. Their cause is unknown.
- Property type is missing for 2001-2005 and for some sales until 2019, so property-type analysis uses 2007 onward and excludes unknown types.
- The dashboard shows trusted sales only. Excluded rows are documented in the SQL README.
- No causes are claimed for price movements; the data cannot show why prices changed.


The Power BI file (.pbix) could not be uploaded to GitHub because of its size. It is available on request.


## Author

Mohab Adel 
[GitHub](https://github.com/mohabadel10)
[Linkedin](https://www.linkedin.com/in/mohab-adel10m/)
