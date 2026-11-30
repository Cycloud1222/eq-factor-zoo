import numpy as np
import pandas as pd

from factor_zoo.evaluate import backtest_cost_sensitivity, backtest_long_only


def test_backtest_subtracts_turnover_cost() -> None:
    weights = pd.DataFrame({
        "date": [pd.Timestamp("2025-01-31")],
        "code": ["sh.600000"],
        "weight": [0.5],
    })
    labels = pd.DataFrame({
        "date": [pd.Timestamp("2025-01-31")],
        "code": ["sh.600000"],
        "forward_return": [0.1],
    })
    series, metrics = backtest_long_only(weights, labels, cost_bps=10)
    assert np.isclose(series.iloc[0]["gross_return"], 0.05)
    assert np.isclose(series.iloc[0]["cost"], 0.0005)
    assert np.isclose(series.iloc[0]["net_return"], 0.0495)
    assert not metrics.empty


def test_strategy_and_signal_date_benchmark_pay_for_their_own_turnover() -> None:
    january, february = pd.to_datetime(["2025-01-31", "2025-02-28"])
    alpha, beta, gamma = "sh.600000", "sh.600001", "sh.600002"
    weights = pd.DataFrame([(january, alpha, 1.0), (february, beta, 1.0)],
                           columns=["date", "code", "weight"])
    universe = pd.DataFrame(
        [(january, alpha), (january, beta), (february, beta), (february, gamma)],
        columns=["date", "code"],
    )
    labels = pd.DataFrame(
        [(january, alpha, 0.10), (january, beta, 0.04), (february, beta, 0.02)],
        columns=["date", "code", "forward_return"],
    )
    series, metrics = backtest_long_only(weights, labels, cost_bps=10, periods_per_year=2,
                                         benchmark_universe=universe)

    # Gamma had no label. It still receives half the February benchmark weight.
    np.testing.assert_allclose(series["turnover"], [1.0, 2.0])
    np.testing.assert_allclose(series["benchmark_turnover"], [1.0, 1.0])
    np.testing.assert_allclose(series["benchmark_return"], [0.07, 0.01])
    np.testing.assert_allclose(series["net_return"], [0.099, 0.018])
    np.testing.assert_allclose(series["benchmark_net_return"], [0.069, 0.009])
    np.testing.assert_allclose(series["excess_return"], [0.030, 0.009])
    benchmark_net = 1.069 * 1.009 - 1
    assert np.isclose(metrics.set_index("series").at["benchmark", "annual_return"], benchmark_net)

    sensitivity = backtest_cost_sensitivity(series, [0, 10, 20, 30], periods_per_year=2)
    free = sensitivity.iloc[0]
    assert free["strategy_net_annual"] == free["strategy_gross_annual"]
    assert free["benchmark_net_annual"] == free["benchmark_gross_annual"]
    assert sensitivity["months"].tolist() == [2, 2, 2, 2]
    assert sensitivity["annual_net_excess"].is_monotonic_decreasing
    assert np.isclose(sensitivity.iloc[1]["annual_net_excess"], 1.099 * 1.018 - 1 - benchmark_net)
