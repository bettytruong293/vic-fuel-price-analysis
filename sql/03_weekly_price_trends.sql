/*
File: 03_weekly_price_trends.sql
Purpose: Weekly average price per fuel, and week-on-week change
Author: Betty Truong
*/


USE vic_fuel;
GO

-- Task 1: vw_prices_clean has 8 fuels. LNG, CNG and B20 already excluded, so no fuel filter needed
SELECT DISTINCT fuel_type FROM vw_prices_clean;

-- Task 2: Check DATETRUNC(iso_week) maps each date to its Monday week start
SELECT 
	price_date,
	DATETRUNC(iso_week, price_date) AS week_start
FROM vw_prices_clean
ORDER BY price_date;

-- Task 3-4: Weekly average price per fuel, with days in each week
-- (weeks under 7 days = first partial week or missing days, see notes.md)
SELECT
    DATETRUNC(iso_week, price_date) AS week_start,
    fuel_type,
    CAST(AVG(price_cents) AS DECIMAL(6,1)) AS avg_price,
    COUNT(DISTINCT price_date) AS days_in_week
FROM vw_prices_clean
GROUP BY fuel_type, DATETRUNC(iso_week, price_date)
ORDER BY fuel_type, week_start;

-- Task 5-6: Weekly average price per fuel with week-on-week change, saved as a view for Power BI
GO
CREATE OR ALTER VIEW vw_weekly_prices AS
WITH weekly AS (
SELECT
    DATETRUNC(iso_week, price_date) AS week_start,
    fuel_type,
    CAST(AVG(price_cents) AS DECIMAL(6,1)) AS avg_price,
    COUNT(DISTINCT price_date) AS days_in_week
FROM vw_prices_clean
GROUP BY fuel_type, DATETRUNC(iso_week, price_date)
) 
SELECT *,
    LAG(avg_price) OVER (PARTITION BY fuel_type ORDER BY week_start) AS prev_week_price,
    avg_price - LAG(avg_price) OVER (PARTITION BY fuel_type ORDER BY week_start) AS wow_change
FROM weekly;
GO

SELECT * FROM vw_weekly_prices
WHERE fuel_type = 'U91'
ORDER BY week_start;


-- Task 7: Find your first real finding
SELECT TOP 1 week_start, avg_price
FROM vw_weekly_prices
WHERE fuel_type = 'U91'
ORDER BY avg_price DESC;

SELECT TOP 1 week_start, avg_price
FROM vw_weekly_prices
WHERE fuel_type = 'U91'
ORDER BY avg_price ASC;

-- Result: U91 peaked at 252.0c (week of 23 Mar) and bottomed at 161.0c (week of 22 Jun),
-- a 91.0c (36%) drop in 13 weeks. Details in notes.md

-- Task 7b: Same check for diesel (DSL

SELECT TOP 1 week_start, avg_price
FROM vw_weekly_prices
WHERE fuel_type = 'DSL'
ORDER BY avg_price DESC;

SELECT TOP 1 week_start, avg_price
FROM vw_weekly_prices
WHERE fuel_type = 'DSL'
ORDER BY avg_price ASC;

-- Result: DSL peaked at 318.3c (week of 6 Apr) and bottomed at 183.3c (week of 29 Jun).
-- Both U91 and DSL rose again from July. Details in notes.md

-- Full diesel weekly series, to check the rise from July
SELECT * FROM vw_weekly_prices
WHERE fuel_type = 'DSL'
ORDER BY week_start;