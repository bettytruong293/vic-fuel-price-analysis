/*
File: 01_data_quality.sql
Purpose: Audit the fuel price data for gaps, errors and mismatches before analysis
Author: Betty Truong
*/
USE vic_fuel;
GO

-- Check 1: Date coverage
SELECT
    MIN(price_date) AS first_date,
    MAX(price_date) AS last_date,
    COUNT(DISTINCT price_date) AS days_with_data,
    DATEDIFF(DAY, MIN(price_date), MAX(price_date)) + 1 AS days_in_range
FROM prices;

-- Check 1b: Which dates are missing?
WITH dates AS (
    SELECT DISTINCT price_date
    FROM prices
),
date_gaps AS (
    SELECT
        price_date,
        LEAD(price_date) OVER (ORDER BY price_date) AS next_date
    FROM dates
)
SELECT
    price_date AS last_date_before_gap,
    next_date  AS first_date_after_gap,
    DATEDIFF(DAY, price_date, next_date) - 1 AS days_missing
FROM date_gaps
WHERE DATEDIFF(DAY, price_date, next_date) > 1;

-- Result: missing days are 2026-06-02, 2026-06-18, 2026-08-06

-- Check 2: Rows per day
WITH daily AS (
    SELECT
        price_date,
        COUNT(*) AS num_of_rows,
        COUNT(DISTINCT station_id) AS num_of_stations
    FROM prices
    GROUP BY price_date
)
SELECT
    AVG(num_of_rows * 1.0)     AS avg_rows,
    MIN(num_of_rows)           AS min_rows,
    MAX(num_of_rows)           AS max_rows,
    AVG(num_of_stations * 1.0) AS avg_stations,
    MIN(num_of_stations)       AS min_stations,
    MAX(num_of_stations)       AS max_stations
FROM daily;

-- Check 3: Missing prices vs availability
SELECT
    is_available,
    COUNT(*) AS total_rows,
    SUM(CASE WHEN price_cents IS NULL THEN 1 ELSE 0 END) AS no_price,
    SUM(CASE WHEN price_cents IS NOT NULL THEN 1 ELSE 0 END) AS has_price
FROM prices
GROUP BY is_available;

/* =========================================================
   Check 4: UNREALISTIC PRICES
   Goal: find prices that can't be right (typos, placeholders,
   stale prices) before they distort averages.
   ========================================================= */


-- Check 4a: Price range per fuel type
SELECT
    fuel_type,
    COUNT(*)                               AS num_prices,
    MIN(price_cents)                       AS min_price,
    MAX(price_cents)                       AS max_price,
    CAST(AVG(price_cents) AS DECIMAL(6,1)) AS avg_price
FROM prices
WHERE price_cents IS NOT NULL
GROUP BY fuel_type
ORDER BY fuel_type;


-- Check 4c: How many rows each threshold would flag
-- Compares each price with the same fuel's average on the same day,
-- so the price cycle and longer-term trends don't distort the comparison
WITH price_with_avg AS (
    SELECT
        fuel_type,
        price_cents,
        AVG(price_cents) OVER (PARTITION BY fuel_type, price_date) AS fuel_day_avg
    FROM prices
    WHERE price_cents IS NOT NULL
)
SELECT
    fuel_type,
    COUNT(*) AS total_rows,
    SUM(CASE WHEN ABS(price_cents - fuel_day_avg) > fuel_day_avg * 0.2 THEN 1 ELSE 0 END) AS over_20pct,
    SUM(CASE WHEN ABS(price_cents - fuel_day_avg) > fuel_day_avg * 0.3 THEN 1 ELSE 0 END) AS over_30pct,
    SUM(CASE WHEN ABS(price_cents - fuel_day_avg) > fuel_day_avg * 0.4 THEN 1 ELSE 0 END) AS over_40pct,
    SUM(CASE WHEN ABS(price_cents - fuel_day_avg) > fuel_day_avg * 0.5 THEN 1 ELSE 0 END) AS over_50pct
FROM price_with_avg
GROUP BY fuel_type;
-- Finding: no clear cut-off; under 1% flagged for main fuels, LPG higher, LNG too small to judge


-- Check 4d: Inspect the most extreme prices (U91 example)
-- Uses the median instead of the average: outliers like 9999 were inflating the daily average
WITH price_with_median AS (
    SELECT
        p.price_date,
        p.station_id,
        s.station_name,
        s.address,
        p.fuel_type,
        p.price_cents,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY p.price_cents)
            OVER (PARTITION BY p.fuel_type, p.price_date) AS fuel_day_median
    FROM prices p
    LEFT JOIN stations s ON p.station_id = s.station_id
    WHERE p.price_cents IS NOT NULL
)
SELECT
    *,
    CAST(price_cents / fuel_day_median AS DECIMAL(5,2)) AS ratio_to_median
FROM price_with_median
WHERE fuel_type = 'U91'
  AND ABS(price_cents - fuel_day_median) > fuel_day_median * 0.5
ORDER BY station_id, price_date;
-- Finding: 4 patterns - digit typos (19.9, 1799), 9999 placeholder,
-- stale flat prices (300, 280, 369.9), remote premium (Eildon marina 259.9)


