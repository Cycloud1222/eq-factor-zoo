# EQ-FACTOR-01 A 股价量因子库与样本外成本检验

基于 **1,262 个证券代码**的历史行情构建并检验 **24 个价量因子**。先在设计期和验证期筛选因子，再用 **2024–2025 年的 23 期样本外数据**检验六因子多头组合。策略和样本池等权基准各按自身换手扣除相同费率。

**[A 股多因子调仓与交易成本分析](sql/mysql/)** · [只读 SQL 示例](sql/mysql/00_demo.sql) · [执行计划原文](sql/mysql/results/explain_analyze.txt)

用 **MySQL** 按研究区间、组合和交易日汇总 **53,154 笔模拟订单**，关联 **2,052 条日账**核对成交额与费用。用 CTE 和窗口函数计算 3 个组合的月度双边换手率与净收益率，覆盖 34 个月。

## 样本研究结论

| 单边费率 | 策略净年化 | 等权净年化 | 策略净年化减基准 |
|---:|---:|---:|---:|
| 0 bps | 22.69% | 21.17% | +1.52 个百分点 |
| 10 bps | 21.12% | 21.10% | +0.02 个百分点 |
| 20 bps | 19.56% | 21.02% | −1.47 个百分点 |
| 30 bps | 18.02% | 20.95% | −2.93 个百分点 |

**10 bps 时组合与基准基本持平，20 bps 时组合落后。** 按目标权重变化估算，策略与等权基准的月均换手分别为 109.23% 和 5.67%。样本研究已完成，结论适用于当前行情覆盖和回测假设。

[样本研究报告](docs/reports/sample_results_2026-11-18.md) · [四档成本结果 CSV](results/tables/sample_backtest_cost_sensitivity.csv) · [自动报告与净值图](docs/reports/sample_factor_zoo_report.md)

## A 股多因子调仓与交易成本分析

原规则每月重选排名前 10% 的股票，留仓规则优先保留仍在前 15% 的持仓。按单边费率 0.1%（10 bps）计算，在 23 个月的历史诊断期内，优先留仓使月均双边换手率从 109.63% 降至 83.60%，累计净收益率提高 1.98 个百分点。

在 2026 年 1–11 月的独立留出期，优先留仓组合比原规则**少支付 2,586.01 元模拟费用**。月均双边换手率从 109.03% 降至 85.11%，累计净收益率从 −7.05% 变为 −6.80%，两组均亏损。

| 要验证的问题 | 方法和结果 |
| --- | --- |
| [怎样避免重复计费](sql/mysql/04_checks.sql) | 121 笔订单对应 1 条日账。直接关联后累加日账费用会把约 999 元算成 120,879.12 元。先汇总订单再关联，买入额、卖出额和费用的逐日绝对差均小于 0.01 元。 |
| [如何计算月度指标](sql/mysql/02_reconcile.sql) | 用 `ROW_NUMBER()` 选出每月最后一个交易日，再用 `LAG()` 取上月末净值。[102 组月度结果](sql/mysql/results/monthly.csv)均通过校验。 |
| [联合索引有何作用](sql/mysql/03_index.sql) | 查询留仓组合 2026 年 1 月的费用时，`EXPLAIN ANALYZE` 显示索引访问节点实际返回的行数从 **17,131 降至 121**，费用合计不变。 |

这里按模拟成交额和上月末净值计算换手。上方样本研究按目标权重变化估算换手，两套结果分开解读。完整订单保留在本地，仓库提供[合成数据演示和复核步骤](sql/mysql/README.md)及[各组合汇总](sql/mysql/results/portfolios.csv)。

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
sql/mysql/               模拟订单对账、查询优化、合成示例和结果快照
tests/                   合成数据单元测试与 MySQL 汇总结果校验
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

CI 运行合成数据测试，并核验公开的 MySQL 月度结果与组合汇总。测试无需数据库服务，也不会下载外部行情。运行 SQL 演示的步骤见 [MySQL 说明](sql/mysql/README.md)。
