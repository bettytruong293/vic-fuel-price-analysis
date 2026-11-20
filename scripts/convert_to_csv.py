import json
from pathlib import Path
import pandas as pd

# Folder paths (relative to the project folder)
DATA = Path("data/vic-fuel-archive-main/data")
OUT = Path("csv")
OUT.mkdir(exist_ok=True)

# 1. Prices: Parquet to CSV
prices = pd.read_parquet(DATA / "processed" / "prices.parquet")
prices = prices.rename(columns={"date": "price_date", "price": "price_cents"})
prices["price_cents"] = prices["price_cents"].astype("float64").round(1)   # float32 -> float64 first so rounding works correctly
prices["is_available"] = prices["is_available"].map({True: 1, False: 0})
prices.to_csv(OUT / "prices.csv", index=False)
print("prices:", len(prices), "rows |", prices["price_date"].min(), "to", prices["price_date"].max())

# 2. Stations: JSON to CSV (nested location gets flattened)
with open(DATA / "reference" / "stations.json", encoding="utf-8") as f:
    stations = pd.json_normalize(json.load(f)["fuelStations"])
stations = stations[["id", "name", "brandId", "address",
                     "location.latitude", "location.longitude", "updatedAt"]]
stations.columns = ["station_id", "station_name", "brand_id", "address",
                    "latitude", "longitude", "updated_at"]
stations.to_csv(OUT / "stations.csv", index=False)
print("stations:", len(stations), "rows")

# 3. Brands
with open(DATA / "reference" / "brands.json", encoding="utf-8") as f:
    brands = pd.DataFrame(json.load(f)["brands"])
brands.columns = ["brand_id", "brand_name", "brand_type"]
brands.to_csv(OUT / "brands.csv", index=False)
print("brands:", len(brands), "rows")

# 4. Fuel types
with open(DATA / "reference" / "types.json", encoding="utf-8") as f:
    fuel_types = pd.DataFrame(json.load(f)["fuelTypes"])
fuel_types.columns = ["fuel_type", "fuel_name"]
fuel_types.to_csv(OUT / "fuel_types.csv", index=False)
print("fuel_types:", len(fuel_types), "rows")
