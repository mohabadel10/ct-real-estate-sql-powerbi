USE real_estate_db;

-- Q: Are all numeric columns really numeric before we convert them?
SELECT
  SUM(list_year NOT REGEXP '^[0-9]{4}$')                                     AS bad_list_year,
  SUM(assessed_value <> '' AND assessed_value NOT REGEXP '^[0-9]+(\\.[0-9]+)?$') AS bad_assessed,
  SUM(sale_amount    <> '' AND sale_amount    NOT REGEXP '^[0-9]+(\\.[0-9]+)?$') AS bad_sale,
  SUM(sales_ratio    <> '' AND sales_ratio    NOT REGEXP '^[0-9]+(\\.[0-9]+)?$') AS bad_ratio
FROM ct_sales_work;



-- Q: How do we make the data ready for calculations?
-- A: Convert text to numbers and dates, turn blanks into NULL, and trim extra spaces. Row count must not change.


DROP TABLE IF EXISTS ct_sales_clean;

CREATE TABLE ct_sales_clean (
    sale_id           INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    serial_number     VARCHAR(30),
    list_year         SMALLINT,
    sale_date         DATE,
    town              VARCHAR(100),
    address           VARCHAR(255),
    assessed_value    DECIMAL(15,2),
    sale_amount       DECIMAL(15,2),
    sales_ratio       DECIMAL(18,6),
    property_type     VARCHAR(100),
    residential_type  VARCHAR(100),
    non_use_code      VARCHAR(50),
    location          VARCHAR(150)
);

INSERT INTO ct_sales_clean
  (serial_number, list_year, sale_date, town, address, assessed_value,
   sale_amount, sales_ratio, property_type, residential_type,
   non_use_code, location)
SELECT
    TRIM(serial_number),
    CAST(list_year AS UNSIGNED),
    STR_TO_DATE(date_recorded, '%m/%d/%Y'),       -- text 04/14/2021 -> real date
    TRIM(town),
    NULLIF(TRIM(address), ''),                    -- blank -> NULL
    CAST(NULLIF(TRIM(assessed_value), '') AS DECIMAL(15,2)),
    CAST(NULLIF(TRIM(sale_amount), '')    AS DECIMAL(15,2)),
    CAST(NULLIF(TRIM(sales_ratio), '')    AS DECIMAL(18,6)),
    NULLIF(TRIM(property_type), ''),
    NULLIF(TRIM(residential_type), ''),
    NULLIF(TRIM(non_use_code), ''),
    NULLIF(TRIM(location), '')
FROM ct_sales_work;


-- Verify the result

-- Q: Did we keep every row? (must equal 1,187,005)
SELECT COUNT(*) AS rows_clean FROM ct_sales_clean;

-- Q: Did every date convert, and what period do the sales cover?
SELECT MIN(sale_date) AS first_sale,
       MAX(sale_date) AS last_sale,
       SUM(sale_date IS NULL) AS null_dates
FROM ct_sales_clean;

-- Q: How many values are missing in each column now?
SELECT SUM(address IS NULL)          AS null_address,
       SUM(assessed_value IS NULL)   AS null_assessed,
       SUM(sales_ratio IS NULL)      AS null_ratio,
       SUM(property_type IS NULL)    AS null_property_type,
       SUM(residential_type IS NULL) AS null_residential_type
FROM ct_sales_clean;

-- Q: Does a sample look right?
SELECT * FROM ct_sales_clean LIMIT 5;



-- Investigate the bad dates and ratios

USE real_estate_db;

-- Q1: Which sales have a date outside the plausible range (before 2001 or after 2025)?
SELECT sale_id, serial_number, list_year, sale_date, town, address, sale_amount
FROM ct_sales_clean
WHERE sale_date < '2001-01-01' OR sale_date > '2025-12-31'
ORDER BY sale_date;

-- Q2: Is the sale year normally the list year or the year after it? (testing my guess from the sample rows)
SELECT list_year, YEAR(sale_date) AS sale_year, COUNT(*) AS n
FROM ct_sales_clean
WHERE YEAR(sale_date) NOT IN (list_year, list_year + 1)
GROUP BY list_year, YEAR(sale_date)
ORDER BY n DESC
LIMIT 20;

