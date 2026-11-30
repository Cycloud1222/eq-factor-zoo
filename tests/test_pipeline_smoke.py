from dataclasses import replace

import numpy as np
import pandas as pd

from factor_zoo import pipeline
from factor_zoo.catalog import FACTOR_NAMES
from factor_zoo.config import load_settings
from factor_zoo.pipeline import run_demo


def test_demo_pipeline_runs_end_to_end(tmp_path) -> None:
    settings = load_settings("configs/base.yaml")
    settings = replace(
        settings,
        root=tmp_path,
        raw_dir=tmp_path / "raw",
        processed_dir=tmp_path / "processed",
        results_dir=tmp_path / "results",
        figures_dir=tmp_path / "figures",
    )
    outputs = run_demo(settings, n_stocks=40, n_days=800)
    assert not outputs["factors_neutral"].empty
    assert not outputs["ic_summary"].empty
    assert "selected_factors" in outputs


def test_factor_selection_ignores_later_features_and_unfinished_returns(tmp_path, monkeypatch) -> None:
    settings = load_settings("configs/base.yaml")
    walk_forward = {
        "design_end": "2020-03-31",
        "validation_end": "2020-06-30",
        "test_start": "2020-08-01",
    }
    settings = replace(
        settings,
        root=tmp_path,
        raw_dir=tmp_path / "raw",
        processed_dir=tmp_path / "processed",
        results_dir=tmp_path / "results",
        figures_dir=tmp_path / "figures",
        data={**settings.data, "walk_forward": walk_forward},
    )
    dates = pd.date_range("2020-01-01", periods=15, freq=pd.offsets.MonthEnd())
    codes = [f"sh.{600000 + index:06d}" for index in range(36)]
    keys = pd.MultiIndex.from_product([dates, codes], names=["date", "code"]).to_frame(index=False)
    rng = np.random.default_rng(4)
    factors = keys.assign(**{name: rng.normal(size=len(keys)) for name in FACTOR_NAMES})
    ranks = np.arange(len(codes))
    factors["ret_1m"] = np.tile(ranks, len(dates))
    panel = keys.assign(open=100.0, close=np.concatenate([
        100 + np.roll(ranks, index % 3) for index in range(len(dates))
    ]))
    monkeypatch.setattr(pipeline.data, "build_universe", lambda *args, **kwargs: keys.assign(
        industry="test", eligible=True
    ))
    monkeypatch.setattr(pipeline.factor_module, "compute_factors", lambda *args: factors)
    monkeypatch.setattr(pipeline.neutralize, "neutralize_factors", lambda data, **kwargs: data)

    baseline = pipeline.run_research(settings, panel, pd.DataFrame(), prefix="baseline")
    assert "ret_1m" in baseline["selected_factors"]["factor"].values
    counts = baseline["ic_by_period"].query("factor == 'ret_1m'").set_index("period")["n_dates"]
    # Mar and Jun returns finish in later periods. July is before test_start.
    assert counts.to_dict() == {"design": 2, "validation": 2, "test": 7}
    sensitivity = baseline["backtest_cost_sensitivity"]
    assert sensitivity["cost_bps"].tolist() == [0, 10, 20, 30]
    assert sensitivity["months"].tolist() == [7, 7, 7, 7]
    # The benchmark universe is unchanged, so its holdout turnover is just the first purchase.
    gross = baseline["backtest_series"].loc[lambda x: x.date.ge("2020-08-01"), "benchmark_return"]
    net = gross.to_numpy().copy()
    net[0] -= 10 / 10000
    np.testing.assert_allclose(sensitivity.iloc[1]["benchmark_net_annual"], np.prod(1 + net) ** (12 / 7) - 1)

    later = panel["date"].gt(pd.Timestamp(walk_forward["validation_end"]))
    panel.loc[later, "close"] = 240 - panel.loc[later, "close"]
    for name in FACTOR_NAMES:
        factors.loc[later, name] = factors.loc[later, "ret_1m"].to_numpy()
    changed = pipeline.run_research(settings, panel, pd.DataFrame(), prefix="changed")

    assert not baseline["ic_daily"].equals(changed["ic_daily"])
    pd.testing.assert_frame_equal(baseline["correlation"], changed["correlation"])
    pd.testing.assert_frame_equal(baseline["selected_factors"], changed["selected_factors"])
    pd.testing.assert_frame_equal(
        baseline["ic_by_period"].query("period != 'test'"),
        changed["ic_by_period"].query("period != 'test'"),
    )

    short_split = {**walk_forward, "design_end": "2020-02-29", "validation_end": "2020-04-30"}
    short_settings = replace(settings, data={**settings.data, "walk_forward": short_split})
    rerun = pipeline.run_research(short_settings, panel, pd.DataFrame(), prefix="baseline")
    assert rerun["selected_factors"].empty
    for name in ("selected_factors", "weights", "backtest_series", "backtest_metrics", "backtest_cost_sensitivity"):
        assert not (settings.results_dir / f"baseline_{name}.csv").exists()
