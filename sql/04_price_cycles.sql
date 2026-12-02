USE vic_fuel; 
GO

-- Task 1: Daily average U91 price, metro only
-- Business question: What did the average metro U91 price do day by day?


SELECT p.price_date, 
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
	COUNT(DISTINCT p.station_id) AS stations
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
GROUP BY p.price_date
ORDER BY p.price_date;

-- check for lowest spot 
SELECT TOP 1 p.price_date, 
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
	COUNT(DISTINCT p.station_id) AS stations
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
GROUP BY p.price_date
ORDER BY avg_price ASC;

-- Task 2: Charted Task 1 in Excel (images/04_u91_metro_daily_price.png).
-- No regular 6-week wave visible; the overall trend dominates

-- Task 3: Day-on-day change
-- Business question: How much does the metro U91 average move from one day to the next, and when are the biggest jumps?

WITH daily AS (
    SELECT p.price_date, 
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
	COUNT(DISTINCT p.station_id) AS stations
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
GROUP BY p.price_date
)
SELECT
    price_date,
    avg_price,
    LAG(avg_price) OVER (ORDER BY price_date) AS yesterday_price,
    avg_price - LAG(avg_price) OVER (ORDER BY price_date) AS daily_change
FROM daily
ORDER BY daily_change DESC;

-- Task 3b: Check the day of the week
WITH daily AS (
    SELECT p.price_date, 
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
	COUNT(DISTINCT p.station_id) AS stations
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
GROUP BY p.price_date
),
d2d_change AS (
SELECT
    price_date,
    avg_price,
    LAG(avg_price) OVER (ORDER BY price_date) AS yesterday_price,
    avg_price - LAG(avg_price) OVER (ORDER BY price_date) AS daily_change
FROM daily
)
SELECT DATENAME(WEEKDAY, price_date) AS weekday,
    CAST(AVG(daily_change) AS DECIMAL(5,2)) AS avg_daily_change,
    COUNT(daily_change) AS day_count,
    SUM(CASE WHEN daily_change > 2 THEN 1 ELSE 0 END) AS rise_over_2c
FROM d2d_change
GROUP BY DATENAME(WEEKDAY, price_date)
ORDER BY MIN(DATEPART(WEEKDAY, price_date))

-- Task 3c: Find the real missing days

WITH daily AS (
    SELECT p.price_date,
        CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
        COUNT(DISTINCT p.station_id) AS stations
    FROM vw_prices_clean p
    INNER JOIN vw_station_region r ON p.station_id = r.station_id
    WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
    GROUP BY p.price_date
),
gaps AS (
    SELECT price_date,
        LAG(price_date) OVER (ORDER BY price_date) AS prev_date,
        DATEDIFF(DAY, LAG(price_date) OVER (ORDER BY price_date), price_date) AS day_difference
    FROM daily
)
SELECT *
FROM gaps
WHERE day_difference > 1
ORDER BY price_date;

-- Result: missing days are 2 Jun, 18 Jun, 6 Aug. Matches 01 Check 1b
