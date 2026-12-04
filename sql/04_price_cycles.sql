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

-- Task 4: Find the peaks and troughs
-- Business question: On which days did the metro U91 average hit a high point (peak) or a low point (trough)?
WITH daily AS (
    SELECT p.price_date,
        CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
        COUNT(DISTINCT p.station_id) AS stations
    FROM vw_prices_clean p
    INNER JOIN vw_station_region r ON p.station_id = r.station_id
    WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
    GROUP BY p.price_date
),
neighbors AS (
SELECT price_date,
    avg_price,
    LAG(avg_price) OVER (ORDER BY price_date) AS prev_price,
    LEAD(avg_price) OVER (ORDER BY price_date) AS tomorrow_price
FROM daily),
labelled  AS(
SELECT price_date,
    avg_price,
    prev_price,
    tomorrow_price,
    CASE WHEN avg_price > prev_price AND avg_price > tomorrow_price THEN 'Peak'
    WHEN avg_price < prev_price AND avg_price < tomorrow_price THEN 'Trough' ELSE NULL END AS turning_point
FROM neighbors
)
SELECT *
FROM labelled
WHERE turning_point IS NOT NULL
ORDER BY price_date;

-- Result: 35 turning points (one every ~5.5 days). A clean 6-week cycle would give ~8, so most are
-- tiny wiggles (<1c, e.g. 6 to 10 Jul). Real ones match the chart: peak 31 Mar (259.0c),
-- mid-May jump (178.0c to 187.2c), low 1 Jul (152.4c), peak 7 Aug (209.3c)

-- Task 5: Find the real price jumps (restorations)

WITH daily AS (
    SELECT p.price_date, 
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
	COUNT(DISTINCT p.station_id) AS stations
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
GROUP BY p.price_date
),
daily_change AS(
SELECT
    price_date,
    avg_price,
    LAG(avg_price) OVER (ORDER BY price_date) AS yesterday_price,
    avg_price - LAG(avg_price) OVER (ORDER BY price_date) AS daily_change
FROM daily),
rises AS (
SELECT 
    price_date,
    avg_price,
    yesterday_price,
    daily_change,
    CASE WHEN daily_change > 2 THEN 1 ELSE 0 END AS is_rise
FROM daily_change
),
starts AS (
SELECT price_date,
    daily_change,
    is_rise, 
    LAG(is_rise) OVER (ORDER BY price_date) AS prev_is_rise,
    CASE WHEN is_rise = 1 AND LAG(is_rise) OVER (ORDER BY price_date) = 0 THEN 1 ELSE 0 END AS is_start
FROM rises),
numbered AS(
SELECT price_date,
    daily_change,
    is_rise, 
    prev_is_rise,
    SUM(is_start) OVER (ORDER BY price_date) AS restoration_id
FROM starts
),
restorations AS (
SELECT MIN(price_date) AS start_date,
    MAX(price_date) AS end_date,
    COUNT(*) AS rise_days,
    SUM(daily_change) AS total_rise
FROM numbered
WHERE is_rise = 1
GROUP BY restoration_id)
SELECT start_date,
    LAG(start_date) OVER (ORDER BY start_date) AS prev_start,
    DATEDIFF(DAY, LAG(start_date) OVER (ORDER BY start_date), start_date) AS days_since_last
FROM restorations
WHERE total_rise >= 8 -- remove this line to see all 14 restorations
;

-- Result (big only, total_rise >= 8): 5 restorations. Gaps 58, 46, 33, 43 days, average 45 days (~6.4 weeks),
-- close to ACCC 2025 (~6 weeks) but irregular. Biggest: +18.7c over 16 to 20 Sep
-- Without the filter (all 14 restorations): gaps of 46 to 49 days while prices fell (Apr to Jun);
-- weekly from 20 Aug to 16 Sep (7, 7, 7, 6 days) while prices rose

-- Task 6: Do the other petrol fuels jump on the same days?

