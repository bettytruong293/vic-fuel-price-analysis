# Vic Fuel Price Analysis: Working Notes
 
## Database status
- Laptop: all files run (00 to 08), all tables and views created (prices_flagged, vw_prices_clean, vw_weekly_prices, vw_station_region)
- PC: SQL Server installed, vic_fuel created, 4 CSVs imported. To do: pull repo, then run 00, 02, 03, 06 (Task 4) to rebuild tables and views
## Data load (00_setup_checks)
| Table | Python count | SQL Server count | Match? |
|---|---|---|---|
| prices | 1,397,559 | 1,397,559 | Yes |
| stations | 1,772 | 1,772 | Yes |
| brands | 102 | 102 | Yes |
| fuel_types | 11 | 11 | Yes |
 
Data range: 2026-03-17 to 2026-09-27
 
## Data quality findings (01_data_quality)
Status: all checks complete (1 to 9)
 
| Check | Result | Decision |
|---|---|---|
| 1. Date coverage | 192 of 195 days, 3 days missing (2026-06-02, 2026-06-18, 2026-08-06). Corrected during 04: first recorded as the day before each gap (Check 1b last_date_before_gap column) | Keep but flag. No raw file for those days. Use weekly averages for trends; note on charts |
| 2. Rows per day | Avg 7,278 rows / ~1,737 stations per day. Lowest day: 2026-05-12 at 7,259 rows (99.7% of average) | Keep all. No partial days |
| 3. Missing prices | Unavailable: 39,078 rows, all with no price. Available: 1,358,481 rows, all with a price. No mismatches | No issue. Price analysis uses is_available = 1 (same rows as price IS NOT NULL). Availability analysis (08) uses the raw prices table |
| 4. Outlier prices | Digit typos, 9999 placeholder, stale off-market prices. Final rule removes 3,888 rows (0.29%): 666 extreme, 3,222 stale off-market | Exclude extreme (<50% / >200% of same-day median) and stale off-market (unchanged 30+ days AND >30% from median). LNG excluded. See details below |
| 5. Duplicates | 0 duplicate station/fuel/date combinations | No action needed |
| 6. Orphan stations | 79 station IDs in prices not in stations: 16,277 rows (1.16%). Avg ~206 rows each vs ~800 for normal stations. Dates show they stopped reporting partway through the period | Keep for price trends. They drop out of brand and regional analysis (no brand/address). Likely closed stations, as the stations table only lists current ones |
| 7. Brand mismatch | 0 stations with a brand_id missing from brands, 0 with NULL brand | No action needed |
| 8. Fuel type coverage | 8a: 0 fuel types in prices missing from fuel_types. 8b: 11 fuels, row totals match 1,397,559. Main fuels (U91, P98, DSL, P95, PDSL) have 1,000+ stations; LPG 687, E10 457, E85 56. LNG (5 stations), CNG (2) and B20 (1) are too thin: 947 rows (0.07%) | Keep all rows in table. Exclude fuels under 50 stations (LNG, CNG, B20) from trend and brand analysis using WHERE in 03 to 08. LPG and E85 kept, but note their infrequent price changes (4i) |
| 9. Duplicate stations | 28 locations with 2 station IDs (found during 06). Most: old ID ends 7 Sep, new ID starts 8 Sep (batch re-registration, no overlap). Some BP sites keep 2 IDs all period, likely split fuels (384/768 rows) | No fix. No double-counted prices; station counts in 05, 06, 08 slightly overstated |
 
### Check 4 details: Outlier prices
- Patterns found (4d):
  - Digit typos: Bundalong 19.9, BP Loch Sport 1799, Shell Maffra 24.9
  - Placeholder: BP Williamstown 9999 / 9999.9
  - Flat prices: Astron St Albans & Braeside 300, Donalda Motors 280, Shell Maffra 369.9 (4h later showed Braeside and Donalda were short glitches)
  - Possibly real remote premium: Jerusalem Creek Marina, Eildon 259.9