-- Check 4e: Station/fuel combinations whose price never changes
SELECT
    p.station_id,
    s.station_name,
    p.fuel_type,
    COUNT(*)                      AS days_reported,
    COUNT(DISTINCT p.price_cents) AS distinct_prices,
    MIN(p.price_cents)            AS price
FROM prices p
LEFT JOIN stations s ON p.station_id = s.station_id
WHERE p.price_cents IS NOT NULL
GROUP BY p.station_id, s.station_name, p.fuel_type
HAVING COUNT(DISTINCT p.price_cents) = 1
   AND COUNT(*) >= 30
ORDER BY days_reported DESC;


-- Check 4f: Impact of the final outlier rule
-- Rule: exclude prices <50% or >200% of same-day fuel median (extreme),
-- and prices unchanged for 30+ days AND >30% from the median (stale, off-market).
-- Only available prices; LNG excluded (246 rows, too few stations).

-- Note: 4f's stale rule only caught stations with one price for the whole period (1,517 rows).
-- Fix 2 in 02_data_cleaning.sql uses a stricter version (any 30+ day stretch): 3,888 rows.

WITH with_median AS (
    SELECT
        price_date,
        station_id,
        fuel_type,
        price_cents,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price_cents)
            OVER (PARTITION BY fuel_type, price_date) AS fuel_day_median
    FROM prices
    WHERE is_available = 1
      AND fuel_type <> 'LNG'
),
flag_extreme AS (
    SELECT
        *,
        CASE WHEN price_cents < fuel_day_median * 0.5
               OR price_cents > fuel_day_median * 2.0
             THEN 1 ELSE 0 END AS is_extreme
    FROM with_median
),
flag_stale AS (
    SELECT
        *,
        -- Stale = one unchanged price over 30+ days (ignoring extreme rows, so one typo can't hide it)
        CASE WHEN MIN(CASE WHEN is_extreme = 0 THEN price_cents END) OVER (PARTITION BY station_id, fuel_type)
                = MAX(CASE WHEN is_extreme = 0 THEN price_cents END) OVER (PARTITION BY station_id, fuel_type)
              AND SUM(1 - is_extreme) OVER (PARTITION BY station_id, fuel_type) >= 30
             THEN 1 ELSE 0 END AS is_stale
    FROM flag_extreme
)
SELECT
    fuel_type,
    COUNT(*) AS total_rows,
    SUM(is_extreme) AS extreme_rows,
    SUM(CASE WHEN is_stale = 1 AND ABS(price_cents / fuel_day_median - 1) > 0.3 THEN 1 ELSE 0 END) AS stale_offmarket_rows,
    SUM(CASE WHEN is_extreme = 1
               OR (is_stale = 1 AND ABS(price_cents / fuel_day_median - 1) > 0.3)
             THEN 1 ELSE 0 END) AS excluded_rows,
    CAST(SUM(CASE WHEN is_extreme = 1
                    OR (is_stale = 1 AND ABS(price_cents / fuel_day_median - 1) > 0.3)
                  THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS pct_excluded
FROM flag_stale
GROUP BY fuel_type
ORDER BY pct_excluded DESC;
-- For the overall total: remove fuel_type from SELECT and remove GROUP BY / ORDER BY


-- Check 4g: Are "stale" LPG prices real or off-market?
-- The first stale rule (unchanged 30+ days only) removed 7% of LPG, so checked distance from market
-- (Replace the final SELECT of Check 4f with this, keeping the same CTEs above it)
/*
SELECT
    CASE
        WHEN price_cents / fuel_day_median BETWEEN 0.9 AND 1.1 THEN 'a. within 10% of median'
        WHEN price_cents / fuel_day_median BETWEEN 0.7 AND 1.3 THEN 'b. 10-30% from median'
        ELSE 'c. more than 30% from median'
    END AS distance_from_market,
    COUNT(*) AS stale_rows,
    COUNT(DISTINCT station_id) AS stations
FROM flag_stale
WHERE fuel_type = 'LPG'
  AND is_stale = 1
GROUP BY
    CASE
        WHEN price_cents / fuel_day_median BETWEEN 0.9 AND 1.1 THEN 'a. within 10% of median'
        WHEN price_cents / fuel_day_median BETWEEN 0.7 AND 1.3 THEN 'b. 10-30% from median'
        ELSE 'c. more than 30% from median'
    END
ORDER BY distance_from_market;
*/
-- Finding: 863 rows within 10%, 5,914 within 10-30%, 607 more than 30% away.
-- LPG changes price less often than petrol, so most unchanged LPG prices are real.
-- Refined rule: only exclude stale prices that are also >30% from the median.

-- Check 4h: Compare stale off-market stations with others in the same postcode
WITH station_prices AS (
    SELECT
        p.station_id,
        s.station_name,
        RIGHT(s.address, 4) AS postcode,
        p.fuel_type,
        AVG(p.price_cents) AS avg_price
    FROM prices p
    JOIN stations s ON p.station_id = s.station_id
    WHERE p.is_available = 1
      AND p.price_date >= DATEADD(DAY, -30, (SELECT MAX(price_date) FROM prices))
    GROUP BY p.station_id, s.station_name, RIGHT(s.address, 4), p.fuel_type
)
SELECT *
FROM station_prices
WHERE postcode IN ('3860', '3713', '3021', '3195')   -- Maffra, Eildon, St Albans, Braeside
  AND fuel_type = 'U91'
ORDER BY postcode, avg_price;

-- Check 4i: Price change frequency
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
    FROM prices
    WHERE price_cents IS NOT NULL
)
SELECT
    fuel_type,
    COUNT(*) AS days_compared,
    SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END) AS days_changed,
    ROUND(100.0 * SUM(CASE WHEN price_cents <> prev_price THEN 1 ELSE 0 END)
        / COUNT(*),1) AS pct_changed
FROM price_history
WHERE prev_price IS NOT NULL
GROUP BY fuel_type
ORDER BY pct_changed DESC;

-- Check 4i follow-up: rows with no price for CNG, B20, LNG
SELECT fuel_type, COUNT(*) AS total_rows, COUNT(price_cents) AS rows_with_price
FROM prices
WHERE fuel_type IN ('CNG', 'B20', 'LNG')
GROUP BY fuel_type;

-- Check 5: Duplicate rows (same station, fuel and date)
SELECT
    station_id,
    fuel_type,
    price_date,
    COUNT(*) AS copies
FROM prices
GROUP BY station_id, fuel_type, price_date
HAVING COUNT(*) > 1;
-- Finding: 0 rows returned. No duplicates; each station/fuel has one row per day.

-- Check 6: Orphan stations (station_id in prices but not in stations)
SELECT
    p.station_id,
    MIN(p.price_date) AS first_date,
    MAX(p.price_date) AS last_date,
    COUNT(*) AS price_rows
FROM prices p
LEFT JOIN stations s
    ON p.station_id = s.station_id
WHERE s.station_id IS NULL
GROUP BY p.station_id;

-- Check 6b: How many price rows belong to orphan stations?
SELECT
    COUNT(DISTINCT p.station_id) AS orphan_stations,
    COUNT(*)                     AS orphan_rows,
    CAST(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM prices) AS DECIMAL(5,2)) AS pct_of_all_rows
