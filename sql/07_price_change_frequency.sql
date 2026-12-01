-- Task 1
-- Business question: For each fuel, how often do stations change their price from one day to the next?
USE vic_fuel;
GO

WITH price_history AS (
    SELECT
        station_id,
        fuel_type,
        price_date,
        price_cents,
        LAG(price_cents) OVER (
            PARTITION BY station_id, fuel_type
            ORDER BY price_date
        ) AS prev_price
    FROM vw_prices_clean
    WHERE price_cents IS NOT NULL
)
SELECT
    fuel_type,
    COUNT(*) AS days_compared,
    SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END) AS days_changed,
    CAST(100.0 * SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END)
        / COUNT(*) AS DECIMAL(4,1)) AS pct_changed
FROM price_history
WHERE prev_price IS NOT NULL
GROUP BY fuel_type
ORDER BY pct_changed DESC;

-- Result: petrol and diesel change price on 45.8% to 51.0% of days (about every second day).
-- LPG 4.9% and E85 4.4% (about once every 3 weeks). Matches 4i within 0.1%, so cleaning didn't distort this


-- Task 2:
-- Business question: Do some brands change their U91 price more often than others?
-- Task 2b: Show only brands with enough stations

WITH price_history AS (
    SELECT
        station_id,
        fuel_type,
        price_date,
        price_cents,
        LAG(price_cents) OVER (
            PARTITION BY station_id, fuel_type
            ORDER BY price_date
        ) AS prev_price
    FROM vw_prices_clean
    WHERE price_cents IS NOT NULL AND fuel_type = 'U91'
)
SELECT
    b.brand_name,
    COUNT(DISTINCT p.station_id) AS stations,
    COUNT(*) AS days_compared,
    SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END) AS days_changed,
    CAST(100.0 * SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END)
        / COUNT(*) AS DECIMAL(4,1)) AS pct_changed
FROM price_history p
JOIN stations s ON p.station_id = s.station_id
JOIN brands b ON b.brand_id = s.brand_id
WHERE p.prev_price IS NOT NULL
GROUP BY b.brand_name
HAVING COUNT(DISTINCT p.station_id) >= 10
ORDER BY pct_changed DESC;

-- Result: 19 brands with 10+ stations. U91 price change frequency ranges from 82.4% (Reddy Express)
-- to 14.4% (Eagle Group). Size doesn't explain it: BP (287 stations) 40.0%, Reddy Express (192) 82.4%

-- Task 3: Do brands that change price more often charge more or less on average? (U91, 10+ stations)


WITH price_history AS (
    SELECT
        station_id,
        fuel_type,
        price_date,
        price_cents,
        LAG(price_cents) OVER (
            PARTITION BY station_id, fuel_type
            ORDER BY price_date
        ) AS prev_price
    FROM vw_prices_clean
    WHERE price_cents IS NOT NULL AND fuel_type = 'U91'
),
brand_stats AS (
SELECT
    b.brand_name,
    COUNT(DISTINCT p.station_id) AS stations,
    COUNT(*) AS days_compared,
    SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END) AS days_changed,
    CAST(100.0 * SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END)
        / COUNT(*) AS DECIMAL(4,1)) AS pct_changed,
    CAST(AVG(price_cents) AS DECIMAL(4,1)) AS avg_price
FROM price_history p
JOIN stations s ON p.station_id = s.station_id
JOIN brands b ON b.brand_id = s.brand_id
WHERE p.prev_price IS NOT NULL
GROUP BY b.brand_name
HAVING COUNT(DISTINCT p.station_id) >= 10
)
SELECT
    CASE WHEN pct_changed >= 44 THEN 'Frequent' ELSE 'Less frequent' END AS frequently_changed,
    COUNT(*) AS brands,
    CAST(AVG(avg_price) AS DECIMAL(4,1)) AS avg_price
FROM brand_stats
GROUP BY CASE WHEN pct_changed >= 44 THEN 'Frequent' ELSE 'Less frequent' END;

-- Result: mixed, but brands that change price more often (44.6%+) average ~194c vs ~199c for the rest (~5c cheaper).
-- Exceptions: Metro (191.5c) and Eagle Group (192.4c) change rarely but are cheap. Location may explain both (test in 06)