- Benchmark: switched from 6-month average to same-day average (4c), then to same-day median (4d), because 9999 inflated the daily average by ~55c
- Median made the rule more precise: U91 flagged dropped from 591 (mean, >50%) to 72 (median, <50% / >200%)
- First stale rule (unchanged 30+ days only) removed 8,370 rows (0.62%): extreme 666, stale 7,705. Most of it was LPG (7.08% of LPG rows)
- LPG check (4g): stale LPG rows by distance from median: 863 within 10%, 5,914 within 10 to 30%, 607 more than 30% away. Most are real stable prices
- Price change frequency (4i, LAG + CASE WHEN): % of days a station's price changed from the day before
  - P95 50.9%, PDSL 50.6%, DSL 50.3%, E10 47.9%, P98 47.2%, U91 45.8%
  - LPG 4.9%, E85 4.4%, LNG 0% (243 comparisons)
  - Confirms LPG and E85 are naturally stable
  - CNG (185 rows) and B20 (25 rows) don't appear because they have no prices at all
- Refined stale rule: unchanged 30+ days AND more than 30% from same-day median
- Neighbour check (4h, U91, avg over last 30 days, same postcode):
  - Maffra (3860): Shell 334.4 vs 3 local stations at 222.8 to 224.7. Clearly unmaintained
  - Braeside (3195): Astron now 215.9, cheapest locally (others 217 to 222). Earlier 300 was a short glitch
  - Eildon (3713): Jerusalem Creek 259.0 vs Simpsons 221.8. Fixed price that didn't follow the market (~170 to ~220 over the period)
  - St Albans (3021): 9 stations tightly grouped at 217 to 220. Astron St Albans missing from last 30 days
  - Regional stations (Maffra ~223, Eildon ~222) only a few cents above metro (St Albans ~218), well under the 30% threshold
  - Limitation: used last 30 days only; some outliers happened earlier in the period
- Rule works row by row: only a station's bad days are excluded, not the whole station (e.g. Astron Braeside keeps its normal days)
- Trade-off: Jerusalem Creek excluded on days it sat >30% above the market, even if it's a real marina price. A fixed price gives no price cycle information
- LNG excluded: only 246 priced rows out of 737, 0 price changes, 5 stations. These 246 rows explain the gap between available rows (1,358,481) and the Fix 2 total (1,358,235)
- Final impact (4f, first version): 1,517 rows (0.11%) excluded. LPG 0.96% (461 extreme + 607 stale off-market), all other fuels 0.00 to 0.09%. Down from 8,370 rows (0.62%) under the first stale rule. Stale only caught stations with one price for the whole period (MIN = MAX)
- Final impact (Fix 2, final version): 3,888 rows (0.29%) excluded: 666 extreme + 3,222 stale off-market. Stale now catches any stretch of 30+ days at the same price (gaps and islands: LAG + running SUM + DATEDIFF), so prices that froze partway through the period are also caught
- Fix 2 breakdown by fuel: LPG 1,997 (1.80%): 1,536 stale + 461 extreme (69% of all extreme rows). All other fuels 0.20% or less (U91 580, P98 384, DSL 381). Stale is 83% of flagged rows overall. E85 none
## Fixes applied (02_data_cleaning)
| Fix | Why | Status |
|---|---|---|
| 1. price_cents float to DECIMAL(6,1) | Imported as float (259.8999...) | Done in SQL (laptop); script updated to cast float64 before rounding |
| 2. prices_flagged table + vw_prices_clean view | Flags outliers without changing the raw prices table | Done. Rules: is_available = 1, exclude LNG, exclude extreme and stale off-market prices. 1,358,235 rows in prices_flagged, 3,888 flagged, 1,354,347 rows in vw_prices_clean |
 
