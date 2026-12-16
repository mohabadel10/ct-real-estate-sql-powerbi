
/* ------------------------------------------------------------
-- Create the database and the raw staging table
   Q: Where do we keep the untouched raw data?
   A: In a staging table, with every column as text, so the
      import never fails or drops rows. We clean a copy later.
------------------------------------------------------------ */

CREATE DATABASE IF NOT EXISTS real_estate_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE real_estate_db;

DROP TABLE IF EXISTS stg_ct_sales_raw;

CREATE TABLE stg_ct_sales_raw (
    serial_number     VARCHAR(30),
    list_year         VARCHAR(10),
    date_recorded     VARCHAR(30),
    town              VARCHAR(100),
    address           VARCHAR(255),
    assessed_value    VARCHAR(30),
    sale_amount       VARCHAR(30),
    sales_ratio       VARCHAR(30),
    property_type     VARCHAR(100),
    residential_type  VARCHAR(100),
    non_use_code      VARCHAR(50),
    assessor_remarks  TEXT,
    opm_remarks       TEXT,
    location          VARCHAR(150)
);

-- Q: Does the table have the 14 columns and no rows yet?
DESCRIBE stg_ct_sales_raw;
SELECT COUNT(*) AS row_count FROM stg_ct_sales_raw;   -- expect 0


/* ------------------------------------------------------------
-- Import the CSV file
   Q: How many records did we load, and did they land in the
      right columns?
   A: 1,188,943 rows, loaded with LOAD DATA LOCAL INFILE.
------------------------------------------------------------ */

-- Q: Is loading local files allowed on this server?
SHOW VARIABLES LIKE 'local_infile';
-- SET GLOBAL local_infile = 1;      -- run only if the value above is OFF
-- Also add OPT_LOCAL_INFILE=1 in Workbench:
--   Database > Manage Connections > Advanced > Others, then reconnect.

TRUNCATE TABLE real_estate_db.stg_ct_sales_raw;

-- Change the path to where your CSV is saved (use forward slashes)
LOAD DATA LOCAL INFILE 'C:/path/to/Real_Estate_Sales_2001-2024_GL.csv'
INTO TABLE real_estate_db.stg_ct_sales_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- Q: How many rows were loaded?
SELECT COUNT(*) AS row_count FROM real_estate_db.stg_ct_sales_raw;   -- 1,188,943

-- Q: Are the values in the right columns?
SELECT * FROM real_estate_db.stg_ct_sales_raw LIMIT 5;

-- Q: Did the import raise any warnings?
SHOW WARNINGS LIMIT 10;