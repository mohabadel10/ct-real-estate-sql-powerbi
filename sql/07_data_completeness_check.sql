-- Q: Which town + list year combinations have far fewer sales than that town normally has (possible missing records)?
-- A: Compare each year to the town's average, including years with zero sales.

USE real_estate_db;

WITH years AS (
  SELECT DISTINCT list_year FROM ct_sales_clean
  WHERE list_year BETWEEN 2001 AND 2024),
towns AS (
  SELECT DISTINCT town FROM ct_sales_clean),
counts AS (
  SELECT town, list_year, COUNT(*) AS sales
  FROM ct_sales_clean
  WHERE is_date_suspect = 0
  GROUP BY town, list_year),
grid AS (
  SELECT t.town, y.list_year, COALESCE(c.sales, 0) AS sales
  FROM towns t
  CROSS JOIN years y
  LEFT JOIN counts c ON c.town = t.town AND c.list_year = y.list_year),
cmp AS (
  SELECT *, ROUND(AVG(sales) OVER (PARTITION BY town)) AS town_avg_sales
  FROM grid)
SELECT town, list_year, sales, town_avg_sales,
       ROUND(100 * sales / town_avg_sales) AS pct_of_normal
FROM cmp
WHERE town_avg_sales >= 100
  AND sales < 0.25 * town_avg_sales
ORDER BY town_avg_sales DESC, list_year
LIMIT 60;



USE real_estate_db;

-- Q1: Are the gaps already in the raw file? (Stamford, list year 2007)

SELECT COUNT(*) AS raw_rows_stamford_2007
FROM stg_ct_sales_raw
WHERE town = 'Stamford' AND list_year = '2007';


-- Table
-- Q: Which town + list year combinations are missing or incomplete?
-- A: A year with under 25% of the town's normal sales is flagged.

DROP TABLE IF EXISTS dq_town_year;

CREATE TABLE dq_town_year AS
WITH years AS (
  SELECT DISTINCT list_year FROM ct_sales_clean
  WHERE list_year BETWEEN 2001 AND 2024),
towns AS (
  SELECT DISTINCT town FROM ct_sales_clean),
counts AS (
  SELECT town, list_year, COUNT(*) AS sales
  FROM ct_sales_clean
  WHERE is_date_suspect = 0
  GROUP BY town, list_year),
grid AS (
  SELECT t.town, y.list_year, COALESCE(c.sales, 0) AS sales
  FROM towns t
  CROSS JOIN years y
  LEFT JOIN counts c ON c.town = t.town AND c.list_year = y.list_year),
cmp AS (
  SELECT *, AVG(sales) OVER (PARTITION BY town) AS town_avg
  FROM grid)
SELECT town, list_year, sales,
       ROUND(town_avg) AS town_avg_sales,
       CASE WHEN town_avg >= 100 AND sales < 0.25 * town_avg THEN 1 ELSE 0 END AS is_incomplete
FROM cmp;



SET SQL_SAFE_UPDATES = 0;

ALTER TABLE ct_sales_clean ADD COLUMN is_incomplete_town_year TINYINT DEFAULT 0;


UPDATE ct_sales_clean c
JOIN dq_town_year d ON c.town = d.town AND c.list_year = d.list_year
SET c.is_incomplete_town_year = 1
WHERE d.is_incomplete = 1 AND d.sales > 0;



-- Q1: How many town-years are incomplete, and how many are completely empty?

SELECT COUNT(*) AS incomplete_town_years,
       SUM(sales = 0) AS empty_town_years,
       SUM(sales > 0) AS partial_town_years
FROM dq_town_year
WHERE is_incomplete = 1;

-- Q2: In each list year, how many towns are affected and roughly how many sales are missing?

SELECT d.list_year,
       COUNT(*)                                   AS incomplete_towns,
       ROUND(SUM(d.town_avg_sales - d.sales))     AS est_missing_sales,
       (SELECT COUNT(*) FROM ct_sales_clean c
        WHERE c.list_year = d.list_year)          AS recorded_sales
FROM dq_town_year d
WHERE d.is_incomplete = 1
GROUP BY d.list_year
ORDER BY d.list_year;

-- Q3: What are Greenwich's incomplete years?

SELECT town, list_year, sales, town_avg_sales
FROM dq_town_year
WHERE town = 'Greenwich' AND is_incomplete = 1;



-- Check

USE real_estate_db;

-- Q: How many partial-year rows were flagged? (should be small, not zero)
SELECT SUM(is_incomplete_town_year) AS flagged_rows FROM ct_sales_clean;



-- Matched-town price index (single-family homes)
-- Q: How did single-family prices really change each year, without distortion from towns that are missing records?
-- A: Compare each town only with itself in the previous year, weight by its sales, then chain the changes together.


