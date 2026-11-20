/*
Purpose: Confirm all rows loaded from the CSVs into SQL Server
Author: Betty Truong
*/
SELECT 'prices' AS table_name, COUNT(*) AS row_count FROM prices
UNION ALL SELECT 'stations', COUNT(*) FROM stations
UNION ALL SELECT 'brands', COUNT(*) FROM brands
UNION ALL SELECT 'fuel_types', COUNT(*) FROM fuel_types;