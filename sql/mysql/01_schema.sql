-- 在一次性工作库中运行。金额列保留小数，完成汇总之后再四舍五入。
CREATE TABLE sim_order (
  phase CHAR(1) NOT NULL,
  source_line INT UNSIGNED NOT NULL,
  portfolio VARCHAR(8) NOT NULL,
  trade_day DATE NOT NULL,
  symbol VARCHAR(16) NOT NULL,
  signed_amount DECIMAL(28,12) NOT NULL,
  fee DECIMAL(26,12) NOT NULL,
  PRIMARY KEY (phase,source_line)
) ENGINE=InnoDB;
CREATE TABLE ledger (
  phase CHAR(1) NOT NULL,
  portfolio VARCHAR(8) NOT NULL,
  trade_day DATE NOT NULL,
  nav DECIMAL(28,12) NOT NULL,
  buy_amt DECIMAL(28,12) NOT NULL,
  sell_amt DECIMAL(28,12) NOT NULL,
  fee DECIMAL(26,12) NOT NULL,
  unfilled INT UNSIGNED NOT NULL,
  PRIMARY KEY(phase,portfolio,trade_day)
) ENGINE=InnoDB;

-- Python 月报仅用于核对，不参加 SQL 的月度计算。
CREATE TABLE python_month (
  phase CHAR(1) NOT NULL,
  portfolio VARCHAR(8) NOT NULL,
  trade_day DATE NOT NULL,
  turnover DECIMAL(32,20) NOT NULL,
  net_return DECIMAL(32,20) NOT NULL,
  PRIMARY KEY (phase,portfolio,trade_day)
) ENGINE=InnoDB;
