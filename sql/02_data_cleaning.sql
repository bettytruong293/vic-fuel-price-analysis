/*
File: 02_data_cleaning.sql
Purpose: Fix data issues found in 01_data_quality.sql
Author: Betty Truong
*/

USE vic_fuel;
GO

-- Fix 1: price_cents was imported as float, causing values like 259.8999938964
-- Convert to DECIMAL(6,1) so prices are stored exactly to 1 decimal place
ALTER TABLE prices
ALTER COLUMN price_cents DECIMAL(6,1);
 
SELECT DATA_TYPE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'prices' AND COLUMN_NAME = 'price_cents';

-- Fix 2: Flag outliers and build vw_prices_clean (rules from Check 4, see notes.md)
-- Stale = any stretch of 30+ days at the same price (not just stations that never changed)
DROP TABLE IF EXISTS prices_flagged;

WITH base AS (
SELECT 
	station_id,
	fuel_type,
	price_date,
	price_cents,
	PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_cents) OVER (PARTITION BY fuel_type, price_date) AS day_median,
	CASE WHEN price_cents <> LAG(price_cents) OVER (PARTITION BY station_id, fuel_type ORDER BY price_date) THEN 1 ELSE 0 END AS changed
FROM prices
WHERE is_available = 1 AND fuel_type <> 'LNG'
),
runs AS (
SELECT *,
	SUM(changed) OVER (
    PARTITION BY station_id, fuel_type
    ORDER BY price_date
    ROWS UNBOUNDED PRECEDING
) AS run_id
FROM base
),
run_length AS (
SELECT *,
	MIN(price_date) OVER (PARTITION BY station_id, fuel_type, run_id) AS run_start,
	DATEDIFF(day, MIN(price_date) OVER (PARTITION BY station_id, fuel_type, run_id), price_date) AS days_unchanged
FROM runs
)
SELECT *,
	CASE
    WHEN price_cents < 0.5* day_median OR price_cents > 2 * day_median THEN 'extreme'
	WHEN days_unchanged >= 30 AND (ABS(price_cents - day_median)/day_median) > 0.3 THEN 'stale_off_market'
	END AS outlier_flag
INTO prices_flagged
FROM run_length;
GO

CREATE OR ALTER VIEW vw_prices_clean AS
SELECT station_id, fuel_type, price_date, price_cents
FROM prices_flagged
WHERE outlier_flag IS NULL;
GO

-- Validation 1: row counts at each step
SELECT 'Raw prices' AS step, COUNT(*) AS row_count FROM prices
UNION ALL
SELECT 'Flagged table', COUNT(*) FROM prices_flagged
UNION ALL
SELECT 'Extreme', COUNT(*) FROM prices_flagged WHERE outlier_flag = 'Extreme'
UNION ALL
SELECT 'Stale off-market', COUNT(*) FROM prices_flagged WHERE outlier_flag = 'Stale_off_market'
UNION ALL
SELECT 'Clean view', COUNT(*) FROM vw_prices_clean;

-- Validation 2: flagged rows by fuel (see notes.md)
SELECT fuel_type, outlier_flag, COUNT(*) AS rows_flagged
FROM prices_flagged
WHERE outlier_flag IS NOT NULL
GROUP BY fuel_type, outlier_flag
ORDER BY fuel_type, outlier_flag;

SELECT TOP 5 * FROM prices_flagged;
-- Fix 2 check A: Flag values and counts in prices_flagged
SELECT outlier_flag, COUNT(*) AS rows
FROM prices_flagged
GROUP BY outlier_flag;
-- Result: NULL 1,354,347 (clean), extreme 666, stale 3,222. Matches notes.md

-- Fix 2 check B: Flagged rows by fuel (extreme vs stale)
SELECT fuel_type,
	COUNT(*) AS total_rows,
	SUM(CASE WHEN outlier_flag = 'extreme' THEN 1 ELSE 0 END) AS extreme,
SUM(CASE WHEN outlier_flag = 'stale_off_market' THEN 1 ELSE 0 END) AS stale,
	SUM(CASE WHEN outlier_flag IS NOT NULL THEN 1 ELSE 0 END) AS total_flagged,
	CAST(100.0 * SUM(CASE WHEN outlier_flag IS NOT NULL THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS pct_flagged
FROM prices_flagged
GROUP BY fuel_type
ORDER BY pct_flagged DESC;

-- Result: 3,888 flagged (666 extreme + 3,222 stale; totals match). Stale is the main reason for every fuel (83% overall).
-- LPG: 1,997 flagged (1.80%): 1,536 stale and 461 extreme (69% of all extreme rows). All other fuels 0.20% or less. E85 none

