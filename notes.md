# Vic Fuel Price Analysis: Working Notes

## Database status
- PC: SQL Server installed, vic_fuel created, 4 CSVs imported. To do: run 00, 02 (Fix 1)
- Laptop: SQL Server installed, vic_fuel created, ran 00, 02 (Fix 1: price_cents to DECIMAL)

## Data load (00_setup_checks)
| Table | Python count | SQL Server count | Match? |
|---|---|---|---|
| prices | 1,397,559 | 1,397,559 | Yes |
| stations | 1,772 | 1,772 | Yes |
| brands | 102 | 102 | Yes |
| fuel_types | 11 | 11 | Yes |

Data range: 2026-03-17 to 2026-09-27

## Data quality findings (01_data_quality)
| Check | Result | Decision |
|---|---|---|
| Date coverage | 192 of 195 days, 3 days missing (2026-06-01, 2026-06-17, 2026-08-05) | Keep but flag. No raw file for those days. Use weekly averages for trends; note on charts |
| Rows per day | Avg 7,278 rows / ~1,737 stations per day. Lowest day: 2026-05-12 at 7,259 rows (99.7% of average) | Keep all. No partial days |
| Missing prices | Unavailable: 39,078 rows, all with no price. Available: 1,358,481 rows, all with a price. No mismatches | No issue. Price analysis uses is_available = 1 (same rows as price IS NOT NULL) |
| Outlier prices | Digit typos, 9999 placeholder, stale off-market prices. Final rule removes 1,517 rows (0.11%) | Exclude extreme (<50% / >200% of same-day median) and stale off-market (unchanged 30+ days AND >30% from median). LNG excluded. See details below |
| Outlier prices | Digit typos, 9999 placeholder, stale off-market prices. Final rule removes 1,517 rows (0.11%) | Exclude extreme (<50% / >200% of same-day median) and stale off-market (unchanged 30+ days AND >30% from median). LNG excluded. See details below |
| Duplicates | 0 duplicate station/fuel/date combinations | No action needed |
| Orphan stations | 79 station IDs in prices not in stations: 16,277 rows (1.16%). Avg ~206 rows each vs ~800 for normal stations | Keep for price trends. They drop out of brand and regional analysis (no brand/address). Likely closed or new stations. To confirm with dates (6c) |
| Brand mismatch | | |
| Fuel type coverage | | |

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
- Price change frequency (4i): petrol 45 to 51% of days, diesel ~50%, LPG 4.9%, E85 4.4%, LNG 0%. Confirms LPG and E85 are naturally stable
- Refined stale rule: unchanged 30+ days AND more than 30% from same-day median
- Neighbour check (4h, U91, avg over last 30 days, same postcode):
  - Maffra (3860): Shell 334.4 vs 3 local stations at 222.8 to 224.7. Clearly unmaintained
  - Braeside (3195): Astron now 215.9, cheapest locally (others 217 to 222). Earlier 300 was a short glitch
  - Eildon (3713): Jerusalem Creek 259.0 vs Simpsons 221.8. Fixed price that didn't follow the market (~170 to ~220 over the period)
  - St Albans (3021): 9 stations tightly grouped at 217 to 220. Astron St Albans missing from last 30 days. Follow up in Check 6/8
  - Regional stations (Maffra ~223, Eildon ~222) only a few cents above metro (St Albans ~218), well under the 30% threshold
  - Limitation: used last 30 days only; some outliers happened earlier in the period
- Rule works row by row: only a station's bad days are excluded, not the whole station (e.g. Astron Braeside keeps its normal days)
- Trade-off: Jerusalem Creek excluded on days it sat >30% above the market, even if it's a real marina price. A fixed price gives no price cycle information
- LNG excluded: 246 rows, 0 price changes, too few stations
- Final impact (refined rule): 1,517 rows (0.11%) excluded. LPG 0.96% (461 extreme + 607 stale off-market), all other fuels 0.00 to 0.09%. Down from 8,370 rows (0.62%) under the first stale rule


