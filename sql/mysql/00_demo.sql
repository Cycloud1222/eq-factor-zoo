-- MySQL 8.0 单条查询。所有数据都是为演示编造的，不读取或修改任何现有表。
-- 先预测四天的输出，再运行这条查询。第一天故意保留错误汇总列，比较 12.00 与 4.00。
WITH
demo_orders AS (
  SELECT 'H' AS phase, 'keep' AS portfolio, DATE '2026-01-05' AS trade_day, 1.25 AS fee
  UNION ALL SELECT 'H', 'keep', DATE '2026-01-05', 2.50
  UNION ALL SELECT 'H', 'keep', DATE '2026-01-05', 0.25
  UNION ALL SELECT 'H', 'keep', DATE '2026-01-07', 6.00
  UNION ALL SELECT 'H', 'keep', DATE '2026-01-08', 0.50
),
demo_ledger AS (
  SELECT 'H' AS phase, 'keep' AS portfolio, DATE '2026-01-05' AS trade_day, 4.00 AS fee
  UNION ALL SELECT 'H', 'keep', DATE '2026-01-06', 0.00
  UNION ALL SELECT 'H', 'keep', DATE '2026-01-07', 5.00
),
-- 错误示例，先连订单再加总日账，同一天的账单被重复计算。
bad AS (
  SELECT phase, portfolio, trade_day, SUM(l.fee) AS wrong_ledger_fee
  FROM demo_ledger l LEFT JOIN demo_orders o USING(phase,portfolio,trade_day)
  GROUP BY phase, portfolio, trade_day
),
-- 正确做法，先把订单汇总到每天每个组合一条。
daily AS (
  SELECT phase, portfolio, trade_day, COUNT(*) AS order_count, SUM(fee) AS order_fee
  FROM demo_orders GROUP BY phase, portfolio, trade_day
),
-- 两侧日期取并集，保留没有订单的日账，也保留找不到日账的订单。
all_days AS (
  SELECT phase, portfolio, trade_day FROM demo_ledger
  UNION
  SELECT phase, portfolio, trade_day FROM daily
)
SELECT k.phase, k.portfolio, k.trade_day,
       COALESCE(d.order_count,0) AS order_count, b.wrong_ledger_fee,
       l.fee AS ledger_fee, COALESCE(d.order_fee,0) AS order_fee,
       COALESCE(d.order_fee,0) - l.fee AS diff,
       CASE WHEN l.trade_day IS NULL THEN 'missing_ledger'
            WHEN ABS(COALESCE(d.order_fee,0) - l.fee) >= 0.01 THEN 'fee_mismatch'
            WHEN d.trade_day IS NULL THEN 'no_orders'
            ELSE 'ok' END AS result
FROM all_days k
LEFT JOIN daily d USING(phase,portfolio,trade_day)
LEFT JOIN demo_ledger l USING(phase,portfolio,trade_day)
LEFT JOIN bad b USING(phase,portfolio,trade_day)
ORDER BY k.phase, k.portfolio, k.trade_day;