WITH daily AS (
    SELECT p.price_date, 
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
	COUNT(DISTINCT p.station_id) AS stations
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type = 'P98' AND r.region = 'Metro'
GROUP BY p.price_date
),
daily_change AS(
SELECT
    price_date,
    avg_price,
    LAG(avg_price) OVER (ORDER BY price_date) AS yesterday_price,
    avg_price - LAG(avg_price) OVER (ORDER BY price_date) AS daily_change
FROM daily),
rises AS (
SELECT 
    price_date,
    avg_price,
    yesterday_price,
    daily_change,
    CASE WHEN daily_change > 2 THEN 1 ELSE 0 END AS is_rise
FROM daily_change
),
starts AS (
SELECT price_date,
    daily_change,
    is_rise, 
    LAG(is_rise) OVER (ORDER BY price_date) AS prev_is_rise,
    CASE WHEN is_rise = 1 AND LAG(is_rise) OVER (ORDER BY price_date) = 0 THEN 1 ELSE 0 END AS is_start
FROM rises),
numbered AS(
SELECT price_date,
    daily_change,
    is_rise, 
    prev_is_rise,
    SUM(is_start) OVER (ORDER BY price_date) AS restoration_id
FROM starts
),
restorations AS (
SELECT MIN(price_date) AS start_date,
    MAX(price_date) AS end_date,
    COUNT(*) AS rise_days,
    SUM(daily_change) AS total_rise
FROM numbered
WHERE is_rise = 1
GROUP BY restoration_id)
SELECT start_date,
    LAG(start_date) OVER (ORDER BY start_date) AS prev_start,
    DATEDIFF(DAY, LAG(start_date) OVER (ORDER BY start_date), start_date) AS days_since_last,
    total_rise
FROM restorations
WHERE total_rise >= 8;

-- Task 6: Big restorations (8c+) for other petrol fuels. Change fuel_type in the daily CTE to rerun
-- Result:
--   U91, P95, P98: identical start dates (20 Mar, 17 May, 2 Jul, 4 Aug, 16 Sep; gaps 58, 46, 33, 43 days).
--     Similar sizes (within ~0.5c), except 16 Sep: U91 +18.7c vs P95 +11.7c, P98 +11.3c
--   E10: 4 Aug, 27 Aug, 3 Sep, 10 Sep, 17 Sep (weekly from late Aug). Fewer stations (262 metro), may reflect a few brands

-- Task 7: 
GO
CREATE OR ALTER VIEW vw_restorations AS
WITH daily AS (
    SELECT p.price_date, 
    p.fuel_type,
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type IN ('U91', 'P95', 'P98', 'E10') AND r.region = 'Metro'
GROUP BY p.price_date, p.fuel_type
),
changes AS (
SELECT price_date,
    fuel_type,
    avg_price - LAG(avg_price) OVER (PARTITION BY fuel_type ORDER BY price_date) AS daily_change
FROM daily),
rises AS (
SELECT 
    price_date,
    fuel_type,
    daily_change,
    CASE WHEN daily_change > 2 THEN 1 ELSE 0 END AS is_rise
FROM changes
),
starts AS (
SELECT price_date,
    fuel_type,
    daily_change,
    is_rise, 
    LAG(is_rise) OVER (ORDER BY price_date) AS prev_is_rise,
    CASE WHEN is_rise = 1 AND LAG(is_rise) OVER (PARTITION BY fuel_type ORDER BY price_date) = 0 THEN 1 ELSE 0 END AS is_start
FROM rises),
numbered AS(
SELECT price_date,
    fuel_type,
    daily_change,
    is_rise, 
    prev_is_rise,
    SUM(is_start) OVER (PARTITION BY fuel_type ORDER BY price_date) AS restoration_id
FROM starts
),
restorations AS (
SELECT fuel_type,
    MIN(price_date) AS start_date,
    MAX(price_date) AS end_date,
    COUNT(*) AS rise_days,
    SUM(daily_change) AS total_rise
FROM numbered
WHERE is_rise = 1
GROUP BY fuel_type, restoration_id),
big AS (
SELECT fuel_type, start_date,
    DATEDIFF(DAY,
    LAG(start_date) OVER (PARTITION BY fuel_type ORDER BY start_date),
    start_date) AS days_since_prev_big
FROM restorations
WHERE total_rise >= 8)
SELECT r.fuel_type, r.start_date, r.end_date, r.rise_days, r.total_rise,
    CASE WHEN r.total_rise >= 8 THEN 1 ELSE 0 END AS is_big,
    b.days_since_prev_big
FROM restorations r
LEFT JOIN big b ON r.fuel_type = b.fuel_type AND r.start_date = b.start_date
;
GO

SELECT * FROM vw_restorations
WHERE fuel_type = 'U91' AND is_big = 1
ORDER BY start_date;

-- Result: 59 restorations across U91, E10, P95, P98 (metro). U91 matches Task 5 (14 restorations; big gaps 58, 46, 33, 43)