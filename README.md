# Victorian Fuel Price Analysis (SQL + Power BI)

An end-to-end analysis of 1.4 million daily fuel prices from every service station in Victoria, March to September 2026. I cleaned and analysed the data in SQL Server, then built a 4-page Power BI dashboard to answer practical questions about what drivers pay, when prices jump, and how often stations run out.

The whole period falls under Victoria's daily price caps (Fair Fuel Plan, from 10 March 2026), so part of the project tests whether Melbourne's well-known price cycle still exists under the new rules.

## Key findings

- **Prices fell by more than a third, then recovered.** The U91 weekly average peaked at 252.0 c/L (week of 23 March) and bottomed at 161.0 c/L (week of 22 June), a 36% drop. Diesel fell 42% (318.3 to 183.3 c/L). Both rose again from July.
- **Melbourne still has price jumps about every 6 weeks, but they are irregular.** In metro Melbourne, U91 had 5 big restorations (8 c/L or more) with gaps of 58, 46, 33 and 43 days, about 45 days on average. That is close to the ACCC's ~6 weeks for 2025, but much less regular, and there were no jumps at all during the long fall from April to June. U91, P95 and P98 jumped on the same days.
- **Who you buy from matters more than where you live.** In metro Melbourne, U91 brands ranged from 8.1 c/L below to 2.9 c/L above the same-day market average, an 11 c/L spread (about $5.50 on a 50 L tank). Regional fuel cost only 0.8 to 6.2 c/L more than metro (4.8 c/L for U91). Discount chains (Metro Petroleum, U-Go, Liberty, United) sat below the market; major brands sat 1 to 3 c/L above.
- **Brands change prices at very different rates.** Petrol and diesel prices changed on 46% to 51% of days, LPG on only 5%. By brand, U91 prices changed on 82% of days at Reddy Express but only 14% at Eagle Group. An apparent link between changing prices often and being cheaper (6.5 c/L statewide) shrank to 0.7 c/L within metro Melbourne, so it was mostly a location effect.
- **Real stock-outs are rare, but more common in regional Victoria.** Excluding stations that list a fuel they no longer sell, stations were out of stock on under 1.1% of days for most fuels (LPG highest at 2.1%). Regional stations ran out 1.1 to 1.9 times as often as metro stations.
- **A diesel shortage hit regional Victoria hardest.** From 17 March to 2 April, about 45 stations a day were out of diesel, 5 to 7 times normal. About 70% of them were regional. Diesel prices peaked about two weeks after the worst days.

## Dashboard

Built in Power BI Desktop, connected to SQL views, with a star schema, a date table and DAX measures. Titles and labels update with the data and the selected fuel.

All 4 pages are also available as a [PDF](powerbi/vic_fuel_dashboard.pdf), so no Power BI install is needed.

**1. Overview:** weekly price trend by fuel, with the peak, low and recovery

![Overview](images/dashboard_page1_overview.png)

**2. Price cycles:** daily metro prices with big restorations marked, and the gaps between them

![Price cycles](images/dashboard_page2_price_cycles.png)

**3. Where and who:** brand price vs the same-day market, and the regional premium by fuel

![Where and who](images/dashboard_page3_where_and_who.png)

**4. Availability:** real stock-out rates by fuel and region, and the diesel shortage

![Availability](images/dashboard_page4_availability.png)

## Questions and SQL files

| File | Question |
|---|---|
| `00_setup_checks.sql` | Did all the data load correctly? |
| `01_data_quality.sql` | Is the data complete, consistent and free of bad prices? (9 checks) |
| `02_data_cleaning.sql` | Which prices should be excluded, and how? |
| `03_weekly_price_trends.sql` | How did each fuel's price move week by week? |
| `04_price_cycles.sql` | Does Melbourne's price cycle still exist under the daily price caps? |
| `05_brand_pricing.sql` | Which brands are cheapest compared with the same day's market? |
| `06_metro_vs_regional.sql` | How much more does fuel cost in regional Victoria? |
| `07_price_change_frequency.sql` | How often do stations change their prices, by fuel and brand? |
| `08_fuel_availability.sql` | How often do stations run out of fuel, and where? |

