-- Exploratory analysis
-- Rules for every query: trusted dates only, no bulk-sale parcels, full calendar years 2002-2024 where a year is involved.

USE real_estate_db;

-- Q1: How many sales are in the analysis set, and what is the overall average price?
SELECT COUNT(*)                  AS sales,
       ROUND(AVG(sale_amount))   AS avg_price,
       MIN(sale_amount)          AS min_price,
       MAX(sale_amount)          AS max_price
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0;

-- Q2: How did the number of sales and the average price change each year?
SELECT sale_year,
       COUNT(*)                          AS sales,
       ROUND(AVG(sale_amount))           AS avg_price,
       ROUND(SUM(sale_amount) / 1000000) AS total_volume_million_usd
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0
  AND sale_year BETWEEN 2002 AND 2024
GROUP BY sale_year
ORDER BY sale_year;

-- Q3: Which 10 towns are the most expensive in the last 5 years? (300+ sales to avoid tiny samples)
SELECT town,
       COUNT(*)                AS sales,
       ROUND(AVG(sale_amount)) AS avg_price
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0
  AND sale_year BETWEEN 2020 AND 2024
GROUP BY town
HAVING COUNT(*) >= 300
ORDER BY avg_price DESC
LIMIT 10;

-- Q4: Which 10 towns are the cheapest in the last 5 years? (same)
SELECT town,
       COUNT(*)                AS sales,
       ROUND(AVG(sale_amount)) AS avg_price
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0
  AND sale_year BETWEEN 2020 AND 2024
GROUP BY town
HAVING COUNT(*) >= 300
ORDER BY avg_price ASC
LIMIT 10;

-- Q5: What is the property mix and average price by category?
-- Uses 2021-2024 only, because property type was blank for most earlier years.
SELECT property_category,
       COUNT(*)                                                AS sales,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)        AS pct_of_sales,
       ROUND(AVG(sale_amount))                                 AS avg_price
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0
  AND sale_year BETWEEN 2021 AND 2024
GROUP BY property_category
ORDER BY sales DESC;

-- Q6: Which months are busiest, and are prices higher in some months?
SELECT sale_month,
       COUNT(*)                AS sales,
       ROUND(AVG(sale_amount)) AS avg_price
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0
  AND sale_year BETWEEN 2002 AND 2024
GROUP BY sale_month
ORDER BY sale_month;

-- Q7: How does assessed value compare to the sale price each year? (single-family homes)
-- Total assessed / total sold. Connecticut assesses at 70% of market value, as far as I know, so a result near 0.70 is normal.
SELECT sale_year,
       COUNT(*)                                          AS sales,
       ROUND(SUM(assessed_value) / SUM(sale_amount), 3)  AS assessed_to_sale_ratio
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0
  AND property_category = 'Single Family'
  AND assessed_value IS NOT NULL
  AND sale_year BETWEEN 2002 AND 2024
GROUP BY sale_year
ORDER BY sale_year;




-- Outlier checks

USE real_estate_db;

-- Q1: What are the 10 largest sales still in the analysis set?
SELECT sale_id, town, address, sale_date, property_category, sale_amount, parcels_in_sale
FROM ct_sales_clean
WHERE is_date_suspect = 0 AND is_bulk_sale = 0
ORDER BY sale_amount DESC
LIMIT 10;

-- Q2: What are the biggest Willington sales since 2020?
SELECT address, sale_date, property_category, sale_amount
FROM ct_sales_clean
WHERE town = 'Willington' AND sale_year BETWEEN 2020 AND 2024
  AND is_date_suspect = 0 AND is_bulk_sale = 0
ORDER BY sale_amount DESC
LIMIT 5;


-- Answer compared to what?

-- Q1: How much did the average price and the number of sales change vs the previous year?
WITH yearly AS (
  SELECT sale_year, COUNT(*) AS sales, AVG(sale_amount) AS avg_price
  FROM ct_sales_clean
  WHERE is_date_suspect = 0 AND is_bulk_sale = 0
    AND sale_year BETWEEN 2002 AND 2024
  GROUP BY sale_year)
SELECT sale_year, sales, ROUND(avg_price) AS avg_price,
       ROUND(100 * (avg_price - LAG(avg_price) OVER (ORDER BY sale_year))
                 / LAG(avg_price) OVER (ORDER BY sale_year), 1) AS price_yoy_pct,
       ROUND(100 * (sales - LAG(sales) OVER (ORDER BY sale_year))
                 / LAG(sales) OVER (ORDER BY sale_year), 1)     AS sales_yoy_pct
FROM yearly
ORDER BY sale_year;

-- Q2: What is the 3-year moving average of the price? (smooths out the ups and downs)
WITH yearly AS (
  SELECT sale_year, AVG(sale_amount) AS avg_price
  FROM ct_sales_clean
  WHERE is_date_suspect = 0 AND is_bulk_sale = 0
    AND sale_year BETWEEN 2002 AND 2024
  GROUP BY sale_year)
