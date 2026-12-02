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