Each query has a short comment with its result. Full details, decisions and checks are in [notes.md](notes.md).

## Data

- **Source:** State of Victoria, Service Victoria Fair Fuel Open Data API (CC BY 4.0), via the [vic-fuel-archive](https://github.com/nwbort/vic-fuel-archive) repository
- **Period:** 17 March to 27 September 2026 (195 days, 3 missing)
- **Size:** 1,397,559 daily price rows, 1,772 stations, 102 brands, 11 fuel types

## Method

1. **Convert:** Python (pandas, pyarrow) turns the raw Parquet and JSON files into 4 CSVs
2. **Load:** CSVs imported into SQL Server 2022 Express; row counts checked against Python
3. **Check:** 9 data quality checks (dates, duplicates, missing prices, outliers, orphan stations, brands, fuel coverage, duplicate stations)
4. **Clean:** outliers flagged in a separate table and excluded through a view, so the raw data is never changed
5. **Analyse:** one SQL file per question, each building on the clean views
6. **Visualise:** Power BI connects to the SQL views; calculations are done in DAX

## Data quality and cleaning

- **Outliers:** found digit typos (e.g. 19.9 instead of 199.9), a 9999 placeholder, and prices left unchanged for months while the market moved. I compared each price with the **same-day median** for its fuel, because the 9999 placeholder pushed the daily average up by about 55 c/L.
- **Cleaning rules:** exclude prices below 50% or above 200% of the same-day median, and prices unchanged for 30+ days **and** more than 30% away from the median. This removed 3,888 rows (0.29%), mostly LPG, while keeping LPG's naturally stable prices.
- **Thin fuels:** LNG, CNG and B20 (1 to 5 stations each) were excluded from the analysis.
- **Orphan stations:** 79 stations had prices but no station details (likely closed). They stay in price trends but drop out of brand and regional analysis.
- **Checking my own work:** results were re-checked when the method changed. For example, the 07 frequency results were within 0.1% of the raw data, so cleaning didn't distort them, and the metro vs regional gap moved by less than 1 c/L when the metro boundary changed from 44 km to 50 km.

## Assumptions and limitations

- **Metro Melbourne** = stations less than 44 km from the CBD (straight-line distance). Some outer suburbs count as regional, and the bay distorts a few distances.
- **Real stock-outs** exclude stations unavailable on 50%+ of days, which have likely stopped selling that fuel.
- Availability depends on stations reporting when a fuel is unavailable, so stations that rarely update may look more reliable than they are.
- 3 of 195 days are missing, and the data starts during the diesel shortage, so its start can't be seen.
- 28 sites appear under two station IDs (mostly a batch re-registration on 8 September), so station counts are slightly overstated. No prices are double counted.
- The data shows **what** happened, not **why**. For example, it doesn't explain the causes of the March to April price peak or the diesel shortage.

## Repository structure

```
vic-fuel-price-analysis/
  scripts/   Python script to convert raw files to CSV
  sql/       SQL files 00 to 08 (run in order)
  powerbi/   Power BI report, theme and PDF export
  images/    Dashboard screenshots and charts
  notes.md   Working notes: findings, decisions, assumptions, sources
  README.md  This page
```
The raw data and CSVs are not included because of their size. They can be rebuilt from the source with `scripts/convert_to_csv.py`.

## Skills shown

- **SQL (T-SQL):** CTEs, window functions (LAG, LEAD, running SUM, PARTITION BY), gaps and islands, conditional aggregation, multi-column joins, views, geospatial distance
- **Data quality:** systematic checks, median-based outlier detection, documenting decisions and assumptions
- **Power BI:** star schema data model, date table, DAX measures (CALCULATE, REMOVEFILTERS, AVERAGEX, TOPN), dynamic titles, conditional formatting, edit interactions
- **Analysis:** testing whether a pattern holds (e.g. separating brand from location effects), sensitivity checks, linking results to industry context (ACCC)

## Contact

Betty Truong | [LinkedIn](https://www.linkedin.com/in/ngoc-bao-truong-553bbb192) | [Portfolio](https://bit.ly/4n1sM0K)
