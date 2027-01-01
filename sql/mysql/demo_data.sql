-- 纯合成样本。每月相同金额的买卖各占一半，净值只随费用下降。
-- 每笔成交额 1,000 元，费用 1 元。下方日账和月报按公式构造，不从订单回填。
CREATE TEMPORARY TABLE demo_calendar (
  m INT PRIMARY KEY, rebalance DATE NOT NULL, month_end DATE NOT NULL
);
INSERT INTO demo_calendar VALUES
  (1,'2026-01-05','2026-01-30'), (2,'2026-02-02','2026-02-27'),
  (3,'2026-03-02','2026-03-31'), (4,'2026-04-01','2026-04-30'),
  (5,'2026-05-06','2026-05-29'), (6,'2026-06-01','2026-06-30');

CREATE TEMPORARY TABLE demo_books (portfolio VARCHAR(8) PRIMARY KEY, n INT NOT NULL);
INSERT INTO demo_books VALUES ('base',200), ('keep',120);

INSERT INTO sim_order (phase,source_line,portfolio,trade_day,symbol,signed_amount,fee)
WITH RECURSIVE seq AS (
  SELECT 1 AS i UNION ALL SELECT i+1 FROM seq WHERE i<200
)
SELECT 'H', ROW_NUMBER() OVER (ORDER BY c.m,b.portfolio,s.i),
       b.portfolio,c.rebalance,CONCAT('DEMO',s.i),
       IF(MOD(s.i,2)=0,1000,-1000),1
FROM demo_calendar c CROSS JOIN demo_books b
JOIN seq s ON s.i<=b.n;

-- 每个账户一行期初值，每月分别生成交易日及无交易的月末行。
INSERT INTO ledger
SELECT 'H',portfolio,'2025-12-31',1000000,0,0,0,0 FROM demo_books;
INSERT INTO ledger
SELECT 'H',b.portfolio,c.rebalance,1000000-c.m*b.n,500*b.n,500*b.n,b.n,0
FROM demo_calendar c CROSS JOIN demo_books b;
INSERT INTO ledger
SELECT 'H',b.portfolio,c.month_end,1000000-c.m*b.n,0,0,0,0
FROM demo_calendar c CROSS JOIN demo_books b;

-- 替代外部 Python 月报，按已知参数独立计算预期换手率及净收益率。
INSERT INTO python_month
SELECT 'H', b.portfolio,c.month_end,
       CAST(1000*b.n AS DECIMAL(32,16)) / (1000000-(c.m-1)*b.n),
       CAST(-b.n AS DECIMAL(32,16)) / (1000000-(c.m-1)*b.n)
FROM demo_calendar c CROSS JOIN demo_books b;

DROP TEMPORARY TABLE demo_calendar, demo_books;