### Rules applied in analysis files (03 to 08), not in the view
- Exclude fuels under 50 stations (LNG, CNG, B20) with WHERE
- Brand and regional analysis (05, 06, 08) only include stations that exist in the stations table (orphans drop out through the JOIN)
- Metro = less than 44 km from the CBD (vw_station_region, see A7)
- Price cycle analysis (04) uses metro stations and petrol only (U91, E10, P95, P98)
- Brand comparisons use 10+ stations per brand (HAVING)
- Availability analysis (08) uses the raw prices table, and real stock-out rates exclude stations unavailable on 50%+ of days (see A8)
### No fix needed (Checks 5 to 9)
- Duplicates: none
- Orphan stations: kept, noted as a limitation
- Brand mismatch: none
- Fuel type coverage: handled in analysis files (see above)
- Duplicate stations (Check 9): no double-counted prices, noted as a limitation
- Brand name capitals: inconsistent (e.g. ASTRON, dayef, METCO). Found in 07. Doesn't affect results; tidy labels in Power BI if needed
## Assumptions
| # | Assumption | Why it's reasonable | Evidence / status | Impact if wrong |
|---|---|---|---|---|
| A1 | Prices unchanged 30+ days AND >30% from same-day median are not being maintained | Retailers must report changes within 30 mins (S1, S2); petrol prices change on ~half of all days (4i) | Partly supported: 4h showed Shell Maffra far above its neighbours. Could still spot-check in the Service Victoria app | Small: affects 3,888 rows (0.29%) |
| A2 | LPG prices naturally change less often than petrol | ACCC: LPG and diesel don't follow price cycles (S4) | Confirmed (4i): LPG changed on 4.9% of days vs 45.8 to 50.9% for petrol | Justified refining the stale rule |
| A3 | Statewide median is a fair benchmark for all stations | Simple, consistent comparison | Partly supported: 4h showed regional stations only a few cents above metro, well under the 30% threshold. Limited to last 30 days | Some real regional prices may be flagged as off-market |
| A4 | Missing days (3 of 195) don't affect trends | Weekly averages smooth over single missing days | Reasonable. Gaps are under 2% of days | Minor |
| A5 | One daily price per station is a fair snapshot | Since 10 Mar 2026, prices are capped daily and can only fall during the day (S3) | Supported by source | Intraday discounts not captured |
| A6 | Orphan stations are closed stations | The stations table appears to list current stations only | Supported (Check 6): low row counts and dates that stop early | Small: 1.16% of rows, only affects brand and regional analysis |
| A7 | Stations less than 44 km from the CBD are metro | Simple, one rule, uses coordinates (0 missing) | Checked 35 to 60 km band: suburbs up to ~44 km; 44 to 50 km mixes outer suburbs and country towns. Wallan (44.0 km) is first country town outside the line. 50 km sensitivity check changed gaps by less than 1c (06) | Some outer suburbs (Mornington, Officer, Clyde) count as regional; edge towns (Emerald, Seville, 43.9 km) count as metro; straight-line distance ignores the bay (Portarlington) |
| A8 | Stations unavailable on 50%+ of days have stopped selling that fuel (not stock-outs) | Being out more than half the time isn't normal stock running out | 08 Task 1b: these stations cause 49% to 78% of unavailable rows | Real stock-out rate could be slightly under- or overstated |
 
