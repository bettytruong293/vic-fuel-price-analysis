/*
File: 02_data_cleaning.sql
Purpose: Fix data issues found in 01_data_quality.sql
Author: Betty Truong
*/

-- Fix 1: price_cents was imported as float, causing values like 259.8999938964
-- Convert to DECIMAL(6,1) so prices are stored exactly to 1 decimal place
ALTER TABLE prices
ALTER COLUMN price_cents DECIMAL(6,1);

