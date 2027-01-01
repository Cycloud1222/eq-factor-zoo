# A 股多因子调仓与交易成本分析

[项目首页](../../README.md) · [核对 SQL](02_reconcile.sql) · [索引实验](03_index.sql) · [执行计划](results/explain_analyze.txt) · [逐月对照](results/monthly.csv)

优先保留已有持仓，能减少多少换手和交易费用？项目用 Python 模拟月度调仓，用 **MySQL** 汇总逐笔订单、关联日账，计算 3 个组合在 34 个月内的月度双边换手率与净收益率。通过联合索引优化单个组合的月度费用查询，索引访问节点实际返回的行数从 **17,131 降至 121**。

| 数据 | 订单 | 日账 | 组合与月份 | 用途 |
| --- | ---: | ---: | --- | --- |
| [回测结果快照](results/checks.txt) | 53,154 | 2,052 | 3 个组合 × 34 个月 | 核验下文的数字和执行计划 |
| [公开合成示例](demo.sql) | 1,920 | 26 | 2 个组合 × 6 个月 | 本地重跑同一套 SQL，含异常测试 |

## 先试一条查询

将 [00_demo.sql](00_demo.sql) 整条复制到 MySQL 客户端执行。它用 CTE 构造四天的数据，无需建表或下载行情。第一天的三笔订单合计 4 元，直接累加日账会得到 12 元。其余三天依次展示无订单、相差 1 元和订单缺日账。

## 按日汇总订单，核对成交额和费用

2026 年 1 月 5 日，留仓组合有 121 笔订单，日账只记了一次费用。直接关联后累加日账费用，会把约 999 元算成 120,879.12 元。用 CTE 按研究区间、组合和交易日汇总订单，再关联日账，每条日账只参与一次计算。

 [订单表](01_schema.sql)每行一笔委托，未成交的委托也保留。日账每个研究区间、组合和交易日只有一行。两个区间都出现了 2025-12-31，关联时必须保留区间字段。订单主键里的源行号只用于定位当前快照。

```sql
WITH by_day AS (
    SELECT phase, portfolio, trade_day, SUM(fee) AS cost
    FROM sim_order
    GROUP BY phase, portfolio, trade_day
)
SELECT l.phase, l.portfolio, l.trade_day, COALESCE(o.cost, 0) - l.fee AS diff
FROM ledger l LEFT JOIN by_day o USING (phase, portfolio, trade_day)
WHERE ABS(COALESCE(o.cost, 0) - l.fee) >= 0.01;
```

核对时以日账为左表，1,950 条无订单日账也会参与比较。[完整核对](02_reconcile.sql)还从订单反查缺失日账，并逐日比较买入额、卖出额、费用和未成交笔数。三项金额的绝对差均小于 0.01 元，未成交笔数一致。[事务测试](05_fault_test.sql)分别引入 1 元费用差和一笔缺日账的订单，查询各命中一条，回滚后异常数为 0。

## 用窗口函数计算月度双边换手率和净收益率

在 CTE 中按区间、组合和自然月分组，用 `ROW_NUMBER()` 按交易日倒序编号。保留各组最后一个交易日，再用 `LAG()` 取上月末净值。两个区间各有 3 个组合，108 行月末记录中有 6 行是期初值，得到 102 组月度结果。

- 月双边换手率等于月内买入额与卖出额之和除以上月末净值。
- 月净收益率等于本月末净值除以上月末净值再减 1。净值已扣费。
- 按区间、组合和月末日期对齐 MySQL 与 Python 的结果，检查缺行和数值差异。102 组记录齐全，两项比率的绝对差均小于 10⁻⁸。[逐月 CSV](results/monthly.csv) 中 `python_` 开头的列为参照值，比率以小数表示。

## 单月费用查询的执行计划

查询留出期留仓组合 2026 年 1 月的费用。区间和组合是等值条件，交易日是范围条件，因此按 `(phase, portfolio, trade_day)` 建立联合索引。下表比较建立索引前后[同一条查询](03_index.sql)的执行计划。

| 访问方式 | 索引节点实际返回行数 | 符合条件的订单 | 费用合计（元） |
| --- | ---: | ---: | ---: |
| 主键按区间查找，再过滤组合和日期 | 17,131 | 121 | 999.00 |
| 联合索引按日期范围扫描 | 121 | 121 | 999.00 |

