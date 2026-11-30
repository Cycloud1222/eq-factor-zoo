# EQ-FACTOR-01 A 股价量因子库与样本外成本检验

基于 **1,262 个证券代码**的历史行情构建并检验 **24 个价量因子**。先在设计期和验证期筛选因子，再用 **2024–2025 年的 23 期样本外数据**检验六因子多头组合。策略和样本池等权基准各按自身换手扣除相同费率。

## 样本研究结论

| 单边费率 | 策略净年化 | 等权净年化 | 策略净年化减基准 |
|---:|---:|---:|---:|
| 0 bps | 22.69% | 21.17% | +1.52 个百分点 |
| 10 bps | 21.12% | 21.10% | +0.02 个百分点 |
| 20 bps | 19.56% | 21.02% | −1.47 个百分点 |
| 30 bps | 18.02% | 20.95% | −2.93 个百分点 |

**10 bps 时组合与基准基本持平，20 bps 时组合落后。** 按目标权重变化估算，策略与等权基准的月均换手分别为 109.23% 和 5.67%。样本研究已完成，结论适用于当前行情覆盖和回测假设。

[样本研究报告](docs/reports/sample_results_2026-11-18.md) · [四档成本结果 CSV](results/tables/sample_backtest_cost_sensitivity.csv) · [自动报告与净值图](docs/reports/sample_factor_zoo_report.md)

## 快速开始

```powershell
python -m pip install -e ".[dev]"

# 用合成数据验证全部流程
factor-zoo demo --stocks 80 --days 1500

# 真实数据：先验证小批量，再全量
factor-zoo download-stock-lists
factor-zoo download-daily --limit 20 --offset 0
factor-zoo download-industry
factor-zoo build-panel
factor-zoo build-universe
factor-zoo research
factor-zoo report
```

当前已有的真实样本运行使用 `configs/sample_2020.yaml`：

```powershell
factor-zoo --config configs/sample_2020.yaml build-panel --force
factor-zoo --config configs/sample_2020.yaml build-universe --force
factor-zoo --config configs/sample_2020.yaml research --prefix sample
factor-zoo --config configs/sample_2020.yaml report --prefix sample
```

也可以直接调用模块：

```powershell
python -m factor_zoo.cli demo
```

## 数据

- 主数据源：BaoStock，前复权关闭，使用后复权日线；BaoStock 的 `turn` 和 `amount` 用于构造流通市值代理。
- 股票列表：每月末的历史股票列表并集，避免只使用当前股票池。
- 行业：决策日使用当时最近的历史行业快照，并记录快照年龄。当前样本使用年度快照。
- 规模代理：`float_mcap_proxy = amount / (turn / 100)`；使用前应与 AKShare 或 Wind 的流通市值抽样核对。

原始数据和缓存不进入 Git。详见 [研究设计](docs/RESEARCH_DESIGN.md) 和 [因子目录](docs/FACTOR_CATALOG.md)。

## 研究口径

- 已发布样本：2020–2021 年设计，2022–2023 年验证，2024–2025 年样本外。扩展研究的时间范围由 `configs/base.yaml` 定义。
- 股票池：每月末上市满 120 个交易日、非 ST、正常交易、过去 20 日成交额中位数不低于 2,000 万元。
- 因子：24 个价量因子，先 winsorize 再对 log 规模和行业虚拟变量回归取残差。
- 评价：RankIC、ICIR、Newey–West t 值、Q1–Q5、Q5−Q1、long-only 超额、1/3/6/12 个月衰减、因子相关性聚类、Benjamini–Hochberg 校正。
- 组合：按设计期和验证期 ICIR 方向一致性筛选，经相关性去重后最多合成 6 个因子。主组合做多综合分数最高的 10%，另报告单因子分层收益差。
- 筛选时间边界：设计和验证期只统计各自截止日前已完成持有期的收益标签，截止日收盘可用的标签也计入。相关性去重只用截至验证期末的因子值。测试期按配置的 `test_start` 开始，只用于评价。`ic_by_period` 采用上述分期口径，`ic_daily` 保留完整可算的逐月 IC。
- 交易：月末收盘生成信号，下一交易日开盘建仓。策略与月末合格股票等权基准各按相邻目标权重的绝对变化量之和计换手，并以同一单边费率扣费。样本外从空仓开始，报告 0/10/20/30 bps 成本敏感性。
- 回测口径：`backtest_series` 的 `benchmark_return` 为等权基准毛收益，`benchmark_net_return` 为净收益，`excess_return` 为两边净收益差。`backtest_cost_sensitivity` 的净年化差为两边分别复利年化后的收益差。换手使用目标权重变化的近似，暂不模拟收益导致的权重漂移及成交滑点。单只持仓缺少收益标签时按零收益记账，目标权重仍计入换手。

## 目录

```text
configs/                 研究参数
factor_zoo/              数据、因子、评价、组合、报告和 CLI
data/raw/                下载的原始数据（不提交）
data/processed/          面板、股票池、因子（不提交）
results/tables/          IC、分组、衰减、回测结果
results/figures/         报告图表
docs/                    研究设计、因子目录和报告
tests/                   合成数据单元测试
```

## 重要限制

1. 先完成数据闸门再解释结果：全历史股票列表、足够的行业快照、月度覆盖和规模代理校验。当前 1,262 代码样本只是阶段性结果。
2. 若依据已观察的测试结果调整因子或组合参数，需要重新划定测试区间。
3. 当前是日频研究和月频调仓，不包含分钟级、订单簿或实盘执行。
4. 规模代理是从换手率反推的近似值；没有通过抽样校验前不要把规模中性化结果当作最终结论。
5. 101 因子不是本项目的主线；后续如加入，只能作为独立扩展并重新预注册。

全量数据补数状态见 [数据扩展状态](docs/reports/data_expansion_status_2026-11-18.md)。

## 验证

```powershell
python -m pytest tests -q
```

CI 使用同一套合成数据测试，不会下载外部行情。
