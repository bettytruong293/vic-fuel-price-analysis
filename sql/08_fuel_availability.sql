USE vic_fuel; 
GO

-- Task 1: Unavailability by fuel
-- Business question: For each fuel, what percentage of station-days was it unavailable?
SELECT fuel_type,
	COUNT(*) AS station_days,
	SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END) AS unavailable_row,
	CAST(100.0 * SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices
WHERE fuel_type NOT IN ('LNG', 'CNG', 'B20')
GROUP BY fuel_type
ORDER BY pct_unavailable DESC;

-- Result: LPG unavailable 8.45% of station-days, E10 4.07%, other main fuels 2.0% to 2.6%, U91 lowest at 1.36%, E85 0.68%.
-- Total 38,377 unavailable rows; plus 701 from LNG/CNG/B20 = 39,078 (matches Check 3)

-- Task 1b: Is unavailability spread out or concentrated?

WITH unavailable_pct AS (
SELECT station_id,
	fuel_type,
	COUNT(*) AS station_days,
	SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END) AS unavailable_row,
	CAST(100.0 * SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices
WHERE fuel_type NOT IN ('LNG', 'CNG', 'B20')
GROUP BY station_id, fuel_type
) 
SELECT fuel_type,
	 CASE WHEN pct_unavailable = 0 THEN 'NEVER'
	 WHEN pct_unavailable < 50 THEN 'Sometimes' ELSE 'Mostly' END AS unavailable_frequency,
	 COUNT(*) AS stations,
	 SUM(unavailable_row) AS unavailable_rows
FROM unavailable_pct
GROUP BY fuel_type, CASE WHEN pct_unavailable = 0 THEN 'NEVER'
	 WHEN pct_unavailable < 50 THEN 'Sometimes' ELSE 'Mostly' END
ORDER BY fuel_type, unavailable_frequency;

-- Result: unavailability is concentrated. A few dozen "Mostly" stations per fuel (50%+ of days unavailable) cause 49% (U91)
-- to 78% (P95) of unavailable rows (LPG: 74 stations, 7,811 of 10,228). Likely stations that stopped selling a fuel but still
-- list it, so Task 1 overstates real stock-outs. U91 is most spread out (460 "Sometimes" stations)

-- Task 1c: the real stock-out rate

WITH unavailable_pct AS (
SELECT station_id,
	fuel_type,
	COUNT(*) AS station_days,
	SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END) AS unavailable_row,
	CAST(100.0 * SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices
WHERE fuel_type NOT IN ('LNG', 'CNG', 'B20')
GROUP BY station_id, fuel_type
) 
SELECT fuel_type,
	 COUNT(*) AS stations,
	 SUM(unavailable_row) AS unavailable_rows,
	 CAST(100.0 * SUM(unavailable_row) / SUM(station_days) AS DECIMAL(5,2)) AS real_pct_unavailable
FROM unavailable_pct
WHERE pct_unavailable < 50
GROUP BY fuel_type
ORDER BY real_pct_unavailable;

-- Result: real stock-out rate (excluding "Mostly" stations): LPG 2.14%, DSL 1.08%, E10 1.04%, others 0.57% to 0.88%, E85 0.20%.
-- Much lower than Task 1. LPG still highest (~3x U91). P95 lowest main fuel (0.57%)

-- Task 2: Metro vs regional
-- Question: Do stations run out more often in regional Victoria?

WITH unavailable_pct AS (
SELECT p.station_id,
	p.fuel_type,
	r.region,
	COUNT(*) AS station_days,
	SUM(CASE WHEN p.is_available = 0 THEN 1 ELSE 0 END) AS unavailable_row,
	CAST(100.0 * SUM(CASE WHEN p.is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
WHERE p.fuel_type NOT IN ('LNG', 'CNG', 'B20')
GROUP BY p.station_id, p.fuel_type, r.region
) 
SELECT fuel_type,
	region,
	 COUNT(*) AS stations,
	 SUM(unavailable_row) AS unavailable_rows,
	 CAST(100.0 * SUM(unavailable_row) / SUM(station_days) AS DECIMAL(5,2)) AS real_pct_unavailable
FROM unavailable_pct
WHERE pct_unavailable < 50
GROUP BY fuel_type, region
ORDER BY fuel_type, region;

-- Result: regional stations run out more often for every main fuel, 1.1x (PDSL) to 1.9x (U91, P98). U91 0.47% metro vs 0.88% regional.
-- Still rare except regional LPG (2.50%, ~1 day in 40). E85 reversed but only 19 regional stations (ignore)

-- Task 3: Which brands run out most?
-- question: For U91 in metro Melbourne, which brands have the highest real stock-out rate?
WITH unavailable_pct AS (
SELECT p.station_id,
	b.brand_name,
	COUNT(*) AS station_days,
	SUM(CASE WHEN p.is_available = 0 THEN 1 ELSE 0 END) AS unavailable_row,
	CAST(100.0 * SUM(CASE WHEN p.is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices p
INNER JOIN vw_station_region r ON p.station_id = r.station_id
INNER JOIN stations s ON s.station_id = p.station_id
INNER JOIN brands b ON b.brand_id = p.brand_id
WHERE r.region = 'Metro' AND p.fuel_type = 'U91'
GROUP BY p.station_id, r.region, b.brand_name
) 
SELECT brand_name,
	 COUNT(*) AS stations,
	 SUM(unavailable_row) AS unavailable_rows,
	 CAST(100.0 * SUM(unavailable_row) / SUM(station_days) AS DECIMAL(5,2)) AS real_pct_unavailable
FROM unavailable_pct
WHERE pct_unavailable < 50
GROUP BY brand_name
HAVING COUNT(*) >= 10
ORDER BY real_pct_unavailable DESC;

-- Result (metro U91, 10+ stations): real stock-out rate from 0.02% (EG Ampol) to 2.13% (Caltex, only 10 stations, 36 rows).
-- No clear discount vs major split (United 0.31%, U-Go 0.94%). Small counts, and depends on how often stations report
-- unavailability, so treat brand differences with caution

-- Task 4: Shortage days 
-- Question: Were there days when an unusual number of stations ran out at the same time?
WITH unavailable_pct AS (
SELECT station_id,
	fuel_type,
	CAST(100.0 * SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices
WHERE fuel_type NOT IN ('LNG', 'CNG', 'B20')
GROUP BY station_id, fuel_type
) 
SELECT TOP 10 
	p.price_date,
	p.fuel_type, 
	SUM(CASE WHEN p.is_available = 0 THEN 1 ELSE 0 END) AS stations_unavailable
FROM prices p
INNER JOIN unavailable_pct u ON p.station_id = u.station_id 
	AND p.fuel_type = u.fuel_type
WHERE pct_unavailable < 50
GROUP BY p.price_date, p.fuel_type
ORDER BY stations_unavailable DESC;

-- Result: top 10 shortage days are all diesel (DSL/PDSL), 17 Mar to 2 Apr. Peak 61 stations out of PDSL (29 Mar), 54 out of DSL (2 Apr).
-- Normal is ~11 diesel stations/day, so ~4 to 5x normal. Same period as the price peak (03, 04). Cause not in data

-- Task 4b: Diesel shortage over the whole period

WITH unavailable_pct AS (
SELECT station_id,
	fuel_type,
	CAST(100.0 * SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices
WHERE fuel_type NOT IN ('LNG', 'CNG', 'B20')
GROUP BY station_id, fuel_type
),
diesel_price AS (
    SELECT price_date,
        CAST(AVG(price_cents) AS DECIMAL(6,1)) AS avg_price
    FROM vw_prices_clean
    WHERE fuel_type = 'DSL'
    GROUP BY price_date
)
SELECT 
	p.price_date,
	SUM(CASE WHEN p.is_available = 0 THEN 1 ELSE 0 END) AS stations_unavailable,
	d.avg_price
FROM prices p
INNER JOIN unavailable_pct u ON p.station_id = u.station_id 
	AND p.fuel_type = u.fuel_type
INNER JOIN diesel_price d ON p.price_date = d.price_date
WHERE u.pct_unavailable < 50 AND p.fuel_type = 'DSL'
GROUP BY p.price_date, d.avg_price
ORDER BY p.price_date;

-- Result: diesel shortage already underway at the start of the data (~40 to 55 stations/day, 17 Mar), eased through April
-- (~10/day by late Apr), then stayed low. Diesel price peaked ~mid-Apr (~2 weeks after the worst shortage), then fell to early Jul

-- Task 5:  Availability per station, fuel and day, with the "Mostly" flag, saved as a view for Power BI (page 4)
GO
CREATE OR ALTER VIEW vw_availability AS
WITH station_pct AS (
SELECT station_id,
	fuel_type,
	COUNT(*) AS station_days,
	SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END) AS unavailable_row,
	CAST(100.0 * SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END)/ COUNT(*) AS DECIMAL(5,2)) AS pct_unavailable
FROM prices
WHERE fuel_type NOT IN ('LNG', 'CNG', 'B20')
GROUP BY station_id, fuel_type
)
SELECT
	p.station_id,
	p.fuel_type,
	p.price_date,
	p.is_available,
	CASE WHEN s.pct_unavailable >= 50 THEN 1 ELSE 0 END AS is_mostly
FROM prices p
INNER JOIN station_pct s
ON p.station_id = s.station_id AND p.fuel_type = s.fuel_type
WHERE p.fuel_type NOT IN ('LNG', 'CNG', 'B20');
GO

SELECT COUNT(*) FROM vw_availability;                       -- 1,396,612
SELECT COUNT(*) FROM (
    SELECT DISTINCT station_id, fuel_type FROM vw_availability WHERE is_mostly = 1
) x;

-- Result: 1,396,612 rows. 332 of 7,814 station-fuel combinations flagged "Mostly" (29,160 rows, ~89% unavailable).
-- Real stock-out rate (is_mostly = 0) matches Task 1c

-- Task 6: Follow-up to task 4. How many diesel stations out of stock were orphan stations?
-- (Uses vw_avaialbility from task 5)
WITH out_regional AS 
(SELECT price_date,
	SUM(CASE WHEN is_available = 0 THEN 1 ELSE 0 END) AS total_out,
	SUM(CASE WHEN is_available = 0 AND r.region = 'Metro' THEN 1 ELSE 0 END) AS metro_out,
	SUM(CASE WHEN is_available = 0 AND r.region = 'Regional' THEN 1 ELSE 0 END) AS regional_out,
	SUM(CASE WHEN is_available = 0 AND r.station_id IS NULL THEN 1 ELSE 0 END) AS orphan_out
FROM vw_availability a
LEFT JOIN vw_station_region r
ON a.station_id = r.station_id
WHERE fuel_type = 'DSL' AND  is_mostly = 0
GROUP BY price_date)
SELECT
    CASE WHEN price_date <= '2026-04-02' THEN '1 Shortage (17 Mar to 2 Apr)'
         ELSE '2 Rest of period' END AS period,
    COUNT(*) AS days,
    CAST(AVG(1.0 * metro_out) AS DECIMAL(5,1)) AS avg_metro_out,
    CAST(AVG(1.0 * regional_out) AS DECIMAL(5,1)) AS avg_regional_out,
    CAST(AVG(1.0 * orphan_out) AS DECIMAL(5,1)) AS avg_orphan_out
FROM out_regional
GROUP BY CASE WHEN price_date <= '2026-04-02' THEN '1 Shortage (17 Mar to 2 Apr)'
              ELSE '2 Rest of period' END
ORDER BY period;

-- Result: diesel shortage (17 Mar to 2 Apr, 17 days) vs rest of period (175 days), avg stations out per day:
--   metro 10.8 vs 2.1 (~5x), regional 31.8 vs 4.8 (~6.6x), orphan 2.9 vs 0.7.
-- Regional made up ~70% of stations out; ~4.9% of regional diesel stations out per day vs ~2.6% metro.
-- Orphans (closed stations) don't explain the spike