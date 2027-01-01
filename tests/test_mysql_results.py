"""Cross-check the published aggregates without a MySQL service or private order files."""

import csv
from collections import defaultdict
from datetime import date
from decimal import Decimal
from pathlib import Path

RESULTS = Path(__file__).resolve().parents[1] / "sql" / "mysql" / "results"


def read_rows(name):
    with (RESULTS / name).open(encoding="utf-8", newline="") as source:
        return list(csv.DictReader(source))


def test_monthly_sql_matches_python_and_portfolio_totals():
    months = read_rows("monthly.csv")
    totals = read_rows("portfolios.csv")
    groups = defaultdict(list)
    for row in months:
        groups[row["phase"], row["portfolio"]].append(row)
        for metric in ("turnover", "net_return"):
            assert abs(Decimal(row[metric]) - Decimal(row["python_" + metric])) < Decimal("1e-8")
        computed = Decimal(row["nav"]) / Decimal(row["prev_nav"]) - 1
        assert abs(computed - Decimal(row["net_return"])) < Decimal("1e-12")

    expected = {(p, b) for p in ("D", "H") for b in ("base", "keep", "equal")}
    assert set(groups) == {(t["phase"], t["portfolio"]) for t in totals} == expected
    assert len(months) == 102 and len(totals) == 6
    assert sum(int(m["n_orders"]) for m in months) == 53154

    for total in totals:
        key = (total["phase"], total["portfolio"])
        rows = sorted(groups[key], key=lambda r: r["trade_day"])
        first, count = (2024 * 12 + 2, 23) if key[0] == "D" else (2026 * 12 + 1, 11)
        dates = [date.fromisoformat(r["trade_day"]) for r in rows]
        assert [d.year * 12 + d.month for d in dates] == list(range(first, first + count))
        assert len(rows) == int(total["n_months"])
        assert Decimal(rows[0]["prev_nav"]) == 1_000_000
        for before, after in zip(rows, rows[1:]):
            assert Decimal(before["nav"]) == Decimal(after["prev_nav"])
        assert sum(int(r["n_orders"]) for r in rows) == int(total["n_orders"])
        fees = sum(Decimal(r["cost_sum"]) for r in rows)
        assert round(fees, 2) == Decimal(total["fees_yuan"])
        mean = sum(Decimal(r["turnover"]) for r in rows) * 100 / len(rows)
        gain = (Decimal(rows[-1]["nav"]) / Decimal(rows[0]["prev_nav"]) - 1) * 100
        assert round(mean, 6) == Decimal(total["mean_turnover_pct"])
        assert round(gain, 6) == Decimal(total["compound_net_pct"])
