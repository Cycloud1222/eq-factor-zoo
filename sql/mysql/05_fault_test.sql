-- 在临时实例的事务内制造一笔费用差异，核验后回滚。测试专用。
START TRANSACTION;
UPDATE sim_order
SET fee = fee + 1.00
WHERE phase='H' AND portfolio='base' AND trade_day='2026-01-05'
ORDER BY source_line LIMIT 1;
SELECT * FROM exceptions ORDER BY phase,portfolio,trade_day;
ROLLBACK;

-- 新插入一个没有对应日账的测试订单，整个事务结束后回滚。
START TRANSACTION;
INSERT INTO sim_order (phase,source_line,portfolio,trade_day,symbol,signed_amount,fee)
VALUES ('H',0,'keep','2099-01-01','test',100,0.10);
SELECT * FROM exceptions ORDER BY phase,portfolio,trade_day;
ROLLBACK;

SELECT COUNT(*) AS remaining_issues FROM exceptions;