在 [`EXPLAIN ANALYZE` 的输出](results/explain_analyze.txt)中，两个索引节点的 `loops` 均为 1。对比的是节点的实际行数，两次汇总值在取整前也相同。单次执行耗时受缓存和运行环境影响，行数变化不能换算为提速倍数。

## 留仓能降低交易费用吗

每个研究区间内，三个组合各从 100 万元模拟资金起步，单边费率为 0.1%（10 bps）。原规则每月重选前 10%，留仓规则优先保留仍在前 15% 的持仓，再按排名补足原定数量。

历史诊断期的 23 个月内，原规则和优先留仓的月均双边换手率分别为 109.63% 和 83.60%。按未取整数据计算，优先留仓的累计净收益率高 1.98 个百分点。下表列出 2026 年 1–11 月独立留出期的结果。

| 组合 | 月均双边换手率 | 累计模拟费用（元） | 累计净收益率 |
| --- | ---: | ---: | ---: |
| 原规则 | 109.03% | 11,917.28 | −7.05% |
| 优先留仓 | 85.11% | 9,331.27 | −6.80% |
| 等权对照 | 18.55% | 2,062.32 | −7.62% |

优先留仓比原规则少支付 **2,586.01 元**，两组仍有亏损。调整规则也会改变持仓，不能把收益差全部归因于费用。[组合汇总](results/portfolios.csv)中，D 为历史诊断期（2024-02 至 2025-12），H 为独立留出期。base、keep、equal 依次对应表中三个组合。带 `_pct` 后缀的数值以百分比表示。

## 重跑合成示例

在仓库根目录启动 MySQL 8.0 的 `mysql` 客户端，建议使用实测的 8.0.46。以下操作会建表、建视图和添加索引。请使用新建的空测试库。如果库名已占用，请换一个新名称。

```sql
CREATE DATABASE factor_audit_demo;
USE factor_audit_demo;
SOURCE sql/mysql/demo.sql
```

`SOURCE` 是命令行客户端指令。使用图形客户端时，按 [demo.sql](demo.sql) 中的顺序逐个执行文件，保持同一个连接。示例中应看到 1,920 笔订单、26 条日账、12 组月报，两次费用合计均为 120 元。两次异常测试各返回一条记录，最后 `remaining_issues = 0`。优化器的访问方式可能随版本和统计信息变化。

## 数据来源与校验方法

Python 模拟交易并生成订单和日账，MySQL 负责订单对账、月度指标计算与费用查询。使用 Codex 辅助编写和测试代码。项目首页的样本研究按目标权重变化估算换手，本页按模拟买卖成交额和上月末净值计算双边换手率。

原始订单、持仓及行情未发布，`factor-zoo demo` 也不生成这些输入。可以用上面的合成数据运行完整 SQL 流程，或用下面的命令检查公开月表的完整性、净值衔接、Python 对照值和各组合汇总。

```shell
python -m pytest tests/test_mysql_results.py -q
```

<details>
<summary>已有同格式的回测输出时，如何导入完整数据</summary>

[转换脚本](export_inputs.py) 使用项目依赖 PyArrow。输入目录下的 `diagnostic/` 和 `holdout/` 各含三份文件。脚本按列名读取。

| 输入文件 | 使用字段 |
| --- | --- |
| `orders.parquet` | `book, trade_date, code, signed_notional, fee`，交易日为时间戳 |
| `daily_ledger.csv` | `date, book, nav, buy, sell, fee, blocked_orders` |
| `monthly_attribution.csv` | `end_date` 和三组 `{book}_turnover`、`{book}_net` |

`book` 取值为 `original`、`buffer`、`benchmark`。用本地研究目录替换下方路径，先创建已被 Git 忽略的 `data/` 目录。脚本只生成本地 INSERT 语句，不连接数据库，不覆盖已有文件。

```shell
python -c "from pathlib import Path; Path('data').mkdir(exist_ok=True)"
python sql/mysql/export_inputs.py /path/to/turnover data/audit_inputs.sql
```

新建另一个空库，先执行 [01_schema.sql](01_schema.sql)，再导入 `data/audit_inputs.sql`，然后执行 [02_reconcile.sql](02_reconcile.sql)、[03_index.sql](03_index.sql) 和 [04_checks.sql](04_checks.sql)。故障注入只用于测试库。比较计划前先确认有相应日期和组合的订单。导出文件含明细，请留在本地。

</details>
