-- Size and duplicates

USE real_estate_db;

SELECT COUNT(*) AS total_rows,
       COUNT(DISTINCT serial_number) AS distinct_serials,
       COUNT(DISTINCT town) AS towns,
       MIN(list_year) AS first_list_year,
       MAX(list_year) AS last_list_year
FROM stg_ct_sales_raw;


-- Blank values per column

SELECT
  SUM(serial_number = '')     AS blank_serial,
  SUM(date_recorded = '')     AS blank_date,
  SUM(town = '')              AS blank_town,
  SUM(address = '')           AS blank_address,
  SUM(assessed_value = '')    AS blank_assessed,
  SUM(sale_amount = '')       AS blank_sale,
  SUM(property_type = '')     AS blank_prop_type,
  SUM(residential_type = '')  AS blank_res_type,
  SUM(location = '')          AS blank_location
FROM stg_ct_sales_raw;


-- Check that nothing was cut off during the import

SELECT MAX(CHAR_LENGTH(address))  AS max_address,
       MAX(CHAR_LENGTH(location)) AS max_location,
       MAX(CHAR_LENGTH(town))     AS max_town,
       MAX(CHAR_LENGTH(sale_amount)) AS max_sale_len
FROM stg_ct_sales_raw;


-- Property types

SELECT property_type, residential_type, COUNT(*) AS n
FROM stg_ct_sales_raw
GROUP BY property_type, residential_type
ORDER BY n DESC;


-- Date format and sale amount range

SELECT COUNT(*) AS dates_not_matching_format
FROM stg_ct_sales_raw
WHERE date_recorded <> ''
  AND date_recorded NOT REGEXP '^[0-9]{2}/[0-9]{2}/[0-9]{4}$';

SELECT MIN(CAST(NULLIF(sale_amount,'') AS DECIMAL(15,2))) AS min_sale,
       MAX(CAST(NULLIF(sale_amount,'') AS DECIMAL(15,2))) AS max_sale,
       SUM(CAST(NULLIF(sale_amount,'') AS DECIMAL(15,2)) = 0) AS zero_sales,
       SUM(CAST(NULLIF(sale_amount,'') AS DECIMAL(15,2)) < 1000) AS sales_under_1000
FROM stg_ct_sales_raw;



-- Follow-up profiling


-- Q1: Is a sale identified by serial number + year + town? Are there exact duplicate rows?
SELECT COUNT(*) AS repeated_serial_year_town
FROM (SELECT serial_number, list_year, town
      FROM stg_ct_sales_raw
      GROUP BY serial_number, list_year, town
      HAVING COUNT(*) > 1) t;

SELECT COUNT(*) AS exact_duplicate_groups
FROM (SELECT serial_number, list_year, date_recorded, town, address, sale_amount
      FROM stg_ct_sales_raw
      GROUP BY serial_number, list_year, date_recorded, town, address, sale_amount
      HAVING COUNT(*) > 1) t;

-- Q2: In which years is property_type blank?
SELECT list_year,
       COUNT(*) AS sales,
       SUM(property_type = '') AS blank_property_type
FROM stg_ct_sales_raw
GROUP BY list_year
ORDER BY list_year;

-- Q3: How many addresses hit the 255 limit, and do they look cut off?
SELECT COUNT(*) AS addresses_at_limit
FROM stg_ct_sales_raw
WHERE CHAR_LENGTH(address) = 255;

SELECT serial_number, town, address
FROM stg_ct_sales_raw
WHERE CHAR_LENGTH(address) = 255
LIMIT 5;

-- Q4: Which town has the fewest records? (looking for the 170th town)
SELECT town, COUNT(*) AS sales
FROM stg_ct_sales_raw
GROUP BY town
ORDER BY sales ASC
LIMIT 10;

-- Q5: What are the 10 largest sale amounts?
SELECT town, address, date_recorded, property_type, sale_amount
FROM stg_ct_sales_raw
ORDER BY CAST(sale_amount AS DECIMAL(15,2)) DESC
LIMIT 10;

-- Q6: How many groups of exact duplicate rows are there?
SELECT COUNT(*) AS exact_duplicate_groups
FROM (SELECT MD5(CONCAT_WS('|', serial_number, list_year, date_recorded,
                           town, address, sale_amount)) AS row_hash
      FROM stg_ct_sales_raw
      GROUP BY row_hash
      HAVING COUNT(*) > 1) t;