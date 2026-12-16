-- Q: Which rows can't be trusted for analysis, and why?
-- A: Rows with corrupted text, an unknown town, no date, a sale price under $1,000 (not a real market sale), or an obvious data-entry error ($5 billion).

USE real_estate_db;
SET SQL_SAFE_UPDATES = 0;

-- Q1: Where do we clean? In a copy, so the raw table stays untouched.
DROP TABLE IF EXISTS ct_sales_work;
CREATE TABLE ct_sales_work AS SELECT * FROM stg_ct_sales_raw;

-- Q2: How many rows do we start with?
SELECT COUNT(*) AS rows_before FROM ct_sales_work;

-- Q3: Which row was corrupted by a stray quote in the CSV? (address filled the whole 255 limit)
DELETE FROM ct_sales_work WHERE CHAR_LENGTH(address) >= 255;

-- Q4: Which row has no real town?
DELETE FROM ct_sales_work WHERE town = '***Unknown***';

-- Q5: Which rows have no sale date? (we can't place them in time)
DELETE FROM ct_sales_work WHERE date_recorded = '';

-- Q6: Which sales are under $1,000? (1,810 are exactly $0, likely not market sales)
DELETE FROM ct_sales_work
WHERE CAST(NULLIF(sale_amount,'') AS DECIMAL(15,2)) < 1000;

-- Q7: Which sale is an obvious data-entry error? ($5 billion for one apartment property)
DELETE FROM ct_sales_work
WHERE CAST(NULLIF(sale_amount,'') AS DECIMAL(15,2)) >= 1000000000;

-- Q8: How many rows are left?
SELECT COUNT(*) AS rows_after FROM ct_sales_work;