FROM prices p
LEFT JOIN stations s
    ON p.station_id = s.station_id
WHERE s.station_id IS NULL;

-- Check 7: Brand Mismatch
SELECT TOP 5 *
FROM stations;

SELECT TOP 5 *
FROM brands;

SELECT s.brand_id,
    COUNT(*) AS station_count
FROM stations s
LEFT JOIN brands b 
    ON s.brand_id = b.brand_id
WHERE b.brand_id IS NULL
GROUP BY s.brand_id;

-- Check 8: Fuel Type Coverage
-- Check 8a: Missing fuel type
select TOP 5 *
FROM prices;

SELECT TOP 5 *
FROM fuel_types;

SELECT p.fuel_type
FROM prices p
LEFT JOIN fuel_types f
    ON p.fuel_type = f.fuel_type
WHERE f.fuel_type IS NULL
GROUP BY p.fuel_type;

-- Check 8b: Coverage
SELECT p.fuel_type,
    COUNT(DISTINCT p.station_id) AS stations,
    COUNT(*) AS price_row
FROM prices p
JOIN fuel_types f
    ON p.fuel_type = f.fuel_type
GROUP BY p.fuel_type
ORDER BY stations DESC;

-- Check 9: Duplicate stations (same coordinates listed more than once)
-- Found during 06: some addresses appeared twice with different spelling (e.g. "Road" vs "RD").
-- Coordinates used instead of address text, because spelling varies

SELECT latitude, longitude,
    COUNT(*) AS total,
    STRING_AGG(address, ' | ') AS addresses
FROM stations
GROUP BY latitude, longitude
HAVING COUNT(*) > 1;

-- Step 2: Are they one station or two?
WITH duplicates AS (
SELECT latitude, longitude
FROM stations
GROUP BY latitude, longitude
HAVING COUNT(*) > 1),
duplicate_stations AS (
SELECT s.station_id, s.brand_id, d.longitude, d.latitude, s.address
FROM duplicates d
JOIN stations s on s.longitude = d.longitude AND s.latitude = d.latitude
)
SELECT s.station_id,
    s.address,
    b.brand_name,
    s.longitude,
    s.latitude,
    MIN(p.price_date) AS first_price,
    MAX(p.price_date) AS last_price,
    COUNT(*) AS price_rows
FROM duplicate_stations s
JOIN prices p ON p.station_id = s.station_id
JOIN brands b ON b.brand_id = s.brand_id
GROUP BY s.station_id, s.address, b.brand_name, longitude, latitude
ORDER BY longitude, latitude ;

-- Result: 56 station IDs at 28 locations. Most pairs are a clean switch: old ID ends 7 Sep, new ID starts 8 Sep
-- (batch re-registration, no overlap). Some BP sites keep 2 IDs all period with different row counts (384/768 = 2/4 fuels
-- x 192 days), likely split fuels. No double-counted prices; station counts slightly overstated. No fix needed