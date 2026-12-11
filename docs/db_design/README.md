# 《基于AI智能体的多上市公司财务报表总览与分析系统》数据库设计交付说明（V2.0）

> **版本基线**：V2.0（2026-12-09，对应需求口径变更 **CR-02**：由单一虚构主体全面升级为多真实上市公司公开财报总览与分析系统）。  
> **数据原则**：数据库 DDL 与初始化脚本仅包含 40 张业务表结构、5 家 A 股真实上市公司档案与系统标准元数据，严禁伪造虚构财务报表数字；各公司 2022–2026 法定报告期真实三大报表数据由公开财报同步流程（东方财富证券 F10 公开接口，底层对接沪深交易所 CAS 合并报表）统一采入 `db/ai_fas.db`。

---

## 一、交付物清单

| 交付类型 | 文件路径 | 说明 |
|---|---|---|
| **ER图文件（概念模型）** | `er/ai_fas_er_conceptual.drawio` / `.svg` / `.png` | Chen 表示法概念 ER 图，覆盖 10 大业务域核心实体与联系 |
| **ER图文件（逻辑模型）** | `er/ai_fas_er_logical.drawio` / `.svg` / `.png` | 分域逻辑 ER 图，包含实体关系、主键/外键/唯一约束与字段类型 |
| **数据库脚本（PostgreSQL 14）** | `sql/ai_fas_pg14.sql` | **V2.0 已升级**：契合 SRS V2.0 技术栈（PostgreSQL 14 / UTF-8），含完整 40 张表 DDL、V2.0 全部新增列、中文表/列 `COMMENT`、部分唯一索引 `uq_stmt_header_one_active`、干净 V2.0 元数据及序列重置 |
| **数据库脚本（MySQL 8.0/5.7）** | `sql/ai_fas_mysql.sql` / `sql/ai_fas_mysql_full.sql` | **V2.0 已升级**：`ai_fas_mysql.sql` 为结构+种子脚本（补齐全部 40 表、14 项指标与 5 维权重）；`ai_fas_mysql_full.sql` 为含 5 家真实上市公司 90 份生效合并报表及全部计算明细的完整 MySQL 交付导出脚本 |
| **数据库脚本（SQLite 3）** | `sql/ai_fas_sqlite.sql` | **V2.0 已升级**：完整 40 张表 DDL、V2.0 新增列、CR-01 部分唯一索引及干净 V2.0 元数据，已通过 Python `sqlite3` 零错误建表与 `PRAGMA integrity_check` / `PRAGMA foreign_key_check` 校验 |
| **实体数据库文件** | `db/ai_fas.db` | 由公开财报采入流程统一构建与同步的 SQLite 3 实库（本数据库设计重构阶段保留接口兼容，不覆盖已采入/待采入的实库数据） |
| **数据库表字典（V2.0 XLSX）** | `ai_fas_db_v2.xlsx` | **V2.0 新增**：因当前 Python 环境仅安装 `openpyxl`（未安装旧式 `.xls` 写库 `xlwt`），参照 `shengyadb.xls` 15 列规范样式生成完整 41 页工作簿（`目录索引` + 40 张业务表），并对 V2.0 新增字段以浅琥珀色高亮及追加日期/原因标注；原有 `ai_fas_db.xls` 仅作为 V1.0 历史归档留存 |

---

## 二、V2.0 核心升级内容（CR-02 向后兼容扩展）

1. **多真实上市公司档案扩展（`fin_company` 新增 6 列）**
   - 新增列：`exchange`（交易所 `SH`/`SZ`/`BJ`）、`industry_name`（行业中文名）、`market_segment`（上市板块）、`is_watchlist`（是否纳入自选总览池，默认 `1`）、`data_provider`（主公开数据源，默认 `'eastmoney'`）、`company_profile`（公司简介）。
   - `is_demo` 默认值调整为 `0`（真实上市公司固定为 `0`）。
   - 预置 **5 家 A 股真实上市公司（方案 A）**：
     - ID=1：`CATL` / 宁德时代新能源科技股份有限公司 / `300750.SZ` / `SZ` / `POWER_EQUIP`（电力设备/动力电池）/ 创业板
     - ID=2：`BYD` / 比亚迪股份有限公司 / `002594.SZ` / `SZ` / `AUTOMOTIVE`（汽车/新能源整车）/ 深市主板
     - ID=3：`MOUTAI` / 贵州茅台酒股份有限公司 / `600519.SH` / `SH` / `FOOD_BEV`（食品饮料/白酒）/ 沪市主板
     - ID=4：`MIDEA` / 美的集团股份有限公司 / `000333.SZ` / `SZ` / `HOME_APPL`（家用电器/智能制造）/ 深市主板
     - ID=5：`LONGI` / 隆基绿能科技股份有限公司 / `601012.SH` / `SH` / `SOLAR_PV`（光伏设备/新能源）/ 沪市主板

2. **公开披露法定报告期与溯源扩展（`fin_statement_header` 新增 6 列）**
   - 新增列：`report_type`（`FY`/`Q3`/`H1`/`Q1`）、`report_date`（报告期截止日）、`disclosure_date`（交易所公告披露日）、`accounting_standard`（默认 `CAS`）、`source_name`（公开数据源名）、`source_url`（溯源链接）。
   - 覆盖 6 个法定报告期：`2022-12`、`2023-12`、`2024-12`、`2025-12`（`FY`）+ `2025-09`、`2026-09`（`Q3`）。
   - 完整保留 **CR-01 多版本口径强约束**：通过 `uq_stmt_header_one_active`（`WHERE is_active = 1`）保证同公司、同报表类型、同法定报告期仅允许一个生效版本，候选版本须复核且三表勾稽通过后方可原子切换生效。

