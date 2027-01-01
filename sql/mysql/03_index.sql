-- 两次执行完全相同的汇总。先看费用，再看索引访问节点的 actual rows 和 loops。
ANALYZE TABLE sim_order;
SELECT SUM(fee) AS fee_total FROM sim_order
WHERE phase='H' AND portfolio='keep'
  AND trade_day >= '2026-01-01' AND trade_day < '2026-02-01';
EXPLAIN ANALYZE
SELECT SUM(fee) AS fee_total FROM sim_order
WHERE phase='H' AND portfolio='keep'
  AND trade_day >= '2026-01-01' AND trade_day < '2026-02-01';

CREATE INDEX idx_book_day ON sim_order(phase,portfolio,trade_day);
ANALYZE TABLE sim_order;
SELECT SUM(fee) AS fee_total FROM sim_order
WHERE phase='H' AND portfolio='keep'
  AND trade_day >= '2026-01-01' AND trade_day < '2026-02-01';
EXPLAIN ANALYZE
SELECT SUM(fee) AS fee_total FROM sim_order
WHERE phase='H' AND portfolio='keep'
  AND trade_day >= '2026-01-01' AND trade_day < '2026-02-01';
