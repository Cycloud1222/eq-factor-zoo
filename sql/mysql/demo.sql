-- 在仓库根目录启动 mysql 客户端，先选择一个新建的空数据库。
-- 只有这份脚本使用 mysql 客户端的 SOURCE 命令。可在其他客户端按顺序逐个执行文件。
SOURCE sql/mysql/01_schema.sql
SOURCE sql/mysql/demo_data.sql
SOURCE sql/mysql/02_reconcile.sql
SOURCE sql/mysql/03_index.sql
SOURCE sql/mysql/04_checks.sql
SOURCE sql/mysql/05_fault_test.sql
