-- 故意展示直接关联带来的重复。错误列只用作反例。
SELECT COUNT(*) AS order_count,
       ROUND(SUM(l.fee),2) AS wrong_ledger_fee,
       ROUND(MAX(l.fee),2) AS single_ledger_fee,
       ROUND(SUM(o.fee),2) AS correct_order_fee
FROM ledger l JOIN sim_order o USING (phase,portfolio,trade_day)
WHERE l.phase='H' AND l.portfolio='keep' AND l.trade_day='2026-01-05';

-- 分开核对两侧的总量，防止漏掉无订单日或缺失日账。
SELECT (SELECT COUNT(*) FROM sim_order) AS orders_n,
       (SELECT COUNT(*) FROM ledger) AS ledgers_n,
       COUNT(*) AS joined_rows, SUM(order_count) AS retained_orders,
       SUM(order_count=0) AS no_order_days,
       MAX(ABS(buy_diff)) AS max_buy_diff, MAX(ABS(sell_diff)) AS max_sell_diff,
       MAX(ABS(fee_diff)) AS max_fee_diff, MAX(ABS(unfilled_diff)) AS max_count_diff,
       (SELECT COUNT(*) FROM exceptions) AS issues
FROM daily_check;
SELECT * FROM exceptions ORDER BY phase,portfolio,trade_day;

SELECT COUNT(*) AS compared_keys, SUM(result <> 'ok') AS issues,
       MAX(GREATEST(turnover_error,return_error)) AS max_ratio_error
FROM month_check;
SELECT * FROM month_check WHERE result <> 'ok' ORDER BY phase,portfolio,trade_day;
SELECT * FROM portfolio_summary ORDER BY phase,portfolio;