## Fixes applied (02_data_cleaning)
| Fix | Why | Status |
|---|---|---|
| price_cents float to DECIMAL(6,1) | Imported as float (259.8999...) | Done in SQL (laptop); script updated to cast float64 before rounding |

### Fixes to apply (after Checks 5 to 8)
- Build prices_clean (raw prices table stays untouched):
  - is_available = 1 (Check 3)
  - Exclude LNG (Check 4)
  - Exclude extreme prices (Check 4)
  - Exclude stale off-market prices (Check 4)
  - Duplicates, orphans, brand mismatches (Checks 5 to 7)
- Validate: row counts before vs after

## Assumptions
| # | Assumption | Why it's reasonable | Evidence / status | Impact if wrong |
|---|---|---|---|---|
| A1 | Prices unchanged 30+ days AND >30% from same-day median are not being maintained | Retailers must report changes within 30 mins (S1, S2); petrol prices change on ~half of all days (4i) | Untested. To test: compare with neighbours (4h), spot-check in the Service Victoria app | Small: affects 1,517 rows (0.11%) |
| A2 | LPG prices naturally change less often than petrol | ACCC: LPG and diesel don't follow price cycles (S4) | Confirmed (4i): LPG changed on 4.9% of days vs 45 to 51% for petrol | Justified refining the stale rule |
| A3 | Statewide median is a fair benchmark for all stations | Simple, consistent comparison | Weak for regional stations, which can be genuinely pricier. To test with 4h | Some real regional prices may be flagged as off-market |
| A4 | Missing days (3 of 195) don't affect trends | Weekly averages smooth over single missing days | Reasonable. Gaps are under 2% of days | Minor |
| A5 | One daily price per station is a fair snapshot | Since 10 Mar 2026, prices are capped daily and can only fall during the day (S3) | Supported by source | Intraday discounts not captured |

## Analysis findings
- 

## Questions / ideas
- Does Melbourne's price cycle still exist under daily price caps (started 10 Mar 2026)? Whole dataset is under the cap system
- Price cycle analysis (Q04) should use petrol only (U91, E10, P95, P98). ACCC says diesel and LPG don't cycle (S4)
- Diesel changes price as often as petrol (~50% of days) but doesn't cycle. Does it show steady small changes instead?
- ACCC: Melbourne cycle averaged ~6 weeks in 2025 (peak in 13 to 19 days, fall over 20 to 25 days). Compare with this dataset
- Sensitivity check: run one key result with and without the stale rule

## Sources
| # | Source | What it supports |
|---|---|---|
| S1 | Service Victoria, Fuel Retailers: https://service.vic.gov.au/find-services/business/fuel-retailers | Mandatory price reporting since 6 Aug 2025; changes reported within 30 mins (A1) |
| S2 | Consumer Affairs Victoria, Mandatory fuel price reporting: https://www.consumer.vic.gov.au/consumers-and-businesses/products-and-services/mandatory-fuel-price-reporting | Reporting rules for retailers (A1) |
| S3 | Consumer Affairs Victoria, Fair Fuel Plan introduces daily price caps (10 Mar 2026): https://www.consumer.vic.gov.au/latest-news/fair-fuel-plan-introduces-daily-price-caps | Retailers set tomorrow's maximum price; prices can only fall during the day (A5) |
| S4 | ACCC, Petrol price cycles in the 5 largest cities: https://www.accc.gov.au/consumers/petrol-and-fuel/petrol-price-cycles-in-the-5-largest-cities | Melbourne cycle ~6 weeks in 2025; diesel and LPG don't follow price cycles (A2) |
| S5 | ACCC, What affects fuel prices: https://www.accc.gov.au/consumers/petrol-and-fuel/what-affects-fuel-prices | Background on price differences (A3) |
| S6 | Data: State of Victoria, Service Victoria Fair Fuel Open Data API (CC BY 4.0), via https://github.com/nwbort/vic-fuel-archive | Dataset |