## Limitations (for README)
- 3 of 195 days missing (2 Jun, 18 Jun, 6 Aug)
- 79 orphan stations (1.16% of rows) excluded from brand and regional analysis
- LNG, CNG and B20 excluded (too few stations or no prices)
- Outlier rule uses a statewide median, which may flag some real regional prices
- LAG compares with the previous available day, not always the calendar day before (gaps from missing days or excluded outliers)
- 28 sites appear under 2 station IDs (mostly re-registered on 8 Sep; some BP sites split fuels), so station counts are slightly overstated
- Metro/regional split uses straight-line distance (44 km), not an official boundary
- Availability depends on stations reporting when a fuel is unavailable; brands or stations that rarely update may look more reliable than they are
- Data starts 17 Mar, during the diesel shortage, so its start can't be seen
- Ampol E10 averages 233.6c at 5 metro stations, ~40c above other brands; not investigated (too few stations to affect findings)
- Data shows what happened, not why (e.g. causes of the March to April price peak and diesel shortage)
## Analysis findings
- 03: U91 weekly average peaked at 252.0c (week of 23 Mar) and bottomed at 161.0c (week of 22 Jun), a 91.0c (36%) drop in 13 weeks. Diesel followed the same pattern (318.3c week of 6 Apr to 183.3c week of 29 Jun). Both rose again from July
- 04: Price cycles (metro U91, daily average)
  - Fell from 259.0c (31 Mar) to 152.4c (1 Jul), a 106.6c (41%) drop, then rose to ~234c (late Sep). The trend is much bigger than any cycle. Largest one-day move: -21.6c on 2 Apr
  - 35 turning points (peak or trough), mostly tiny wiggles, so a simple peak/trough rule isn't enough
  - 14 restorations (rise >2c/day, grouped). None during the long fall; weekly from 20 Aug to 16 Sep
  - 5 big restorations (8c+): gaps of 58, 46, 33, 43 days, average 45 days (~6.4 weeks). Close to ACCC 2025 (~6 weeks) but irregular. Biggest +18.7c (16 to 20 Sep)
  - Weekday: no strong pattern across the whole period (Sunday highest avg change +0.75c, Tuesday lowest -0.46c). The weekly Thursday jumps only appear from 20 Aug
  - Other petrol fuels: U91, P95 and P98 restore on the same days with similar sizes (except Sep: U91 +18.7c vs ~11.5c). Stations move all petrol prices together. E10 differs: big jumps weekly from late Aug, likely because metro E10 is mostly 7-Eleven and United (see 05)
- 05: Brand pricing (metro U91)
  - 13 brands with 10+ metro stations. Average from 186.7c (Metro Petroleum) to 197.8c (EG Ampol), an 11.0c gap, more than double the metro vs regional gap (4.8c)
  - Vs same-day market average: -8.1c (Metro Petroleum) to +2.9c (Caltex). Discount chains below market (Metro Petroleum, U-Go, Liberty, United); majors +0.9c to +2.9c. About $5.50 per 50 L tank between cheapest and most expensive
  - 07 follow-up: in metro, brands that change price often average 194.1c vs 194.8c for the rest (0.7c gap, vs 6.5c statewide). The 07 link was mostly location
  - E10 (metro): mostly 7-Eleven (88 stations) and United (67), ~60% of E10 stations. Reddy Express, BP and EG Ampol barely sell it. Likely why E10 restored differently from U91 in 04
- 06: Metro vs regional (metro = less than 44 km from CBD, see A7)
  - Regional is more expensive for every fuel, but the gap is small: 0.8c (E10) to 6.2c (LPG). U91 195.2c vs 200.0c (+4.8c, about $2.40 per 50 L tank). DSL +4.0c
  - Diesel has more regional stations (654) than metro (413); E10 the opposite (262 vs 158). E85 regional is thin (19 stations)
  - Sensitivity check (50 km instead of 44 km): every fuel's gap changed by less than 1c (U91 4.8c to 5.1c). Result doesn't depend on the cut-off
