"""Convert optional turnover-study exports to INSERTs for 01_schema.sql.

This is an offline converter. It never connects to MySQL. Keep its output local.
"""
import argparse
import csv
from datetime import date
from decimal import Decimal
from itertools import islice
from pathlib import Path
import re

import pyarrow.parquet as pq

BOOKS = {"original": "base", "buffer": "keep", "benchmark": "equal"}
PHASES = {"diagnostic": "D", "holdout": "H"}


def number(value, places=12):
    amount = Decimal(str(value))
    if not amount.is_finite():
        raise ValueError("Non-finite amount")
    return f"{amount:.{places}f}"


def csv_rows(path):
    with path.open(encoding="utf-8-sig", newline="") as handle:
        yield from csv.DictReader(handle)


def orders(folder, phase):
    cols = ["book", "trade_date", "code", "signed_notional", "fee"]
    stream = pq.ParquetFile(folder / "orders.parquet").iter_batches(columns=cols)
    # Row numbers identify a row within this snapshot, not an exchange order ID.
    rows = (row for batch in stream for row in batch.to_pylist())
    for line, row in enumerate(rows, start=2):
        day = row["trade_date"].date()
        if not re.fullmatch(r"[a-zA-Z0-9._-]{1,16}", row["code"]):
            raise ValueError(f"Invalid symbol on line {line}")
        yield (phase, line, BOOKS[row["book"]], day, row["code"],
               number(row["signed_notional"]), number(row["fee"]))


def ledgers(folder, phase):
    for row in csv_rows(folder / "daily_ledger.csv"):
        amounts = (number(row[k]) for k in ("nav", "buy", "sell", "fee"))
        yield (phase, BOOKS[row["book"]], date.fromisoformat(row["date"]),
               *amounts, int(row["blocked_orders"]))


def references(folder, phase):
    for row in csv_rows(folder / "monthly_attribution.csv"):
        for key, book in BOOKS.items():
            yield (phase, book, date.fromisoformat(row["end_date"]),
                   number(row[key + "_turnover"], 20), number(row[key + "_net"], 20))


def literal(value):
    # The schema permits only simple tokens, dates and fixed-point numbers.
    if not re.fullmatch(r"[a-zA-Z0-9._-]+", str(value)):
        raise ValueError("Unexpected value in export")
    return f"'{value}'"


def build(root):
    yield "START TRANSACTION;"
    for name, phase in PHASES.items():
        for table, rows in (("sim_order", orders), ("ledger", ledgers), ("python_month", references)):
            source = rows(root / name, phase)
            while batch := list(islice(source, 750)):
                values = ["(" + ",".join(map(literal, row)) + ")" for row in batch]
                yield f"INSERT INTO {table} VALUES\n" + ",\n".join(values) + ";"
    yield "COMMIT;"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("study", type=Path, help="Directory containing diagnostic/ and holdout/")
    parser.add_argument("output", type=Path, help="New, untracked SQL file for a local test schema")
    args = parser.parse_args()
    payload = "\n".join(build(args.study)) + "\n"
    with args.output.open("x", encoding="utf-8", newline="\n") as out:
        out.write(payload)


if __name__ == "__main__":
    main()
