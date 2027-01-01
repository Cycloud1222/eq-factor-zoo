-- 订单先聚合到与日账相同的粒度。未成交订单仍计入订单数，成交额为零。
CREATE VIEW order_daily AS
SELECT phase, portfolio, trade_day, COUNT(*) AS order_count,
       SUM(GREATEST(signed_amount,0)) AS buy_amt,
       SUM(GREATEST(-signed_amount,0)) AS sell_amt,
       SUM(fee) AS fee, SUM(signed_amount=0) AS unfilled
FROM sim_order
GROUP BY phase, portfolio, trade_day;

-- 以日账为主表保留无交易日。单独检查有订单但缺日账的情况。
CREATE VIEW daily_check AS
SELECT l.phase, l.portfolio, l.trade_day, l.nav,
       COALESCE(o.order_count,0) AS order_count,
       COALESCE(o.buy_amt,0) + COALESCE(o.sell_amt,0) AS traded,
       COALESCE(o.fee,0) AS fee,
       COALESCE(o.buy_amt,0) - l.buy_amt AS buy_diff,
       COALESCE(o.sell_amt,0) - l.sell_amt AS sell_diff,
       COALESCE(o.fee,0) - l.fee AS fee_diff,
       COALESCE(o.unfilled,0) - l.unfilled AS unfilled_diff
FROM ledger l LEFT JOIN order_daily o USING(phase,portfolio,trade_day);

CREATE VIEW exceptions AS
SELECT phase,portfolio,trade_day,'amount_or_count' AS reason,
       buy_diff,sell_diff,fee_diff,unfilled_diff
FROM daily_check
WHERE GREATEST(ABS(buy_diff),ABS(sell_diff),ABS(fee_diff)) >= 0.01 OR unfilled_diff<>0
UNION ALL
SELECT o.phase,o.portfolio,o.trade_day,'missing_ledger',NULL,NULL,NULL,NULL
FROM order_daily o LEFT JOIN ledger l USING(phase,portfolio,trade_day)
WHERE l.trade_day IS NULL;

-- 一条月末记录作为起点。按区间分开计算，两个区间在 2025-12-31 有重叠。
CREATE VIEW monthly_result AS
WITH ranked AS (
  SELECT phase,portfolio,trade_day,nav,
    ROW_NUMBER() OVER (PARTITION BY phase,portfolio,EXTRACT(YEAR_MONTH FROM trade_day)
                       ORDER BY trade_day DESC) AS rn,
    SUM(traded) OVER w AS volume_sum, SUM(fee) OVER w AS cost_sum,
    SUM(order_count) OVER w AS n_orders
  FROM daily_check
  WINDOW w AS (PARTITION BY phase,portfolio,EXTRACT(YEAR_MONTH FROM trade_day))
), ends AS (
  SELECT phase,portfolio,trade_day,nav,volume_sum,cost_sum,n_orders,
    LAG(nav) OVER (PARTITION BY phase,portfolio ORDER BY trade_day) AS prev_nav
  FROM ranked WHERE rn=1
)
SELECT phase,portfolio,trade_day,n_orders,cost_sum,prev_nav,nav,
       volume_sum / NULLIF(prev_nav,0) AS turnover,
       nav / NULLIF(prev_nav,0) - 1 AS net_return
FROM ends WHERE prev_nav IS NOT NULL;

CREATE VIEW portfolio_summary AS
SELECT phase,portfolio,COUNT(*) AS n_months,SUM(n_orders) AS n_orders,
       ROUND(SUM(cost_sum),2) AS fees_yuan,
       ROUND(100*AVG(turnover),6) AS mean_turnover_pct,
       ROUND(100*(EXP(SUM(LN(1+net_return)))-1),6) AS compound_net_pct
FROM monthly_result GROUP BY phase,portfolio;

-- 取双方月份的并集，检查日期不齐、零分母及指标超差。阈值使用原始比率。
CREATE VIEW month_check AS
WITH month_keys AS (
  SELECT phase,portfolio,trade_day FROM monthly_result
  UNION
  SELECT phase,portfolio,trade_day FROM python_month
)
SELECT k.phase,k.portfolio,k.trade_day,
       ABS(m.turnover-p.turnover) AS turnover_error,
       ABS(m.net_return-p.net_return) AS return_error,
       CASE
         WHEN m.trade_day IS NULL THEN 'missing_sql_month'
         WHEN p.trade_day IS NULL THEN 'missing_python_month'
         WHEN m.turnover IS NULL OR m.net_return IS NULL THEN 'invalid_nav'
         WHEN GREATEST(ABS(m.turnover-p.turnover),ABS(m.net_return-p.net_return)) >= 0.00000001
           THEN 'ratio_mismatch'
         ELSE 'ok'
       END AS result
FROM month_keys k
LEFT JOIN monthly_result m USING(phase,portfolio,trade_day)
LEFT JOIN python_month p USING(phase,portfolio,trade_day);