WITH ty AS (
  SELECT c.town, c.list_year,
         COUNT(*)           AS sales,
         AVG(c.sale_amount) AS avg_price
  FROM ct_sales_clean c
  JOIN dq_town_year d ON d.town = c.town AND d.list_year = c.list_year
  WHERE c.is_date_suspect = 0 AND c.is_bulk_sale = 0 AND c.is_outlier = 0
    AND d.is_incomplete = 0
    AND c.property_category = 'Single Family'
    AND c.list_year BETWEEN 2006 AND 2024
  GROUP BY c.town, c.list_year
  HAVING COUNT(*) >= 20),
yoy AS (
  SELECT b.list_year,
         COUNT(*) AS matched_towns,
         SUM(a.sales * (b.avg_price / a.avg_price - 1)) / SUM(a.sales) AS g
  FROM ty a
  JOIN ty b ON b.town = a.town AND b.list_year = a.list_year + 1
  GROUP BY b.list_year)
SELECT list_year,
       matched_towns,
       ROUND(100 * g, 1)                                              AS yoy_pct,
       ROUND(100 * EXP(SUM(LN(1 + g)) OVER (ORDER BY list_year)), 1)  AS price_index_2006_eq_100
FROM yoy
ORDER BY list_year;





-- Views and tables for Power BI
-- Only trusted sales, only the needed columns, plus a saved price index and the data-completeness table.

-- Q: Which sales are trusted to analyse?
-- Excludes: suspect dates, bulk-sale parcels, residential outliers, and partially reported town-years.

CREATE OR REPLACE VIEW vw_sales_fact AS
SELECT sale_id,
       town,
       list_year AS assessment_year,
       sale_date,
       sale_year AS calendar_year,
       sale_month,
       sale_quarter,
       property_category,
       price_band,
       assessed_value,
       sale_amount,
       sales_ratio
FROM ct_sales_clean
WHERE is_date_suspect = 0
  AND is_bulk_sale = 0
  AND is_outlier = 0
  AND is_incomplete_town_year = 0;




-- Save the matched-town price index as a table

DROP TABLE IF EXISTS price_index_sf;

CREATE TABLE price_index_sf AS
WITH ty AS (
  SELECT c.town, c.list_year,
         COUNT(*) AS sales,
         AVG(c.sale_amount) AS avg_price
  FROM ct_sales_clean c
  JOIN dq_town_year d ON d.town = c.town AND d.list_year = c.list_year
  WHERE c.is_date_suspect = 0 AND c.is_bulk_sale = 0 AND c.is_outlier = 0
    AND d.is_incomplete = 0
    AND c.property_category = 'Single Family'
    AND c.list_year BETWEEN 2006 AND 2024
  GROUP BY c.town, c.list_year
  HAVING COUNT(*) >= 20),
yoy AS (
  SELECT b.list_year,
         COUNT(*) AS matched_towns,
         SUM(a.sales * (b.avg_price / a.avg_price - 1)) / SUM(a.sales) AS g
  FROM ty a
  JOIN ty b ON b.town = a.town AND b.list_year = a.list_year + 1
  GROUP BY b.list_year)
SELECT list_year AS assessment_year,
       matched_towns,
       ROUND(100 * g, 1) AS yoy_pct,
       ROUND(100 * EXP(SUM(LN(1 + g)) OVER (ORDER BY list_year)), 1) AS price_index
FROM yoy;



-- Add the base year (2006 = 100) so charts start from it

INSERT INTO price_index_sf (assessment_year, matched_towns, yoy_pct, price_index)
VALUES (2006, NULL, NULL, 100.0);



-- Verify

-- Q1: How many sales does Power BI get?

SELECT COUNT(*) AS rows_in_view,
       MIN(sale_date) AS first_sale,
       MAX(sale_date) AS last_sale,
       COUNT(DISTINCT town) AS towns
FROM vw_sales_fact;


-- Q2: Does the saved index match the result?

SELECT * FROM price_index_sf ORDER BY assessment_year;

-- Q3: How many town-years are flagged?

SELECT COUNT(*) AS rows_in_dq_table, SUM(is_incomplete) AS incomplete
FROM dq_town_year;



-- Add 2006 base

USE real_estate_db;
SELECT COUNT(*) AS rows_now FROM price_index_sf;

USE real_estate_db;
ALTER TABLE price_index_sf MODIFY matched_towns BIGINT NULL;


INSERT INTO price_index_sf (assessment_year, matched_towns, yoy_pct, price_index)
VALUES (2006, NULL, NULL, 100.0);

SELECT * FROM price_index_sf ORDER BY assessment_year;


