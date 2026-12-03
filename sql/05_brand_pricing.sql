USE vic_fuel; 
GO
-- Task 1: U91 price by brand, metro only
SELECT b.brand_name,
	COUNT(DISTINCT s.station_id) AS stations,
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price
FROM vw_prices_clean p
JOIN vw_station_region r ON p.station_id = r.station_id
JOIN stations s ON s.station_id = r.station_id
JOIN brands b ON b.brand_id = s.brand_id
WHERE fuel_type = 'U91' AND r.region = 'Metro'
GROUP BY b.brand_name
HAVING COUNT(DISTINCT s.station_id) >= 10
ORDER BY avg_price ASC;


-- Result: 13 brands with 10+ metro stations. U91 ranges from 186.7c (Metro Petroleum) to 197.8c (EG Ampol), an 11.0c gap,
-- more than double the metro vs regional gap (4.8c). Discount chains (Metro Petroleum, U-Go, Liberty, United) 186.7c to 192.3c;
-- major brands within 3c of each other (194.8c to 197.8c). Apco and Eagle Group drop out (under 10 metro stations)

-- Task 2: Cents above or below the market
WITH daily AS (
    SELECT p.price_date, 
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
	COUNT(DISTINCT p.station_id) AS stations
FROM vw_prices_clean p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
GROUP BY p.price_date
),
priced AS (
SELECT
        b.brand_name,
        p.station_id,
        p.price_date,
        p.price_cents,
        d.avg_price,
        p.price_cents - d.avg_price AS diff_from_market
    FROM vw_prices_clean p
    INNER JOIN vw_station_region r ON p.station_id = r.station_id
    INNER JOIN stations s ON p.station_id = s.station_id
    INNER JOIN brands b ON s.brand_id = b.brand_id
    INNER JOIN daily d ON p.price_date = d.price_date
    WHERE p.fuel_type = 'U91' AND r.region = 'Metro'
)
SELECT 
    brand_name,
    COUNT(DISTINCT station_id) AS stations,
    CAST(AVG(diff_from_market) AS DECIMAL(6,1)) AS avg_diff
FROM priced
GROUP BY brand_name
HAVING COUNT(DISTINCT station_id) >= 10
ORDER BY avg_diff;

-- Result: compared with the same day's metro U91 average, brands range from -8.1c (Metro Petroleum) to +2.9c (Caltex), an 11.0c spread.
-- Discount chains below market (Metro Petroleum, U-Go, Liberty, United); Reddy Express and On The Run at market; majors +0.9c to +2.9c.
-- Ranking matches Task 1, so timing didn't distort it. About $5.50 per 50 L tank between cheapest and most expensive brand

--Task 3: The 07 follow-up
-- Question: In metro only, do brands that change price more often still charge less?
WITH price_history AS (
    SELECT
        p.station_id,
        p.fuel_type,
        p.price_date,
        p.price_cents,
        LAG(price_cents) OVER (
            PARTITION BY p.station_id, p.fuel_type
            ORDER BY p.price_date
        ) AS prev_price
    FROM vw_prices_clean p
    INNER JOIN vw_station_region r ON p.station_id = r.station_id
    WHERE r.region = 'Metro' AND p.fuel_type = 'U91'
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

-- Result (metro only, 13 brands): Frequent (44%+, 8 brands) 194.1c vs Less frequent (5 brands) 194.8c, a 0.7c gap
-- (6.5c statewide in 07). The 07 link was mostly location. Cheapest brand (Metro Petroleum, -8.1c) changes least (36.3%);
-- Reddy Express changes most (81.6%) but sits at market (-0.5c)

-- Task 4 : Which brands sell E10?
SELECT b.brand_name,
	COUNT(DISTINCT s.station_id) AS stations,
	CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price
FROM vw_prices_clean p
JOIN vw_station_region r ON p.station_id = r.station_id
JOIN stations s ON s.station_id = r.station_id
JOIN brands b ON b.brand_id = s.brand_id
WHERE fuel_type = 'E10' AND r.region = 'Metro'
GROUP BY b.brand_name
ORDER BY stations DESC;

-- Result: metro E10 is mostly 7-Eleven (88 stations) and United (67), ~60% of E10 stations. Reddy Express, BP (1) and EG Ampol
-- barely sell E10. Likely explains E10's different restoration pattern in 04. Ampol E10 233.6c (5 stations) looks odd, to check