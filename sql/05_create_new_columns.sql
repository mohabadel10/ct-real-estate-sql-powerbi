-- Q: Which extra columns does the analysis need?
-- A: Date parts, one clean property category, price bands, a date-error flag and a bulk-sale flag.

USE real_estate_db;
SET SQL_SAFE_UPDATES = 0;

ALTER TABLE ct_sales_clean
  ADD COLUMN sale_year        SMALLINT,
  ADD COLUMN sale_month       TINYINT,
  ADD COLUMN sale_quarter     TINYINT,
  ADD COLUMN property_category VARCHAR(30),
  ADD COLUMN price_band       VARCHAR(25),
  ADD COLUMN is_date_suspect  TINYINT DEFAULT 0,
  ADD COLUMN parcels_in_sale  INT,
  ADD COLUMN is_bulk_sale     TINYINT DEFAULT 0;
  
  
  
-- Q1: What year, month and quarter was each sale recorded in?
-- Q2: What is the property category, once both type columns are combined?
-- Q3: Which price range does each sale fall in?
-- Q4: Which sales have a date that doesn't fit?
UPDATE ct_sales_clean
SET sale_year    = YEAR(sale_date),
    sale_month   = MONTH(sale_date),
    sale_quarter = QUARTER(sale_date),

    property_category = CASE
        WHEN property_type = 'Residential' AND residential_type IS NOT NULL
             THEN residential_type
        WHEN property_type IN ('Single Family','Condo','Two Family','Three Family',
                               'Four Family','Commercial','Vacant Land',
                               'Apartments','Industrial','Public Utility')
             THEN property_type
        ELSE 'Unknown'
    END,

    price_band = CASE
        WHEN sale_amount <   100000 THEN '1. Under $100K'
        WHEN sale_amount <   250000 THEN '2. $100K - $250K'
        WHEN sale_amount <   500000 THEN '3. $250K - $500K'
        WHEN sale_amount <  1000000 THEN '4. $500K - $1M'
        ELSE                             '5. $1M and above'
    END,

    is_date_suspect = CASE
        WHEN sale_date < '2001-10-01' OR sale_date > '2025-09-30'
             OR YEAR(sale_date) NOT IN (list_year, list_year + 1)
        THEN 1 ELSE 0
    END;
    


-- Bulk-sale flag with a window function
    
-- Q1: How many parcels share the same town, date and price?
-- (the same total price repeated on many addresses = one bulk sale)
UPDATE ct_sales_clean c
JOIN (SELECT sale_id,
             COUNT(*) OVER (PARTITION BY town, sale_date, sale_amount) AS n
      FROM ct_sales_clean) w
  ON c.sale_id = w.sale_id
SET c.parcels_in_sale = w.n;

-- Q2: Which sales are bulk sales?
-- Rule: 3+ parcels with the same price AND price of $5M or more.
UPDATE ct_sales_clean
SET is_bulk_sale = CASE WHEN parcels_in_sale >= 3 AND sale_amount >= 5000000
                        THEN 1 ELSE 0 END;
                        
                        
-- Verify

-- Q1: Did we keep every row? (must be 1,187,004)
SELECT COUNT(*) AS rows_now FROM ct_sales_clean;

-- Q2: How are sales spread across property categories?
SELECT property_category, COUNT(*) AS sales
FROM ct_sales_clean
GROUP BY property_category
ORDER BY sales DESC;

-- Q3: How are sales spread across price bands?
SELECT price_band, COUNT(*) AS sales
FROM ct_sales_clean
GROUP BY price_band
ORDER BY price_band;

-- Q4: How many sales have a suspect date?
SELECT SUM(is_date_suspect) AS suspect_dates FROM ct_sales_clean;

-- Q5: How many rows and distinct sales did the bulk rule catch, and what are the biggest?
SELECT SUM(is_bulk_sale) AS bulk_rows FROM ct_sales_clean;

SELECT town, sale_date, sale_amount, parcels_in_sale
FROM ct_sales_clean
WHERE is_bulk_sale = 1
GROUP BY town, sale_date, sale_amount, parcels_in_sale
ORDER BY sale_amount DESC
LIMIT 10;


-- Verify

USE real_estate_db;

SELECT COUNT(*) AS rows_now,
       SUM(sale_year IS NOT NULL) AS year_filled,
       SUM(property_category IS NOT NULL) AS category_filled
FROM ct_sales_clean;



-- Index so large sales can be found quickly (we need indexes in Step 7 anyway)
CREATE INDEX idx_sale_amount ON ct_sales_clean (sale_amount);




-- Q: How many parcels share the same town, date and price?
-- Window function on large sales only ($5M+), where bulk sales matter.
DROP TABLE IF EXISTS tmp_big_sales;

CREATE TABLE tmp_big_sales AS
SELECT sale_id,
       COUNT(*) OVER (PARTITION BY town, sale_date, sale_amount) AS n
FROM ct_sales_clean
WHERE sale_amount >= 5000000;

ALTER TABLE tmp_big_sales ADD PRIMARY KEY (sale_id);




-- Q: Which sales are bulk sales? (3+ parcels with the same price, $5M or more)
UPDATE ct_sales_clean c
JOIN tmp_big_sales t ON c.sale_id = t.sale_id
SET c.parcels_in_sale = t.n,
    c.is_bulk_sale    = CASE WHEN t.n >= 3 THEN 1 ELSE 0 END;
    
    
    
    
-- Verify

SELECT COUNT(*) AS rows_now FROM ct_sales_clean;

SELECT property_category, COUNT(*) AS sales
FROM ct_sales_clean GROUP BY property_category ORDER BY sales DESC;

SELECT price_band, COUNT(*) AS sales
FROM ct_sales_clean GROUP BY price_band ORDER BY price_band;

SELECT SUM(is_date_suspect) AS suspect_dates FROM ct_sales_clean;

SELECT SUM(is_bulk_sale) AS bulk_rows FROM ct_sales_clean;

SELECT town, sale_date, sale_amount, parcels_in_sale
FROM ct_sales_clean
WHERE is_bulk_sale = 1
GROUP BY town, sale_date, sale_amount, parcels_in_sale
ORDER BY sale_amount DESC
LIMIT 10;



-- Index the columns were filtered and grouped by the most. (for Power BI to refresh fast)

USE real_estate_db;


CREATE INDEX idx_sale_date ON ct_sales_clean (sale_date);

CREATE INDEX idx_town ON ct_sales_clean (town);

CREATE INDEX idx_prop_cat ON ct_sales_clean (property_category);

CREATE INDEX idx_year_flags ON ct_sales_clean (sale_year, is_date_suspect, is_bulk_sale);


-- Removing the temporary helper table

DROP TABLE IF EXISTS tmp_big_sales;


-- Q1: How many rows have a trustworthy date, and what period do they cover?
SELECT COUNT(*)       AS rows_valid_date,
       MIN(sale_date) AS first_sale,
       MAX(sale_date) AS last_sale
FROM ct_sales_clean
WHERE is_date_suspect = 0;



-- Q2: Which indexes and columns does the final table have?
SHOW INDEX FROM ct_sales_clean;
DESCRIBE ct_sales_clean;