3. **多公司 AI 问答与研报扩展（`qa_session` & `report_doc` 各新增 2 列）**
   - 新增列：`scope_type`（`'single'` 单公司深度分析 / `'multi'` 多公司横向对比）、`company_ids_json`（覆盖的上市公司 ID 数组 JSON）。

4. **标准会计科目、指标库与多公司权限扩展**
   - **`fin_account`（共 38 个标准科目）**：在原有 26 个基础上增补 12 个上市公司公开合并报表标准科目：`NCA_TOTAL`、`NCL_TOTAL`、`PARENT_EQUITY`、`CONTRACT_LIAB`、`RND_EXP`、`SELL_EXP`、`ADMIN_EXP`、`FIN_EXP`、`OPER_PROFIT`、`TOTAL_PROFIT`、`PARENT_NET_PROFIT`、`ICF`。
   - **`fin_indicator_def`（共 14 项标准指标）**：补齐 `ASSET_TURNOVER`（总资产周转率）、`RND_RATIO`（研发费用率）、`OCF_TO_PROFIT`（净现比），完整覆盖 `ROE`、`NET_MARGIN`、`GROSS_MARGIN`、`DEBT_ASSET_RATIO`、`CURRENT_RATIO`、`QUICK_RATIO`、`REV_GROWTH`、`RND_RATIO`、`OCF_TO_PROFIT`、`INTEREST_COVERAGE`、`AR_TURNOVER`、`ASSET_TURNOVER`、`OCF_RATIO`、`FREE_CASH_FLOW`。
   - **`sys_user` & `sys_user_scope`**：5 类角色账号（`analyst01`/`cfo01`/`ir01`/`audit01`/`admin01`，邮箱 `*@fin-overview.local`，演示密码 `Demo2026` BCrypt 哈希）全部授权覆盖 5 家真实上市公司（共 25 条 `sys_user_scope` 记录；`ir01` 仍遵循 `EXTERNAL` 对外口径约束）。
   - **`data_source`**：全面替换为 5 家公司对应的东方财富证券 F10 公开财报接口（`DS-EM-CATL` ~ `DS-EM-LONGI`，`source_type='public_api'`）与公开财报文件上传源（`DS-FILE-PUBLIC`，`source_type='file'`）。

---

## 三、十大业务域与 40 张业务数据表总览

- **M1 用户与权限管理（7张）**：`org_department`、`sys_role`、`sys_user`、`fin_company`（V2.0+6列）、`sys_data_permission`、`sys_audit_log`、`sys_user_scope`
- **M2 财务数据采集与接入（4张）**：`data_source`、`etl_batch`、`etl_quality_issue`、`etl_archive_file`
- **M3 AI智能体管理与编排（6张）**：`ai_llm_config`、`ai_knowledge_base`、`ai_agent`、`agent_workflow`、`agent_workflow_run`、`agent_task`
- **M4 财务报表智能解析（6张）**：`fin_account`（38标准科目）、`fin_stmt_template`、`fin_account_mapping`、`fin_statement_header`（V2.0+6列）、`fin_statement`、`fin_reconciliation`
- **M5 智能财务分析与指标计算（2张）**：`fin_indicator_def`（14标准指标）、`fin_indicator`
- **M6 智能风险预警与审计（4张）**：`risk_alert_rule`、`risk_alert`、`risk_alert_event`、`risk_score_record`
- **M7 自然语言智能问答（2张）**：`qa_session`（V2.0+2列）、`qa_message`
- **M8 同业对标与行业对比（2张）**：`peer_company`、`peer_disclosure_check`
- **M9 智能报告生成与导出（3张）**：`report_template`、`report_doc`（V2.0+2列）、`report_review_log`
- **M10 系统运维与基础配置（4张）**：`sys_announcement`、`sys_announcement_read`、`sys_param`、`sys_dict_item`
- **运行时辅助表（1张，由应用启动自动维护）**：`fas_runtime_state`

---

## 四、初始化与校验方式

- **PostgreSQL 14 初始化**：
  ```bash
  createdb -E UTF8 ai_fas
  psql -d ai_fas -f docs/db_design/sql/ai_fas_pg14.sql
  ```
- **MySQL 8.0 / 5.7 初始化**：
  ```bash
  # 仅结构与基础种子数据
  mysql -u root -p ai_fas < docs/db_design/sql/ai_fas_mysql.sql
  # 完整业务数据交付版（含 5 家公司 90 份真实财报与 1,140 条明细）
  mysql -u root -p ai_fas < docs/db_design/sql/ai_fas_mysql_full.sql
  ```
- **SQLite 3 本地快速校验（不覆盖交付实库）**：
  ```bash
  python -c "import sqlite3, pathlib; c=sqlite3.connect(':memory:'); c.executescript(pathlib.Path('docs/db_design/sql/ai_fas_sqlite.sql').read_text(encoding='utf-8')); print(c.execute('PRAGMA integrity_check').fetchall(), c.execute('PRAGMA foreign_key_check').fetchall())"
  ```