- 07: Price change frequency (% of days a station's price changed from the previous day)
  - By fuel: petrol and diesel 45.8% to 51.0%; LPG 4.9%, E85 4.4%. Within 0.1% of the raw data result (4i), so outlier removal didn't affect this
  - By brand (U91, 10+ stations, 21 brands): 82.4% (Reddy Express) to 14.4% (Eagle Group). United 63.0%, 7-Eleven 45.3%, BP 40.0%, Shell 29.9%. Brand size doesn't explain the difference
  - Frequency vs price (U91): brands changing price on 44%+ of days (10 brands) average 192.6c vs 199.1c for the rest (11 brands), about 6.5c cheaper. Range 188.4c (Apco) to 203.8c (BP Bowser Bean). Tested in 05: gap drops to 0.7c in metro, so mostly location
- 08: Fuel availability (raw prices table, is_available = 0)
  - Unavailable % of station-days: LPG 8.45%, E10 4.07%, others 1.36% (U91) to 2.60%. Total 38,377 rows + 701 LNG/CNG/B20 = 39,078 (matches Check 3)
  - Concentrated: a few dozen stations per fuel are unavailable 50%+ of days and cause 49% (U91) to 78% (P95) of unavailable rows. Likely stations that stopped selling a fuel but still list it
  - Real stock-out rate (excluding those stations): LPG 2.14%, DSL 1.08%, E10 1.04%, U91 0.70%, P95 0.57%. Stock-outs are rare
  - Metro vs regional: regional stations run out 1.1x to 1.9x more often for every main fuel (U91 0.47% vs 0.88%). Regional LPG highest at 2.50%
  - By brand (metro U91, 10+ stations): 0.02% (EG Ampol) to 2.13% (Caltex, 10 stations). No discount vs major pattern. Small counts; may reflect reporting habits as much as supply
  - Shortage days: all top 10 are diesel (DSL/PDSL) between 17 Mar and 2 Apr. Peak 61 stations out of PDSL (29 Mar). Already under way when the data starts; eased through April; diesel price peaked ~2 weeks after the worst days
  - Diesel shortage by area (Task 6): 17 Mar to 2 Apr vs rest, avg stations out per day: regional 31.8 vs 4.8 (~6.6x), metro 10.8 vs 2.1 (~5x). Regional ~70% of stations out; ~4.9% of regional diesel stations out per day vs ~2.6% metro. Orphan stations under 3 a day, so not the cause
## Questions / ideas
- What caused the late March diesel shortage and price peak, and the -21.6c drop on 2 Apr? Check news/ACCC for Mar to Apr 2026 (context for README, not from data)
- Do 7-Eleven and United restore weekly from late Aug? (optional: rerun 04 restorations for one brand)
- Diesel changes price as often as petrol (~50% of days) but doesn't cycle. Does it show steady small changes instead?
- Why do Reddy Express and United change price so much more often? Central/automated pricing vs site-level pricing? Not answerable from this data
- Statewide regional average may hide variation between towns. Which regional areas are most expensive?
- Sensitivity check: run one key result with and without the stale rule
- Astron St Albans: missing from the last 30 days (4h). Is it one of the 79 orphan stations?
- Refresh with Oct to Dec 2026 data once the project is finished. Rerun all files and check whether findings hold
## Sources
| # | Source | What it supports |
|---|---|---|
| S1 | Service Victoria, Fuel Retailers: https://service.vic.gov.au/find-services/business/fuel-retailers | Mandatory price reporting since 6 Aug 2025; changes reported within 30 mins (A1) |
| S2 | Consumer Affairs Victoria, Mandatory fuel price reporting: https://www.consumer.vic.gov.au/consumers-and-businesses/products-and-services/mandatory-fuel-price-reporting | Reporting rules for retailers (A1) |
| S3 | Consumer Affairs Victoria, Fair Fuel Plan introduces daily price caps (10 Mar 2026): https://www.consumer.vic.gov.au/latest-news/fair-fuel-plan-introduces-daily-price-caps | Retailers set tomorrow's maximum price; prices can only fall during the day (A5) |
| S4 | ACCC, Petrol price cycles in the 5 largest cities: https://www.accc.gov.au/consumers/petrol-and-fuel/petrol-price-cycles-in-the-5-largest-cities | Melbourne cycle ~6 weeks in 2025; diesel and LPG don't follow price cycles (A2) |
| S5 | ACCC, What affects fuel prices: https://www.accc.gov.au/consumers/petrol-and-fuel/what-affects-fuel-prices | Background on price differences (A3) |
| S6 | Data: State of Victoria, Service Victoria Fair Fuel Open Data API (CC BY 4.0), via https://github.com/nwbort/vic-fuel-archive | Dataset |
 