SELECT sale_year, ROUND(avg_price) AS avg_price,
       ROUND(AVG(avg_price) OVER (ORDER BY sale_year
             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)) AS moving_avg_3yr
FROM yearly
ORDER BY sale_year;

-- Q3: What is the running total of sales volume since 2002 (in billions of dollars)?
WITH yearly AS (
  SELECT sale_year, SUM(sale_amount) AS volume
  FROM ct_sales_clean
  WHERE is_date_suspect = 0 AND is_bulk_sale = 0
    AND sale_year BETWEEN 2002 AND 2024
  GROUP BY sale_year)
SELECT sale_year,
       ROUND(volume / 1000000000, 1)                               AS volume_billion,
       ROUND(SUM(volume) OVER (ORDER BY sale_year) / 1000000000, 1) AS running_total_billion
FROM yearly
ORDER BY sale_year;

-- Q4: Which 3 towns were the most expensive each year? (2015-2024, at least 100 sales)
WITH town_year AS (
  SELECT sale_year, town, COUNT(*) AS sales, AVG(sale_amount) AS avg_price
  FROM ct_sales_clean
  WHERE is_date_suspect = 0 AND is_bulk_sale = 0
    AND sale_year BETWEEN 2015 AND 2024
  GROUP BY sale_year, town
  HAVING COUNT(*) >= 100),
ranked AS (
  SELECT *, RANK() OVER (PARTITION BY sale_year ORDER BY avg_price DESC) AS price_rank
  FROM town_year)
SELECT sale_year, price_rank, town, sales, ROUND(avg_price) AS avg_price
FROM ranked
WHERE price_rank <= 3
ORDER BY sale_year, price_rank;

-- Q5: Which towns grew the most between 2019 and 2024? (at least 100 sales in both years)
WITH t AS (
  SELECT town,
         AVG(CASE WHEN sale_year = 2019 THEN sale_amount END) AS p2019,
         AVG(CASE WHEN sale_year = 2024 THEN sale_amount END) AS p2024,
         SUM(sale_year = 2019) AS n2019,
         SUM(sale_year = 2024) AS n2024
  FROM ct_sales_clean
  WHERE is_date_suspect = 0 AND is_bulk_sale = 0
    AND sale_year IN (2019, 2024)
  GROUP BY town)
SELECT town, ROUND(p2019) AS avg_2019, ROUND(p2024) AS avg_2024,
       ROUND(100 * (p2024 - p2019) / p2019, 1) AS growth_pct,
       RANK() OVER (ORDER BY (p2024 - p2019) / p2019 DESC) AS growth_rank
FROM t
WHERE n2019 >= 100 AND n2024 >= 100
ORDER BY growth_rank
LIMIT 10;



-- Tighten the bulk-sale flag and add an outlier flag

-- Q: Which large sales are really one deal split across parcels?
-- A: 2+ parcels with the same town, date and price, at $5M or more.

-- Q: Which residential sales are not credible?
-- A: Single/Two/Three/Four Family and Condo sales of $50M or more.


USE real_estate_db;
SET SQL_SAFE_UPDATES = 0;

DROP TABLE IF EXISTS tmp_big_sales;


CREATE TABLE tmp_big_sales AS
SELECT sale_id,
       COUNT(*) OVER (PARTITION BY town, sale_date, sale_amount) AS n
FROM ct_sales_clean
WHERE sale_amount >= 5000000;


CREATE TABLE tmp_big_sales AS
SELECT sale_id,
       COUNT(*) OVER (PARTITION BY town, sale_date, sale_amount) AS n
FROM ct_sales_clean
WHERE sale_amount >= 5000000;


ALTER TABLE tmp_big_sales ADD PRIMARY KEY (sale_id);


UPDATE ct_sales_clean c
JOIN tmp_big_sales t ON c.sale_id = t.sale_id
SET c.parcels_in_sale = t.n,
    c.is_bulk_sale    = CASE WHEN t.n >= 2 THEN 1 ELSE 0 END;
    
    
DROP TABLE IF EXISTS tmp_big_sales;

ALTER TABLE ct_sales_clean ADD COLUMN is_outlier TINYINT DEFAULT 0;


UPDATE ct_sales_clean
SET is_outlier = 1
WHERE property_category IN ('Single Family','Condo','Two Family','Three Family','Four Family')
  AND sale_amount >= 50000000;



-- Verify

-- Q1: How many rows are flagged now?

SELECT SUM(is_bulk_sale) AS bulk_rows, SUM(is_outlier) AS outlier_rows
FROM ct_sales_clean;

-- Q2: Which sales did the outlier rule catch?

SELECT town, address, sale_date, property_category, sale_amount
FROM ct_sales_clean
WHERE is_outlier = 1
ORDER BY sale_amount DESC;

-- Q3: Is Greenwich missing months in 2016 and 2022?

SELECT sale_year, sale_month, COUNT(*) AS sales
FROM ct_sales_clean
WHERE town = 'Greenwich' AND sale_year IN (2016, 2021, 2022)
GROUP BY sale_year, sale_month
ORDER BY sale_year, sale_month;

