USE vic_fuel; 
GO


--Task 1: Look at what location data 
SELECT TOP 10 * FROM stations;

-- Task 1b: Check the data quality first
SELECT COUNT(*)
FROM stations
WHERE latitude IS NULL OR longitude IS  NULL;

SELECT address,
	RIGHT(address, 4) 
FROM stations
WHERE RIGHT(address, 4) NOT LIKE '[0-9][0-9][0-9][0-9]'

-- Result: 0 stations with missing coordinates. Using distance from the CBD (option A) to define metro

-- Task 2: Work out each station's distance from the CBD

SELECT station_id,
	address,
	CAST(geography::Point(latitude, longitude, 4326)
    .STDistance(geography::Point(-37.8136, 144.9631, 4326)) / 1000 AS DECIMAL(6,1)) AS km_from_cbd
FROM stations
WHERE CAST(geography::Point(latitude, longitude, 4326)
    .STDistance(geography::Point(-37.8136, 144.9631, 4326)) / 1000 AS DECIMAL(6,1)) <= 50
ORDER BY km_from_cbd;

-- Task 2b: show only the stations between 35 and 60 km

WITH station_distance AS (
SELECT station_id,
	address,
	CAST(geography::Point(latitude, longitude, 4326)
    .STDistance(geography::Point(-37.8136, 144.9631, 4326)) / 1000 AS DECIMAL(6,1)) AS km_from_cbd
FROM stations
WHERE CAST(geography::Point(latitude, longitude, 4326)
    .STDistance(geography::Point(-37.8136, 144.9631, 4326)) / 1000 AS DECIMAL(6,1)) <= 50
)
SELECT *
FROM station_distance
WHERE km_from_cbd >= 35 AND km_from_cbd < 60
ORDER BY km_from_cbd;

-- Result: suburbs up to ~44 km (Cranbourne North, Berwick, Frankston). 44 to 50 km mixes outer suburbs
-- (Mornington, Officer) with country towns (Bacchus Marsh, Gisborne, Wallan). Cut-off: 44 km

-- Task 3: Label each station Metro (< 44 km from CBD) or Regional
WITH station_distance AS (
    SELECT station_id,
	address,
	CAST(geography::Point(latitude, longitude, 4326)
    .STDistance(geography::Point(-37.8136, 144.9631, 4326)) / 1000 AS DECIMAL(6,1)) AS km_from_cbd
FROM stations
)
SELECT
    CASE WHEN km_from_cbd < 44 THEN 'Metro' ELSE 'Regional' END AS region, 
    COUNT(*) AS stations
FROM station_distance
GROUP BY CASE WHEN km_from_cbd < 44 THEN 'Metro' ELSE 'Regional' END 
;

-- Result: 862 Metro, 910 Regional, total 1,772 (matches stations table)

-- Task 4: Save it as view
GO
CREATE OR ALTER VIEW vw_station_region AS 
WITH station_distance AS (
    SELECT station_id,
	address,
	CAST(geography::Point(latitude, longitude, 4326)
    .STDistance(geography::Point(-37.8136, 144.9631, 4326)) / 1000 AS DECIMAL(6,1)) AS km_from_cbd
FROM stations
)
SELECT
    station_id,
    km_from_cbd,
    CASE WHEN km_from_cbd < 44 THEN 'Metro' ELSE 'Regional' END AS region
FROM station_distance
GO

-- Check it worked
SELECT region, COUNT(*) AS stations
FROM vw_station_region
GROUP BY region;

-- Result: view returns 862 Metro, 910 Regional (matches Task 3)

-- Task 5: The business question
-- Is fuel cheaper in metro Melbourne or in regional Victoria, and by how much?

select p.fuel_type,
    r.region,
    CAST(AVG(p.price_cents) AS DECIMAL(6,1)) AS avg_price,
    COUNT(DISTINCT p.station_id) AS stations
from vw_station_region r
INNER JOIN vw_prices_clean p ON r.station_id = p.station_id
GROUP BY p.fuel_type, r.region
ORDER BY p.fuel_type, r.region;

select top 10 *
from vw_prices_clean;

-- Result: regional is more expensive for every fuel, but only by 0.8c (E10) to 6.2c (LPG). U91: 195.2c metro vs 200.0c regional (+4.8c).
-- E85 has only 19 regional stations, so treat with caution