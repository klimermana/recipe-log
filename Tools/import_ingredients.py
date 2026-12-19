"""Append generic USDA SR Legacy food.csv names. Review output before shipping."""

import csv
import pathlib
import sys

root = pathlib.Path(__file__).resolve().parents[1]
path = root / "Sources/RecipeCore/Resources/Ingredients.txt"
rows = path.read_text().splitlines()
known = {alias.casefold() for line in rows for alias in line.split("|")}
extra = set()
with open(sys.argv[1], encoding="utf-8-sig", newline="") as source:
    for row in csv.DictReader(source):
        if row["data_type"] != "sr_legacy_food":
            continue
        if row["food_category_id"] not in {"2", "4", "9", "11", "12", "16", "20"}:
            continue
        name = row["description"].split(",")[0].strip()
        if 2 < len(name) < 40 and name.casefold() not in known and not name.isupper():
            extra.add(name.capitalize())
path.write_text("\n".join(rows + sorted(extra)) + "\n")