-- Q3: What do the 92 non-numeric sales ratios actually look like?
SELECT serial_number, town, assessed_value, sale_amount, sales_ratio
FROM ct_sales_work
WHERE sales_ratio <> ''
  AND sales_ratio NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
LIMIT 20;

-- Q4: Does the stored ratio match assessed value / sale amount? (how many differ by more than 0.01)
SELECT COUNT(*) AS ratio_mismatch
FROM ct_sales_clean
WHERE ABS(sales_ratio - assessed_value / sale_amount) > 0.01;



-- Fix the dates and check the placeholder values

-- Q: Which dates have a 2-digit year typo, and how do we fix them?
-- A: Years stored as 23, 24, 25 are really 2023, 2024, 2025, so we add 2000 to the year.

USE real_estate_db;
SET SQL_SAFE_UPDATES = 0;

-- Q1: How many dates have a year below 100?
SELECT COUNT(*) AS bad_year_dates
FROM ct_sales_clean
WHERE YEAR(sale_date) < 100;

-- Fix: rebuild the date with the full year
UPDATE ct_sales_clean
SET sale_date = STR_TO_DATE(
      CONCAT(YEAR(sale_date) + 2000, '-', MONTH(sale_date), '-', DAY(sale_date)),
      '%Y-%m-%d')
WHERE YEAR(sale_date) < 100;

-- Q2: What period do the sales cover now, and are any bad dates left?
SELECT MIN(sale_date) AS first_sale,
       MAX(sale_date) AS last_sale,
       SUM(YEAR(sale_date) < 1000) AS still_bad
FROM ct_sales_clean;

-- Q3: How many sales fall outside "list year or the year after"? (expect a small number)
SELECT COUNT(*) AS sale_year_far_from_list_year
FROM ct_sales_clean
WHERE YEAR(sale_date) NOT IN (list_year, list_year + 1);

-- Q4: What assessed values look like placeholders? (values under $1,000)
SELECT assessed_value, COUNT(*) AS n
FROM ct_sales_clean
WHERE assessed_value < 1000
GROUP BY assessed_value
ORDER BY n DESC
LIMIT 15;

-- Q5: Which towns use the $1 placeholder, and in which period?
SELECT town, COUNT(*) AS n, MIN(sale_date) AS first_date, MAX(sale_date) AS last_date
FROM ct_sales_clean
WHERE assessed_value < 100
GROUP BY town
ORDER BY n DESC;

-- Q6: Which single row has a ratio that doesn't match assessed value / sale amount?
SELECT sale_id, town, address, assessed_value, sale_amount, sales_ratio
FROM ct_sales_clean
WHERE ABS(sales_ratio - assessed_value / sale_amount) > 0.01;




-- Handle placeholder values and the impossible row

-- Q: Which assessed values are fake (0 or 1)?
-- A: Values under $100 mean "not recorded". We set them to NULL so they don't distort averages, and keep the sale itself.

USE real_estate_db;
SET SQL_SAFE_UPDATES = 0;

-- Q1: How many rows have a placeholder assessed value? (at least 7,258)
SELECT COUNT(*) AS placeholder_rows
FROM ct_sales_clean
WHERE assessed_value < 100;

UPDATE ct_sales_clean
SET assessed_value = NULL,
    sales_ratio    = NULL
WHERE assessed_value < 100;

-- Q2: Which sale has an assessed value of $26.8M but a sale price of $15,000?
-- (impossible ratio, so we remove this one row)
DELETE FROM ct_sales_clean WHERE sale_id = 1123642;

-- Q3: What does the table look like now?
SELECT COUNT(*)                   AS rows_now,
       SUM(assessed_value IS NULL) AS null_assessed,
       SUM(sales_ratio IS NULL)    AS null_ratio,
       MIN(sale_date)              AS first_sale,
       MAX(sale_date)              AS last_sale
FROM ct_sales_clean;