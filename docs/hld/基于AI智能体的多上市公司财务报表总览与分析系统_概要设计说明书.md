# 基于AI智能体的多上市公司财务报表总览与分析系统
# 概要设计说明书（V2.0）

| 封面项目 | 内容 |
| --- | --- |
| 密级 | 内部（实训交付） |
| 文档编号 | HLD-PRJ-AI-FAS-V2.0-2026 |
| 项目名称 | 基于AI智能体的多上市公司财务报表总览与分析系统 |
| 项目编号 | PRJ-AI-FAS |
| 版本 / 编制日期 | V2.0（对应 CR-02 锁版基准） / 2026-12-09 |
| 编制 | 安浩宸、李昕峰、付佳航 |
| 批准 / 生效日期 | 已锁版（V2.0） / 2026-12-09 |
| 版权单位 | 实习实训中心（版权所有，翻版必究） |

## 文件修改控制

| 修改编号 | 版本 | 修改条款及内容 | 修改日期 |
| --- | --- | --- |
| 1 | V1.0 | 按初始需求定义书、18 页交互原型与 34 张基线表完成概要设计初稿 | 2026-11-15 |
| 2 | V1.1 | 纳入 CR-01 多版本口径约束、6 张扩展表（共 40 张业务表）及认证与范围隔离设计 | 2026-11-23 |
| 3 | V2.0 | **CR-02 重大架构升级**：彻底告别单一虚构主体假设，转向多真实 A 股上市公司公开财报总览与分析系统（预置宁德时代、比亚迪、贵州茅台、美的集团、隆基绿能 5 家真实公司及 2022–2026 年 6 个法定报告期）；扩展 4 张核心表共 16 个字段、38 个 CAS 标准科目与 14 项核心指标；新增多公司档案/总览大盘/横向对比/公开财报同步等 6 个接口（总计 103 个 `/api/v1` 端点）。 | 2026-12-09 |

## 1 文档概述

### 1.1 文档目的和范围

**编写目的**：本说明书旨在对《基于AI智能体的多上市公司财务报表总览与分析系统》（V2.0）的总体分层架构、真实公开财报采集与校验链路、十大业务模块划分、双引擎 40 表数据库升级设计以及全量 103 个 REST 接口进行规范化设计，作为前后端开发、真实财报采入、系统联调、测试与结项答辩的唯一架构设计依据。

**项目背景**：为消除传统单一虚构主体无法验证真实财务逻辑与跨行业比较能力的局限，项目在 V2.0（CR-02）阶段全面转向面向沪深交易所公开披露的多上市公司财务报表总览与分析场景。系统预置 5 家跨行业代表性 A 股真实上市公司（宁德时代 `300750.SZ`、比亚迪 `002594.SZ`、贵州茅台 `600519.SH`、美的集团 `000333.SZ`、隆基绿能 `601012.SH`），覆盖 2022–2026 年 6 个法定报告期（`2022-12`、`2023-12`、`2024-12`、`2025-12` 年报 `FY` 及 `2025-09`、`2026-09` 三季报 `Q3`），主数据源对接东方财富证券 F10 公开财报接口（中国企业会计准则 CAS 合并报表），同时保留公开财报文件上传通道与 CR-01 多版本修订口径。

**技术栈基线**：前端采用 Vue 3 + TypeScript + Vite + Element Plus + Pinia + Axios + ECharts 5；后端采用 Python 3.12 + FastAPI + Pydantic 2 + SQLAlchemy 2.0 模块化单体架构；数据库以 PostgreSQL 14 为生产基准、SQLite 3（`docs/db_design/db/ai_fas.db`）为便携交付库，另提供 MySQL 8.0 兼容脚本。

**文档组织**：严格遵循课程《概要设计说明书》五章标准结构：第 1 章文档概述、第 2 章系统结构图、第 3 章模块详细概述（M1~M10）、第 4 章数据库设计（40 业务表 + 1 运行时表）、第 5 章接口设计（103 个 REST 端点）。

### 1.2 术语/缩略语

| 序号 | 术语/缩略语 | 说明 |
| --- | --- | --- |
| 1 | SRS / FR / AC | 软件需求规格说明书、功能需求编号、验收项编号 |
| 2 | CR-01 | 报表多版本口径规则：同公司同期间重复上传生成候选版本，人工复核且三表勾稽后原子切换唯一生效，历史版本只读 |
| 3 | CR-02 | V2.0 架构与口径重构：由单一虚构主体转向多真实上市公司公开财报总览、横向对比与多公司 AI 分析 |
| 4 | CAS | 中国企业会计准则（Chinese Accounting Standards），沪深上市公司公开合并报表统一编制准则 |
| 5 | FY / Q3 | 法定报告期类型：`FY` 为年度报告（12-31），`Q3` 为第三季度报告（09-30） |
| 6 | RBAC / Scope | 五类固定角色操作权限叠加 `sys_user_scope` 多上市公司授权范围与字段脱敏策略 |
| 7 | DAG | 多智能体编排有向无环工作流，保存前强制判环并记录运行期拓扑快照 |
| 8 | Revision | 乐观并发版本号，结合命名锁/数据库锁防止多端并发激活或审批覆盖 |
| 9 | LLM / Fallback | 主备大语言模型调用链及本地财务规则引擎（`rule_engine`）离线降级机制 |

### 1.3 参考文档

| 序号 | 文档名 | 作者 | 时间 | 版本 |
| --- | --- | --- | --- | --- |
| 1 | 基于AI智能体的多上市公司财务报表总览与分析系统_需求定义书.md / .docx | 项目组 | 2026-12 | V2.0 |
| 2 | docs/rtm/需求口径变更说明_CR02.md & 需求跟踪矩阵_V2.0.xlsx | 项目组 | 2026-12 | V2.0 |
| 3 | docs/hld/接口契约_API_Contract.md | 架构开发组 | 2026-12 | V2.0 |
| 4 | docs/db_design/sql/ai_fas_pg14.sql / ai_fas_sqlite.sql / ai_fas_mysql.sql | 数据库设计组 | 2026-12 | V2.0 |
| 5 | docs/db_design/ai_fas_db_v2.xlsx & README.md | 数据库设计组 | 2026-12 | V2.0 |
| 6 | 概要设计说明书.docx（课程五章规范模板） | 实训课程组 | 2026-09 | V1.1 |

### 1.4 需求与设计追踪总览

| FR编号 | 功能需求 | 页面 | 后端服务 | API 路径 | 主要表及验收来源 |
| --- | --- | --- | --- | --- | --- |
| FR-M1-01 | 用户注册与登录 | P-02 | services/administration.py | /api/v1/auth/captcha<br>/api/v1/auth/login<br>/api/v1/auth/register<br>/api/v1/auth/logout | sys_user,sys_role (AC-01) |
| FR-M1-02 | 角色权限控制与多公司授权 | P-03 | services/administration.py | /api/v1/roles<br>/api/v1/roles/{role_code}<br>/api/v1/users/{id}/role<br>/api/v1/companies | sys_role,fin_company,sys_user_scope (AC-02) |
| FR-M1-03 | 组织架构与用户管理 | P-03 | services/administration.py | /api/v1/users<br>/api/v1/users/import<br>/api/v1/departments | org_department,sys_user (AC-03) |
| FR-M1-04 | 操作日志与审计 | P-17 | services/administration.py | /api/v1/audit-logs<br>/api/v1/audit-logs/export | sys_audit_log (AC-04) |
| FR-M1-05 | 数据源权限与脱敏策略 | P-15,P-03 | services/administration.py | /api/v1/data-permissions | sys_data_permission,sys_user_scope (AC-05) |
| FR-M2-01 | 多源公开财报接入配置 | P-04 | services/sources.py | /api/v1/data-sources<br>/api/v1/data-sources/{id}/test | data_source (AC-06) |
| FR-M2-02 | 公开财报采集同步与清洗 | P-04 | services/sources.py | /api/v1/data-sources/sync-public<br>/api/v1/data-sources/{id}/extract | etl_batch,etl_quality_issue,data_source,fin_statement_header (AC-07) |
| FR-M2-03 | 数据质量校验 | P-05 | services/sources.py | /api/v1/etl-batches/{id}/validate<br>/api/v1/quality-issues/{id}/resolve | etl_batch,etl_quality_issue (AC-08) |
| FR-M2-04 | 数据同步与调度 | P-04 | services/sources.py | /api/v1/data-sources/{id}/schedule<br>/api/v1/etl-batches | data_source,etl_batch (AC-09) |
| FR-M2-05 | 原始数据归档与血缘追溯 | P-04,P-05 | services/sources.py | /api/v1/archives | etl_archive_file,etl_batch,etl_quality_issue (AC-10) |
| FR-M3-01 | 智能体注册与配置 | P-06 | services/agents.py | /api/v1/agents<br>/api/v1/agents/{id}/status | ai_agent (AC-11) |
| FR-M3-02 | 智能体能力编排与协作 | P-07 | services/agents.py | /api/v1/workflows<br>/api/v1/workflows/{id}/runs | agent_workflow,agent_workflow_run,agent_task (AC-12) |
| FR-M3-03 | 提示词与知识库管理 | P-06 | services/agents.py | /api/v1/agents/{id}/prompt<br>/api/v1/knowledge-bases<br>/api/v1/knowledge-bases/{id}/reindex | ai_agent,ai_knowledge_base (AC-13) |
| FR-M3-04 | 智能体执行监控与日志 | P-07 | services/agents.py | /api/v1/agent-tasks | agent_task,agent_workflow_run (AC-14) |
| FR-M3-05 | 大模型服务接入与切换 | P-06 | services/agents.py | /api/v1/llm-configs<br>/api/v1/llm-configs/test-fallback | ai_llm_config (AC-15) |
| FR-M4-01 | 报表模板与CAS科目映射 | P-08 | services/statements.py | /api/v1/statement-templates<br>/api/v1/account-mappings | fin_stmt_template,fin_account_mapping,fin_account (AC-16) |
| FR-M4-02 | 报表自动解析与公开溯源 | P-08 | services/statements.py | /api/v1/statement-versions/precheck<br>/api/v1/statement-versions/upload<br>/api/v1/statement-versions/{header_id}/reviews | fin_statement_header,fin_statement (AC-17) |
| FR-M4-03 | 三大报表勾稽校验 | P-08 | services/statements.py | /api/v1/statement-versions/{header_id}/reconcile | fin_reconciliation,fin_statement_header (AC-18) |
| FR-M4-04 | 报表版本与口径管理(CR-01) | P-08 | services/statements.py | /api/v1/statement-versions/{header_id}/activate<br>/api/v1/statement-versions/diff | fin_statement_header,fin_statement (AC-19) |
| FR-M4-05 | 多法定报告期报表对比 | P-08 | services/statements.py | /api/v1/statement-versions/multi-period | fin_statement_header,fin_statement (AC-20) |
| FR-M5-01 | 指标库与AST计算规则(14项) | P-09 | services/finance.py | /api/v1/indicator-definitions<br>/api/v1/indicator-runs | fin_indicator_def,fin_indicator (AC-21) |
| FR-M5-02 | 偿债能力分析 | P-09 | services/finance.py | /api/v1/indicators | fin_indicator_def,fin_indicator (AC-22) |
| FR-M5-03 | 盈利能力分析 | P-09 | services/finance.py | /api/v1/indicators | fin_indicator_def,fin_indicator (AC-23) |
| FR-M5-04 | 营运与研发效率分析 | P-09 | services/finance.py | /api/v1/indicators | fin_indicator_def,fin_indicator (AC-24) |
| FR-M5-05 | 现金流与成长能力分析 | P-09 | services/finance.py | /api/v1/indicators | fin_indicator_def,fin_indicator (AC-25) |
| FR-M6-01 | 多公司预警规则配置 | P-10 | services/finance.py | /api/v1/alert-rules | risk_alert_rule (AC-26) |
| FR-M6-02 | 全自选池异常指标识别 | P-10 | services/finance.py | /api/v1/alerts/evaluate<br>/api/v1/alerts | risk_alert,fin_indicator (AC-27) |
| FR-M6-03 | 多公司财务风险评分 | P-10 | services/finance.py | /api/v1/risk-scores | risk_score_record (AC-28) |
| FR-M6-04 | 合规与公开披露风险提示 | P-10 | services/finance.py | /api/v1/alert-rules<br>/api/v1/alerts/evaluate | risk_alert_rule,risk_alert (AC-29) |
| FR-M6-05 | 预警推送与处置跟踪 | P-10 | services/finance.py | /api/v1/alerts/{id}/assign<br>/api/v1/alerts/{id}/close | risk_alert_event,risk_alert,sys_announcement (AC-30) |
| FR-M7-01 | 单/多公司自然语言查询 | P-11,P-07 | services/qa.py | /api/v1/qa-sessions<br>/api/v1/qa-sessions/{id}/messages | qa_session,qa_message,agent_task (AC-31) |
| FR-M7-02 | 对话式报告与跨公司解读 | P-11 | services/qa.py | /api/v1/qa-sessions/{id}/messages | qa_message,fin_indicator (AC-32) |
| FR-M7-03 | 公开数据溯源与引用 | P-11 | services/qa.py | /api/v1/qa-sessions/{id}/messages | qa_message,fin_statement_header (AC-33) |
| FR-M7-04 | 多轮对话与上下文 | P-11 | services/qa.py | /api/v1/qa-sessions/{id}/messages | qa_session,qa_message (AC-34) |
| FR-M7-05 | 问答审计与反馈 | P-11 | services/qa.py | /api/v1/qa-messages/{msg_id}/feedback | qa_message,agent_task,sys_audit_log (AC-35) |
| FR-M8-01 | 行业与真实对标企业库 | P-12 | services/reporting.py | /api/v1/peers<br>/api/v1/peers/{id}/approve | peer_company (AC-36) |
| FR-M8-02 | 跨公司横向对比与同业对标 | P-12 | services/reporting.py | /api/v1/comparisons<br>/api/v1/benchmarks | fin_company,peer_company,fin_indicator (AC-37) |
| FR-M8-03 | 估值与资本市场表现 | P-12 | services/reporting.py | /api/v1/benchmarks | peer_company (AC-38) |
| FR-M8-04 | 多公司标杆对比报告 | P-12,P-13 | services/reporting.py | /api/v1/reports/generate<br>/api/v1/reports/{id}/export | report_doc,report_template,peer_company (AC-39) |
| FR-M8-05 | 监管披露完整性核查 | P-12 | services/reporting.py | /api/v1/disclosure-checks<br>/api/v1/disclosure-checks/run | peer_disclosure_check (AC-40) |
| FR-M9-01 | 单/多公司报告模板管理 | P-13 | services/reporting.py | /api/v1/report-templates | report_template (AC-41) |
| FR-M9-02 | 法定报告期分析报告生成 | P-13 | services/reporting.py | /api/v1/reports/generate | report_doc,report_template (AC-42) |
| FR-M9-03 | 多公司对比与专项归因报告 | P-13 | services/reporting.py | /api/v1/reports/generate | report_doc (AC-43) |
| FR-M9-04 | 披露/IR材料辅助生成 | P-13 | services/reporting.py | /api/v1/reports/generate<br>/api/v1/reports/{id}/export | report_doc (AC-44) |
| FR-M9-05 | 报告审核与发布 | P-13 | services/reporting.py | /api/v1/reports/{id}/submit<br>/api/v1/reports/{id}/approve<br>/api/v1/reports/{id}/reject<br>/api/v1/reports/{id}/publish | report_doc,report_review_log (AC-45) |
| FR-M10-01 | 多公司总览大盘与驾驶舱 | P-01,P-14 | services/portal.py | /api/v1/overview<br>/api/v1/dashboard | fin_company,fin_indicator,risk_alert (AC-46) |
| FR-M10-02 | 公告与消息通知 | P-01,P-18 | services/portal.py | /api/v1/announcements<br>/api/v1/notifications/read-all | sys_announcement,sys_announcement_read (AC-47) |
| FR-M10-03 | 系统参数配置 | P-15 | services/portal.py | /api/v1/parameters<br>/api/v1/parameters/{param_code} | sys_param,sys_audit_log (AC-48) |
| FR-M10-04 | 数据字典管理 | P-16 | services/portal.py | /api/v1/dictionaries<br>/api/v1/dictionaries/{id}/status | sys_dict_item (AC-49) |

## 2 系统结构图

![图2-1 系统结构图](diagrams/fig2_1_system_architecture.png)

### 2.1 总体分层与多公司总览架构

- **表现层（Vue 3 + TypeScript + Element Plus + ECharts 5）**：面向多上市公司分析体验重构四域 18 页交互视图，以**多公司财务报表总览大盘（P-01）**为默认入口，串联**跨公司横向对比工作台（P-12）**、**单公司深度驾驶舱（P-14）**、**公开财报同步与质量中心（P-04/P-05）**、**报表解析与溯源（P-08）**、**14 项指标分析（P-09）**、**全自选池风险预警中心（P-10）**、**单/多公司 AI 智能问答（P-11）**及**单/多公司研报审批发布（P-13）**。

- **控制层（FastAPI 7 路由模块，103 个 `/api/v1` 端点）**：`administration.py`、`sources.py`、`agents.py`、`statements.py`、`finance.py`、`intelligence.py`、`portal.py`，统一经 `TransactionRoute` 事务包装、`Context` 安全上下文与 `Envelope<T>` 响应信封对外提供服务。

- **业务层（11 个函数式服务模块）**：`administration`、`companies`、`sources`、`eastmoney`、`agents`、`statements`、`finance`、`expressions`、`qa`、`reporting`、`portal`。新增多公司档案池服务、多公司总览大盘聚合、跨公司横向对比矩阵计算、东方财富 F10 公开财报批量同步与多公司 AI 问答/研报上下文编排。

- **持久层（SQLAlchemy 2.0 双引擎动态映射）**：统一映射 40 张业务数据表并维护运行时辅助表 `fas_runtime_state`，兼容 PostgreSQL 14 生产库与 SQLite 3 本地交付库。

- **外部适配与安全横切层**：`adapters/outbound.py`（东方财富 F10 公开财报抓取与白名单校验）、`adapters/llm.py`（主备 LLM + `rule_engine` 降级）、`core/security.py`、`core/access.py`（RBAC + `sys_user_scope` 多公司授权拦截）、`core/masking.py`、`core/audit.py`（独立事务审计留痕）。

### 2.2 真实公开财报采集与校验主链路

1. **多公司档案与数据源绑定**：在 `fin_company` 中维护 5 家 A 股真实上市公司档案（`is_demo=0, is_watchlist=1, data_provider='eastmoney'`），并在 `data_source` 中绑定各自 `public_api` 东方财富证券 F10 公开财报源与通用 `file` 上传源。

2. **公开财报采集与归档血缘**：调用 `POST /api/v1/data-sources/sync-public`（或定时调度）抓取沪深交易所公开披露的资产负债表、利润表、现金流量表（CAS 合并口径），计算 SHA-256 哈希写入 `etl_archive_file` 与 `etl_batch`。

3. **标准化科目映射与溯源落库**：将公开接口原始科目映射至 `fin_account` 的 38 个标准科目（含 `NCA_TOTAL`、`RND_EXP`、`PARENT_NET_PROFIT`、`ICF` 等 12 个 V2.0 公开扩展科目），在 `fin_statement_header` 完整记录 `report_type`、`report_date`、`disclosure_date`、`accounting_standard`、`source_name`、`source_url`。

4. **CR-01 三表勾稽与唯一生效激活**：校验资产=负债+权益（容限 `0.01` 万元）及跨表勾稽，受部分唯一索引 `uq_stmt_header_one_active` 保护完成原子激活；历史修订版本自动归档为只读。

5. **法定报告期同口径指标计算与全池联动**：由 `expressions.py` AST 安全引擎自动计算 14 项标准财务指标（含 `RND_RATIO` 与 `OCF_TO_PROFIT`），同比严格匹配同类型法定报告期（`FY` 对比上一 `FY`，`Q3` 对比上年 `Q3`），并即时刷新总览大盘（`/overview`）、横向对比（`/comparisons`）、风险预警（`/alerts`）及 AI 智能体取数视图。

## 3 模块详细概述

### 3.1 M1 用户、多公司档案与权限管理

#### 3.1.1 M1 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 用户注册与登录 | （FR-M1-01）验证码一次消费、BCrypt加盐校验、连续5次失败锁定15分钟、HS256 JWT与token_version强制注销。 |
| 2 | 角色权限控制与多公司档案 | （FR-M1-02, CR-02）五类固定角色叠加sys_user_scope多上市公司授权矩阵；新增多真实上市公司池CRUD接口（GET/POST/PUT /api/v1/companies），管理证券代码、交易所、行业、板块与自选监控池状态。 |
| 3 | 组织架构与用户管理 | （FR-M1-03）部门树管理与用户批量导入；存在在职用户时拒绝停用部门，账号邮箱统一为*@fin-overview.local。 |
| 4 | 操作日志与审计 | （FR-M1-04）独立事务写入成功与越权拒绝审计日志，只增不改不删，支持CSV/TXT证据导出。 |
| 5 | 数据源权限与脱敏策略 | （FR-M1-05）按角色/公司/数据源/字段维度配置脱敏规则与导出权限。 |

#### 3.1.2 M1 模块结构

![图3-1 M1 用户、多公司档案与权限管理结构图](diagrams/fig3_01_m1_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/administration.py | 认证、用户、部门、角色、多上市公司档案池与审计日志REST入口 |
| backend/app/services/administration.py | 安全状态显式提交、多公司档案唯一性校验、sys_user_scope批量授权维护与审计留痕 |
| backend/app/schemas/administration.py；schemas/common.py | 登录、用户、上市公司档案（CompanyCreate/CompanyUpdate）请求与响应Schema校验 |
| backend/app/core/access.py；core/security.py；core/masking.py | RBAC权限拦截、多公司授权范围校验、BCrypt/JWT/Fernet加密与响应脱敏 |
| frontend/src/views/P02AuthView.vue；P03OrgUsersView.vue；P17AuditLogView.vue | 登录认证、组织用户与公司池管理、操作审计日志视图 |

#### 3.1.3 M1 类图与接口汇总

![图3-2 M1 用户、多公司档案与权限管理类图](diagrams/fig3_02_m1_class.png)

**表3-1 M1 用户、多公司档案与权限管理接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M1 用户、多公司档案与权限管理 | `GET /api/v1/auth/captcha` | 生成120秒有效验证码并写入运行时状态。（权限：公开） |
| 2 | M1 用户、多公司档案与权限管理 | `POST /api/v1/auth/login` | 独立事务消费验证码并校验BCrypt密码签发JWT，user携带已授权5家公司company_ids。（权限：公开） |
| 3 | M1 用户、多公司档案与权限管理 | `POST /api/v1/auth/register` | 公开注册新账号，默认analyst角色并校验唯一性。（权限：公开） |
| 4 | M1 用户、多公司档案与权限管理 | `POST /api/v1/auth/logout` | 递增sys_user.token_version使现有JWT立即失效并记录注销审计。（权限：已登录五角色） |
| 5 | M1 用户、多公司档案与权限管理 | `POST /api/v1/auth/reset-password` | 校验邮箱格式并返回人工/管理员密码重置指引。（权限：公开） |
| 6 | M1 用户、多公司档案与权限管理 | `GET /api/v1/auth/me` | 实时查询用户最新角色权限矩阵与已授权多上市公司company_ids。（权限：已登录五角色） |
| 7 | M1 用户、多公司档案与权限管理 | `GET /api/v1/companies` | [V2.0新增] 查询真实上市公司档案列表，含交易所、板块、行业、自选标识、主数据源与最新报告期。（权限：公开(自选池)/已登录） |
| 8 | M1 用户、多公司档案与权限管理 | `POST /api/v1/companies` | [V2.0新增] 新增上市公司档案，可选自动初始化东方财富F10数据源及全角色授权范围。（权限：admin/cfo） |
| 9 | M1 用户、多公司档案与权限管理 | `PUT /api/v1/companies/{company_id}` | [V2.0新增] 更新上市公司基础档案、自选大盘监控状态与主数据源配置。（权限：admin/cfo） |
| 10 | M1 用户、多公司档案与权限管理 | `GET /api/v1/users` | 分页检索用户目录，自动剔除密码哈希与盐值。（权限：admin/cfo/auditor） |
| 11 | M1 用户、多公司档案与权限管理 | `POST /api/v1/users` | 新增系统用户并使用BCrypt加盐存储密码。（权限：admin） |
| 12 | M1 用户、多公司档案与权限管理 | `POST /api/v1/users/import` | 批量导入用户，逐行校验部门与角色编码。（权限：admin） |
| 13 | M1 用户、多公司档案与权限管理 | `PUT /api/v1/users/{id}/status` | 启用或停用账号，停用同步递增token_version踢线。（权限：admin） |
| 14 | M1 用户、多公司档案与权限管理 | `PUT /api/v1/users/{id}/role` | 变更角色并同步更新sys_user_scope多公司授权记录。（权限：admin） |
| 15 | M1 用户、多公司档案与权限管理 | `GET /api/v1/departments` | 查询部门树与层级目录。（权限：已登录五角色） |
| 16 | M1 用户、多公司档案与权限管理 | `POST /api/v1/departments` | 新增部门节点并校验dept_code唯一性。（权限：admin） |
| 17 | M1 用户、多公司档案与权限管理 | `PUT /api/v1/departments/{id}/status` | 启用或停用部门节点。（权限：admin） |
| 18 | M1 用户、多公司档案与权限管理 | `GET /api/v1/roles` | 返回系统五类固定角色与功能权限矩阵。（权限：admin/cfo/auditor） |
| 19 | M1 用户、多公司档案与权限管理 | `PUT /api/v1/roles/{role_code}` | 更新角色功能权限矩阵并写入变更前后值审计。（权限：admin） |
| 20 | M1 用户、多公司档案与权限管理 | `GET /api/v1/data-permissions` | 查询数据源访问与字段脱敏策略清单。（权限：admin/auditor） |
| 21 | M1 用户、多公司档案与权限管理 | `POST /api/v1/data-permissions` | 保存脱敏策略并返回脱敏前后预览示例。（权限：admin） |
| 22 | M1 用户、多公司档案与权限管理 | `GET /api/v1/audit-logs` | 分页查询操作审计日志，含智能体提示词摘要与变更前后值。（权限：admin/cfo/auditor） |
| 23 | M1 用户、多公司档案与权限管理 | `GET /api/v1/audit-logs/export` | 导出审计证据（CSV/TXT）。（权限：admin/auditor） |

### 3.2 M2 公开财报数据采集与质量管理

#### 3.2.1 M2 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 多源公开财报接入配置 | （FR-M2-01, CR-02）管理东方财富证券F10公开财报接口（public_api）与公开财报文件上传源（file），支持出站白名单与受控连接测试。 |
| 2 | 公开财报一键同步与清洗 | （FR-M2-02, CR-02）新增POST /api/v1/data-sources/sync-public，按上市公司与法定报告期批量拉取沪深交易所CAS合并三大报表，自动映射38个标准科目、记录source_name/source_url与披露日期并幂等写批。 |
| 3 | 数据质量校验 | （FR-M2-03）基于关键科目缺失率阈值与勾稽质量分判定批次是否阻断下游分析，异常行隔离留痕，人工处置后自动重算。 |
| 4 | 数据同步与调度 | （FR-M2-04）配置Cron调度频率、失败重试次数与间隔，定期检查自选池上市公司新披露法定财报。 |
| 5 | 原始数据归档与血缘追溯 | （FR-M2-05）原始公开接口响应与上传文件计算SHA-256摘要并只读归档至etl_archive_file，支持按批次追溯至下游报表版本与指标结果。 |

#### 3.2.2 M2 模块结构

![图3-3 M2 公开财报数据采集与质量管理结构图](diagrams/fig3_03_m2_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/sources.py | 数据源管理、公开财报一键同步、批次质量与原始归档REST入口 |
| backend/app/services/sources.py | 公开财报采集编排、幂等批次锁控制、异常隔离、归档摘要与质量阻断重算 |
| backend/app/adapters/outbound.py | 东方财富证券F10公开财报HTTP抓取适配器与OUTBOUND_HOSTS白名单安全校验 |
| backend/app/schemas/sources.py | 数据源配置、公开财报同步请求（SyncPublicInput）与质量处置Schema |
| frontend/src/views/P04DataSourceView.vue；P05DataQualityView.vue | 公开财报数据源同步配置与数据质量看板视图 |

#### 3.2.3 M2 类图与接口汇总

![图3-4 M2 公开财报数据采集与质量管理类图](diagrams/fig3_04_m2_class.png)

**表3-2 M2 公开财报数据采集与质量管理接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M2 公开财报数据采集与质量管理 | `GET /api/v1/data-sources` | 查询各上市公司公开财报数据源与文件上传源配置，敏感凭证自动掩码。（权限：admin/analyst/auditor） |
| 2 | M2 公开财报数据采集与质量管理 | `POST /api/v1/data-sources` | 新增或更新public_api/file数据源配置，校验主机白名单与唯一编码。（权限：admin） |
| 3 | M2 公开财报数据采集与质量管理 | `POST /api/v1/data-sources/{id}/test` | 通过adapters/outbound执行受控连通性探测。（权限：admin） |
| 4 | M2 公开财报数据采集与质量管理 | `POST /api/v1/data-sources/{id}/extract` | 对指定数据源执行单次幂等抽取、清洗与质量评分。（权限：admin/analyst） |
| 5 | M2 公开财报数据采集与质量管理 | `POST /api/v1/data-sources/sync-public` | [V2.0新增] 一键从东方财富F10公开接口拉取指定多公司与法定报告期三大合并报表，写入溯源字段并可选自动勾稽与重算14项指标。（权限：admin/analyst/cfo） |
| 6 | M2 公开财报数据采集与质量管理 | `PUT /api/v1/data-sources/{id}/schedule` | 保存公开财报定期巡检Cron表达式与重试策略。（权限：admin） |
| 7 | M2 公开财报数据采集与质量管理 | `GET /api/v1/etl-batches` | 分页查询采集与同步批次、缺失率、质量评分及阻断状态。（权限：admin/analyst/auditor/cfo） |
| 8 | M2 公开财报数据采集与质量管理 | `POST /api/v1/etl-batches/{id}/validate` | 重扫归档报文重新校验质量评分并更新阻断标志。（权限：admin/analyst） |
| 9 | M2 公开财报数据采集与质量管理 | `GET /api/v1/quality-issues` | 查询质量异常行与原始报文快照。（权限：admin/analyst/auditor） |
| 10 | M2 公开财报数据采集与质量管理 | `POST /api/v1/quality-issues/{id}/resolve` | 人工修正或忽略异常并自动联动重算所属批次评分。（权限：admin/analyst） |
| 11 | M2 公开财报数据采集与质量管理 | `GET /api/v1/archives` | 只读查询原始公开财报归档清单、SHA-256摘要及上下游血缘。（权限：admin/analyst/auditor） |

### 3.3 M3 AI智能体管理与编排

#### 3.3.1 M3 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 智能体注册与配置 | （FR-M3-01）管理财报采集解析、指标对比、多公司风险识别、多公司研报生成与财务问答五类智能体，确保同类型至少保留1个启用。 |
| 2 | 多智能体DAG编排协作 | （FR-M3-02）有向无环图（DAG）无环校验与拓扑执行，支持针对单公司或自选池多公司批量编排执行并留存dag_snapshot。 |
| 3 | 提示词与CAS知识库管理 | （FR-M3-03）提示词版本前后留痕；维护中国企业会计准则（CAS）与信息披露规范RAG知识库分块及重建索引。 |
| 4 | 智能体执行监控与日志 | （FR-M3-04）记录每次任务执行模式（llm/backup/rule_engine）、实际模型、Token消耗、耗时与trace_log回放轨迹。 |
| 5 | 大模型服务接入与降级切换 | （FR-M3-05）管理主备大模型配置（禁止循环引用），主备均不可用时自动降级本地财务规则引擎保障可用性。 |

#### 3.3.2 M3 模块结构

![图3-5 M3 AI智能体管理与编排结构图](diagrams/fig3_05_m3_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/agents.py | 智能体目录、知识库、模型配置、DAG工作流与任务日志REST入口 |
| backend/app/services/agents.py | DAG拓扑判环、主备链防环校验、工作流多公司运行编排与执行轨迹留痕 |
| backend/app/adapters/llm.py | OpenAI兼容/通义千问主备调用链与rule_engine本地规则引擎降级适配器 |
| frontend/src/views/P06AgentManageView.vue；P07WorkflowView.vue | 智能体/模型/知识库配置与工作流编排监控页面 |

#### 3.3.3 M3 类图与接口汇总

![图3-6 M3 AI智能体管理与编排类图](diagrams/fig3_06_m3_class.png)

**表3-3 M3 AI智能体管理与编排接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M3 AI智能体管理与编排 | `GET /api/v1/agents` | 查询五类智能体目录、工具白名单、绑定模型与知识库。（权限：admin/analyst/cfo/auditor） |
| 2 | M3 AI智能体管理与编排 | `POST /api/v1/agents` | 注册或更新智能体配置并校验工具白名单与外键有效性。（权限：admin） |
| 3 | M3 AI智能体管理与编排 | `PUT /api/v1/agents/{id}/status` | 启停智能体。（权限：admin） |
| 4 | M3 AI智能体管理与编排 | `PUT /api/v1/agents/{id}/prompt` | 更新提示词并在运行时表与审计日志保留前后版本。（权限：admin） |
| 5 | M3 AI智能体管理与编排 | `GET /api/v1/knowledge-bases` | 查询CAS会计准则与披露规范知识库列表。（权限：admin/analyst） |
| 6 | M3 AI智能体管理与编排 | `POST /api/v1/knowledge-bases` | 新增或更新知识文档。（权限：admin） |
| 7 | M3 AI智能体管理与编排 | `POST /api/v1/knowledge-bases/{id}/reindex` | 对知识文档分块重建运行时检索索引并置为生效。（权限：admin） |
| 8 | M3 AI智能体管理与编排 | `GET /api/v1/llm-configs` | 查询大模型主备配置列表，API密钥脱敏返回。（权限：admin/analyst） |
| 9 | M3 AI智能体管理与编排 | `POST /api/v1/llm-configs` | 保存模型配置并加密存储密钥。（权限：admin） |
| 10 | M3 AI智能体管理与编排 | `POST /api/v1/llm-configs/test-fallback` | 演练主模型超时切换备用模型及全失败降级rule_engine。（权限：admin/analyst） |
| 11 | M3 AI智能体管理与编排 | `GET /api/v1/workflows` | 查询多智能体编排工作流定义列表。（权限：analyst/admin/cfo） |
| 12 | M3 AI智能体管理与编排 | `POST /api/v1/workflows` | 校验DAG无环与节点依赖合法性后保存工作流。（权限：admin/analyst） |
| 13 | M3 AI智能体管理与编排 | `POST /api/v1/workflows/{id}/runs` | 按拓扑顺序执行或试运行工作流，支持单公司或多公司列表批量分析。（权限：admin/analyst） |
| 14 | M3 AI智能体管理与编排 | `GET /api/v1/agent-tasks` | 分页查询智能体任务日志与trace_log回放证据。（权限：analyst/admin/auditor） |

### 3.4 M4 财务报表智能解析与CR-01版本口径

#### 3.4.1 M4 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 报表模板与CAS标准科目映射 | （FR-M4-01, CR-02）内置上市公司CAS合并三大报表模板与38个标准会计科目（含研发费用、归母净利润、合同负债、投资现金流等12个公开扩展科目），映射冲突自动拦截。 |
| 2 | 报表自动解析与公开披露溯源 | （FR-M4-02, CR-01/02）支持公开财报同步入库与CSV/XLSX/文本PDF手工上传解析，记录report_type、report_date、disclosure_date、accounting_standard、source_name、source_url六项溯源属性。 |
| 3 | 三大报表勾稽校验 | （FR-M4-03）执行资产=负债+权益（0.01万元容限）、利润结构及现金流表间勾稽校验，保存口径签名。 |
| 4 | 报表版本与口径管理（CR-01） | （FR-M4-04）同公司、同报表类型、同法定报告期重复上传不原地覆盖，生成独立候选版本，经复核+勾稽通过后受部分唯一索引uq_stmt_header_one_active保护原子切换唯一生效，历史版本永久只读。 |
| 5 | 多法定报告期报表对比 | （FR-M4-05）支持任意上市公司跨2022-12至2026-09多期生效报表纵向对比，缺失值返回null，变动超20%自动高亮波动标记。 |

#### 3.4.2 M4 模块结构

![图3-7 M4 财务报表智能解析结构图](diagrams/fig3_07_m4_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/statements.py | 报表模板、科目映射、版本管理、上传解析、复核勾稽、激活与多期对比REST入口 |
| backend/app/services/statements.py | 公司期间锁、revision并发控制、CR-01原子激活、公开溯源字段读写与缺失值还原None机制 |
| backend/app/schemas/statements.py | 报表头溯源响应Schema、上传/修正/复核/勾稽/激活参数模型 |
| frontend/src/views/P08StatementView.vue | 多公司切换报表解析、公开出处核验、勾稽校验与版本对比页面 |

#### 3.4.3 M4 类图与接口汇总

![图3-8 M4 财务报表智能解析类图](diagrams/fig3_08_m4_class.png)

**表3-4 M4 财务报表智能解析与CR-01版本口径接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M4 财务报表智能解析与CR-01版本口径 | `GET /api/v1/statement-templates` | 查询三大报表CAS标准模板与导入模板清单。（权限：analyst/admin/cfo） |
| 2 | M4 财务报表智能解析与CR-01版本口径 | `GET /api/v1/account-mappings` | 查询模板源科目名到38个标准科目的映射规则。（权限：analyst/admin） |
| 3 | M4 财务报表智能解析与CR-01版本口径 | `POST /api/v1/account-mappings` | 新增科目映射并校验标准科目冲突。（权限：analyst/admin） |
| 4 | M4 财务报表智能解析与CR-01版本口径 | `GET /api/v1/statement-versions` | [V2.0升级] 按公司、法定报告期与报表类型查询多版本头，完整返回report_type、report_date、disclosure_date、accounting_standard、source_name、source_url。（权限：analyst/cfo/auditor/ir） |
| 5 | M4 财务报表智能解析与CR-01版本口径 | `GET /api/v1/statement-versions/{header_id}` | [V2.0升级] 返回指定版本完整溯源头信息与明细科目行。（权限：analyst/cfo/auditor/ir） |
| 6 | M4 财务报表智能解析与CR-01版本口径 | `GET /api/v1/statement-versions/diff` | 对比同公司同期间两个版本各科目金额差异。（权限：analyst/cfo/auditor） |
| 7 | M4 财务报表智能解析与CR-01版本口径 | `GET /api/v1/statement-versions/multi-period` | 跨多法定报告期对比生效报表金额并计算同比/变动率。（权限：analyst/cfo/ir） |
| 8 | M4 财务报表智能解析与CR-01版本口径 | `POST /api/v1/statement-versions/precheck` | 上传前检查同公司同期间是否已存在版本（CR-01）。（权限：analyst） |
| 9 | M4 财务报表智能解析与CR-01版本口径 | `POST /api/v1/statement-versions/upload` | 解析CSV/XLSX/文本PDF创建候选版本并标注低置信度行。（权限：analyst） |
| 10 | M4 财务报表智能解析与CR-01版本口径 | `PUT /api/v1/statement-versions/{header_id}/lines/{stmt_id}` | 修正候选版本金额并重置is_reviewed/is_reconciled。（权限：analyst） |
| 11 | M4 财务报表智能解析与CR-01版本口径 | `POST /api/v1/statement-versions/{header_id}/reviews` | 提交人工复核意见并递增revision。（权限：analyst/cfo） |
| 12 | M4 财务报表智能解析与CR-01版本口径 | `POST /api/v1/statement-versions/{header_id}/reconcile` | 执行表内资产=负债+权益及表间勾稽校验（容限0.01万元）。（权限：analyst） |
| 13 | M4 财务报表智能解析与CR-01版本口径 | `POST /api/v1/statement-versions/{header_id}/activate` | 在公司期间锁与uq_stmt_header_one_active保护下归档旧版并原子激活新版。（权限：analyst/cfo） |

### 3.5 M5 财务指标计算与比率分析

#### 3.5.1 M5 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 标准指标库与AST安全公式引擎 | （FR-M5-01, CR-02）内置14项上市公司标准财务指标（含ROE、净利率、毛利率、资产负债率、流动比率、速动比率、总资产周转率ASSET_TURNOVER、营收增长率、研发费用率RND_RATIO、净现比OCF_TO_PROFIT等），通过AST白名单解析禁止eval。 |
| 2 | 偿债能力分析 | （FR-M5-02）计算流动比率、速动比率、资产负债率、利息保障倍数；零分母或科目缺失统一输出null。 |
| 3 | 盈利能力分析 | （FR-M5-03）计算毛利率、净利率、净资产收益率（ROE）并输出同口径上期同比与行业参考均值。 |
| 4 | 营运与研发投入分析 | （FR-M5-04）计算应收账款周转率（期初期末平均口径）与研发费用率（RND_EXP / REV × 100%）。 |
| 5 | 现金流与成长能力分析 | （FR-M5-05, CR-02）计算净现比（OCF / NET_PROFIT）、经营现金流比率、自由现金流与同法定报告期口径营收增长率（FY对比上一FY，Q3对比上年Q3）。 |

#### 3.5.2 M5 模块结构

![图3-9 M5 财务指标计算与比率分析结构图](diagrams/fig3_09_m5_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/finance.py | 指标定义、多公司指标查询与批量重算REST入口 |
| backend/app/services/finance.py；services/expressions.py | AST安全公式计算引擎、法定报告期同口径基期解析（FY->去年FY、Q3->去年Q3）与溯源快照保存 |
| frontend/src/views/P09IndicatorView.vue | 多公司可切换五维财务指标分析与多期趋势页 |

#### 3.5.3 M5 类图与接口汇总

![图3-10 M5 财务指标计算与比率分析类图](diagrams/fig3_10_m5_class.png)

**表3-5 M5 财务指标计算与比率分析接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M5 财务指标计算与比率分析 | `GET /api/v1/indicator-definitions` | 查询14项标准财务指标定义、公式与引用标准科目。（权限：已登录五角色） |
| 2 | M5 财务指标计算与比率分析 | `POST /api/v1/indicator-definitions` | 新增或更新指标公式，通过AST白名单校验语法与科目合法性。（权限：analyst/admin） |
| 3 | M5 财务指标计算与比率分析 | `GET /api/v1/indicators` | [V2.0升级] 查询指定公司法定报告期指标值、计算过程、同口径同比（FY/Q3严格匹配）与行业均值。（权限：已登录五角色） |
| 4 | M5 财务指标计算与比率分析 | `POST /api/v1/indicator-runs` | [V2.0升级] 基于生效法定报告期报表触发单公司或多公司指标重算并记录source_snapshot。（权限：analyst/cfo） |

### 3.6 M6 多公司智能预警与风险识别

#### 3.6.1 M6 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 多公司预警规则配置 | （FR-M6-01）由CFO/admin维护适用于全自选池上市公司的净现比、资产负债率、净利率、流动比率及披露完整性预警规则。 |
| 2 | 全自选池异常指标识别 | （FR-M6-02, CR-02）支持单公司或全自选池批量运行预警检测，按（规则+公司+法定报告期）去重合并避免刷屏。 |
| 3 | 多公司财务风险综合评分 | （FR-M6-03, CR-02）默认按五维财务风险权重（偿债20%/盈利25%/营运15%/成长15%/现金流25%，支持在P-15按允许的5个维度自定义子集配比且合计=100，结果保留2位小数）输出单公司评分与公式轨迹（面向 cfo/analyst/auditor；admin 在 P-10 仅管理预警规则配置）。 |
| 4 | 合规与公开披露风险提示 | （FR-M6-04）识别关键披露项缺口与极端周期亏损信号（如光伏周期毛利/净利承压），仅做风险提示不作法律或投资定性。 |
| 5 | 预警推送与闭环处置跟踪 | （FR-M6-05）CFO指派责任人、写入risk_alert_event处置时间线与站内通知，关闭预警强制要求填写处置说明。 |

#### 3.6.2 M6 模块结构

![图3-11 M6 智能预警与风险识别结构图](diagrams/fig3_11_m6_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/finance.py | 预警规则、单/多公司检测评估、预警总览列表、指派/关闭与风险评分REST入口 |
| backend/app/services/finance.py | 全公司风险扫描编排、去重合并、状态流转与权重评分公式轨迹记录 |
| frontend/src/views/P10RiskAlertView.vue | 多公司风险预警总览、按公司筛选与处置时间线看板 |

#### 3.6.3 M6 类图与接口汇总

![图3-12 M6 智能预警与风险识别类图](diagrams/fig3_12_m6_class.png)

**表3-6 M6 多公司智能预警与风险识别接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M6 多公司智能预警与风险识别 | `GET /api/v1/alert-rules` | 查询全部指标阈值与披露合规预警规则。（权限：cfo/analyst/auditor/admin） |
| 2 | M6 多公司智能预警与风险识别 | `POST /api/v1/alert-rules` | 新增预警规则并校验条件表达式及编码唯一性。（权限：cfo/admin） |
| 3 | M6 多公司智能预警与风险识别 | `POST /api/v1/alerts/evaluate` | [V2.0升级] 对单公司或全部自选上市公司运行规则扫描，去重生成/合并预警。（权限：analyst/cfo） |
| 4 | M6 多公司智能预警与风险识别 | `GET /api/v1/alerts` | [V2.0升级] 查询单公司或全公司预警总览列表、处置时间线及按公司汇总统计。（权限：cfo/analyst/auditor） |
| 5 | M6 多公司智能预警与风险识别 | `POST /api/v1/alerts/{id}/assign` | 由CFO指派处置责任人并触发站内通知。（权限：cfo） |
| 6 | M6 多公司智能预警与风险识别 | `POST /api/v1/alerts/{id}/close` | 关闭预警并记录闭环原因。（权限：analyst/cfo） |
| 7 | M6 多公司智能预警与风险识别 | `GET /api/v1/risk-scores` | [V2.0升级] 查询单公司风险评分拆解，或不传company_id返回全部自选池公司横向风险评分分布。（权限：cfo/analyst/auditor） |

### 3.7 M7 单/多公司智能财务问答与对话分析

#### 3.7.1 M7 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 单/多公司自然语言查询 | （FR-M7-01, CR-02）支持scope_type='single'单公司深挖与scope_type='multi'多公司横向对比提问（如“对比宁德时代、比亚迪与贵州茅台2025年毛利率与净现比”），受控查询取数，严禁原始SQL执行。 |
| 2 | 对话式报告与跨公司解读 | （FR-M7-02）结合生效公开报表、14项指标与CAS知识库生成对比归因与结构化ECharts图表数据，缺失数据不捏造。 |
| 3 | 公开财报溯源与引用 | （FR-M7-03）每条回答强制绑定逐公司的报告期、报表版本、公开披露出处citations与计算过程calc_process。 |
| 4 | 多轮对话与上下文隔离 | （FR-M7-04）会话按user_id严格隔离，多公司会话逐一校验company_ids授权范围，历史消息读取重验权限。 |
| 5 | 问答审计与反馈 | （FR-M7-05）用户评分与文字反馈绑定agent_version与task_id并写入sys_audit_log，固定附带“AI辅助解读，不构成投资建议”。 |

#### 3.7.2 M7 模块结构

![图3-13 M7 智能财务问答与对话分析结构图](diagrams/fig3_13_m7_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/intelligence.py | 单/多公司问答会话、对话提问与反馈REST入口 |
| backend/app/services/qa.py | 单/多公司受控取数编排、跨公司对比图表生成、越权SQL拦截、幂等保护与主备/规则引擎降级 |
| frontend/src/views/P11QaChatView.vue；P07WorkflowView.vue | 支持单公司/多公司范围选择器的智能财务问答与引用溯源页 |

#### 3.7.3 M7 类图与接口汇总

![图3-14 M7 智能财务问答与对话分析类图](diagrams/fig3_14_m7_class.png)

**表3-7 M7 单/多公司智能财务问答与对话分析接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M7 单/多公司智能财务问答与对话分析 | `GET /api/v1/qa-sessions` | 查询当前用户历史单/多公司问答会话列表。（权限：已登录五角色） |
| 2 | M7 单/多公司智能财务问答与对话分析 | `POST /api/v1/qa-sessions` | [V2.0升级] 新建单公司或多公司对比问答会话，持久化scope_type与company_ids_json。（权限：已登录五角色） |
| 3 | M7 单/多公司智能财务问答与对话分析 | `GET /api/v1/qa-sessions/{id}/messages` | 查询会话消息、跨公司图表数据、citations溯源与calc_process。（权限：已登录五角色） |
| 4 | M7 单/多公司智能财务问答与对话分析 | `POST /api/v1/qa-sessions/{id}/messages` | [V2.0升级] 提交单/多公司财务提问，返回文字解读、横向对比chart_data与逐公司公开报表引用。（权限：已登录五角色） |
| 5 | M7 单/多公司智能财务问答与对话分析 | `POST /api/v1/qa-messages/{msg_id}/feedback` | 提交问答满意度反馈并关联agent_version与task_id。（权限：已登录五角色） |

### 3.8 M8 跨公司横向对比与行业对标分析

#### 3.8.1 M8 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 跨公司横向对比矩阵 | （FR-M8-02, CR-02）新增GET /api/v1/comparisons核心端点，支持用户任选2~5家真实上市公司、多法定报告期、多财务指标与核心报表科目进行横向雷达图/柱状图对比、行业排名与多期趋势联动。 |
| 2 | 真实同业对标企业库 | （FR-M8-01）维护亿纬锂能、五粮液、格力电器、通威股份等真实行业参考样本，经CFO审核（audit_status=1）后方可参与行业均值计算。 |
| 3 | 估值与资本市场表现 | （FR-M8-03）展示PE/PB参考估值及30天时效标识，明确标注非实时行情。 |
| 4 | 多公司标杆对比报告 | （FR-M8-04）复用M9报告引擎生成多公司横向对比总览研报（scope_type='multi'）。 |
| 5 | 监管披露完整性核查 | （FR-M8-05）针对法定报告期核查关键披露科目与比率完备度并输出缺口等级。 |

#### 3.8.2 M8 模块结构

![图3-15 M8 行业对标与同业分析结构图](diagrams/fig3_15_m8_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/intelligence.py | 跨公司横向对比矩阵、同业对标企业库、估值与披露完整性核查REST入口 |
| backend/app/services/reporting.py | 跨公司多期指标/科目矩阵聚合排名、同业样本审核控制与披露核查引擎 |
| frontend/src/views/P12BenchmarkView.vue | 跨公司横向对比工作台（雷达图、分指标对比表、趋势对比与披露缺口） |

#### 3.8.3 M8 类图与接口汇总

![图3-16 M8 行业对标与同业分析类图](diagrams/fig3_16_m8_class.png)

**表3-8 M8 跨公司横向对比与行业对标分析接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M8 跨公司横向对比与行业对标分析 | `GET /api/v1/comparisons` | [V2.0新增] 跨公司横向对比核心接口，返回多公司指标矩阵、科目规模对比、自动排名、多期趋势序列与数据来源清单。（权限：公开(自选池)/已登录） |
| 2 | M8 跨公司横向对比与行业对标分析 | `GET /api/v1/peers` | 查询真实同业对标样本库。（权限：ir/cfo/analyst/auditor） |
| 3 | M8 跨公司横向对比与行业对标分析 | `POST /api/v1/peers` | 新增对标企业样本，默认audit_status=0待审核。（权限：ir/analyst） |
| 4 | M8 跨公司横向对比与行业对标分析 | `POST /api/v1/peers/{id}/approve` | CFO审批对标样本准入。（权限：cfo） |
| 5 | M8 跨公司横向对比与行业对标分析 | `GET /api/v1/benchmarks` | 对比指定上市公司生效指标与已审核同业均值及估值。（权限：ir/cfo/analyst） |
| 6 | M8 跨公司横向对比与行业对标分析 | `GET /api/v1/disclosure-checks` | 查询监管披露完整性检查项与缺口统计。（权限：ir/cfo/auditor） |
| 7 | M8 跨公司横向对比与行业对标分析 | `POST /api/v1/disclosure-checks/run` | 基于生效报表重新运行披露完整性核查（D-01-V2.0）。（权限：ir/cfo） |

### 3.9 M9 单/多公司智能报告生成与审核流

#### 3.9.1 M9 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 单/多公司报告模板管理 | （FR-M9-01）维护单公司法定报告期深度研报模板、多公司横向对比总览研报模板、专项归因模板与IR对外口径模板。 |
| 2 | 法定报告期深度报告生成 | （FR-M9-02）基于单公司生效三大报表、14项指标与风险信号自动生成结构化草稿，固化snapshot_meta与出处引用。 |
| 3 | 多公司横向对比研报生成 | （FR-M9-03, CR-02）支持scope_type='multi'与company_ids数组，一键生成跨5家真实上市公司的横向对比分析报告草稿。 |
| 4 | 披露/IR材料辅助生成 | （FR-M9-04）IR口径报告自动执行字段脱敏并显式标注“非最终稿/非实时/已脱敏/不构成投资建议”。 |
| 5 | 报告审核与发布流 | （FR-M9-05）基于乐观锁revision控制“草稿/退回→待审核→已审核→已发布只读”状态机，全链路留痕report_review_log。 |

#### 3.9.2 M9 模块结构

![图3-17 M9 智能报告生成与解读结构图](diagrams/fig3_17_m9_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/intelligence.py | 报告模板、单/多公司生成、提交/审批/退回/发布与导出REST入口 |
| backend/app/services/reporting.py | 多公司锁取数快照、Markdown渲染、IR自动脱敏与CFO审核状态机 |
| frontend/src/views/P13ReportView.vue | 单/多公司智能研报中心、预览、审核流转与导出页面 |

#### 3.9.3 M9 类图与接口汇总

![图3-18 M9 智能报告生成与解读类图](diagrams/fig3_18_m9_class.png)

**表3-9 M9 单/多公司智能报告生成与审核流接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M9 单/多公司智能报告生成与审核流 | `GET /api/v1/report-templates` | 查询报告模板，IR角色自动隐藏内部口径模板。（权限：已登录五角色） |
| 2 | M9 单/多公司智能报告生成与审核流 | `POST /api/v1/report-templates` | 新增报告模板。（权限：admin/cfo/ir） |
| 3 | M9 单/多公司智能报告生成与审核流 | `GET /api/v1/reports` | 查询单/多公司报告清单及审核链记录。（权限：已登录五角色） |
| 4 | M9 单/多公司智能报告生成与审核流 | `POST /api/v1/reports/generate` | [V2.0升级] 支持单公司或多公司（scope_type='multi'）横向对比研报草稿生成，自动汇总各公司公开披露引用。（权限：analyst/ir/cfo） |
| 5 | M9 单/多公司智能报告生成与审核流 | `POST /api/v1/reports/{id}/submit` | 将草稿或退回报告提交CFO审核。（权限：analyst/ir） |
| 6 | M9 单/多公司智能报告生成与审核流 | `POST /api/v1/reports/{id}/approve` | CFO审批通过报告。（权限：cfo） |
| 7 | M9 单/多公司智能报告生成与审核流 | `POST /api/v1/reports/{id}/reject` | CFO退回待审核报告要求修订。（权限：cfo） |
| 8 | M9 单/多公司智能报告生成与审核流 | `POST /api/v1/reports/{id}/publish` | CFO正式发布已审核报告，发布后永久只读。（权限：cfo） |
| 9 | M9 单/多公司智能报告生成与审核流 | `GET /api/v1/reports/{id}/export` | 导出报告Markdown文本与标准文件名。（权限：已登录五角色） |

### 3.10 M10 多公司总览大盘、驾驶舱与系统参数

#### 3.10.1 M10 功能定义

| 序号 | 功能点 | 功能点详细说明 |
| --- | --- | --- |
| 1 | 多上市公司财务总览大盘 | （FR-M10-01, CR-02）新增GET /api/v1/overview作为系统默认首页入口，全景展示5家真实上市公司在选定法定报告期的营收/净利/现金流/ROE/毛利率/研发费用率/风险状态排行、行业分布与公开披露出处，点击任意公司即可一键下钻。 |
| 2 | 单公司财务驾驶舱与快捷切换 | （FR-M10-01, CR-02）升级GET /api/v1/dashboard，移除V1.0的is_demo限制，支持在5家真实上市公司与6个法定报告期间自由切换查看KPI卡、多期趋势与活跃预警。 |
| 3 | 公告与站内消息通知 | （FR-M10-02）支持系统公告发布、有效期/目标范围过滤及用户级已读状态记录。 |
| 4 | 系统参数与统一数据字典 | （FR-M10-03/04）外置同步调度频率、缺失率阈值、风险评分权重与保留周期；维护5大真实行业、科目大类、指标分类与法定报告期类型字典，被引用项禁止停用。 |

#### 3.10.2 M10 模块结构

![图3-19 M10 看板与系统参数结构图](diagrams/fig3_19_m10_structure.png)

| 组件（包路径） | 职责说明 |
| --- | --- |
| backend/app/api/portal.py | 多公司总览大盘、单公司驾驶舱、公告通知、系统参数与数据字典REST入口 |
| backend/app/services/portal.py | 自选池多公司指标汇总聚合、单公司驾驶舱查询、参数区间校验审计与字典引用检查 |
| frontend/src/views/P01PortalView.vue；P14DashboardView.vue；P15SystemParamView.vue；P16DictionaryView.vue；P18AnnouncementView.vue | 多公司总览大盘首页、单公司深度驾驶舱、系统参数、数据字典与公告中心页面 |

#### 3.10.3 M10 类图与接口汇总

![图3-20 M10 看板与系统参数类图](diagrams/fig3_20_m10_class.png)

**表3-10 M10 多公司总览大盘、驾驶舱与系统参数接口说明**

| 序号 | 模块名称 | 接口路径 | 说明与权限 |
| --- | --- | --- | --- |
| 1 | M10 多公司总览大盘、驾驶舱与系统参数 | `GET /api/v1/overview` | [V2.0新增] 多上市公司财务报表总览大盘核心接口，汇总自选池全部真实公司核心规模、关键比率、风险概况、行业分布与公开披露日期。（权限：公开(自选池)/已登录） |
| 2 | M10 多公司总览大盘、驾驶舱与系统参数 | `GET /api/v1/dashboard` | [V2.0升级] 单公司财务驾驶舱，已移除is_demo限制，支持多真实上市公司下拉切换并返回公开财报溯源信息。（权限：公开(自选公司)/已登录） |
| 3 | M10 多公司总览大盘、驾驶舱与系统参数 | `GET /api/v1/announcements` | 查询有效期内公告与个人预警/任务消息，附当前用户is_read状态。（权限：公开/已登录） |
| 4 | M10 多公司总览大盘、驾驶舱与系统参数 | `POST /api/v1/announcements` | 发布全员或定向部门/用户公告。（权限：admin/cfo） |
| 5 | M10 多公司总览大盘、驾驶舱与系统参数 | `POST /api/v1/notifications/read-all` | 将当前用户所有未读消息在sys_announcement_read中标记已读。（权限：已登录五角色） |
| 6 | M10 多公司总览大盘、驾驶舱与系统参数 | `GET /api/v1/parameters` | 查询系统运行参数清单。（权限：admin/cfo/auditor） |
| 7 | M10 多公司总览大盘、驾驶舱与系统参数 | `PUT /api/v1/parameters/{param_code}` | 校验区间与类型后更新系统参数并写前后值审计。（权限：admin/cfo） |
| 8 | M10 多公司总览大盘、驾驶舱与系统参数 | `GET /api/v1/dictionaries` | 查询行业（5大真实行业）、科目大类、指标分类与报告期类型字典。（权限：已登录五角色） |
| 9 | M10 多公司总览大盘、驾驶舱与系统参数 | `POST /api/v1/dictionaries` | 新增或编辑字典项。（权限：admin） |
| 10 | M10 多公司总览大盘、驾驶舱与系统参数 | `PUT /api/v1/dictionaries/{id}/status` | 启停字典项。（权限：admin） |

## 4 数据库设计

### 4.1 数据库引擎与 V2.0 升级概述

- **双引擎支持**：生产基准为 PostgreSQL 14（`pg_advisory_xact_lock` + `NUMERIC(18,2)` + `JSONB` + 部分唯一索引），本地交付库为 SQLite 3（`BEGIN IMMEDIATE` + `PRAGMA foreign_keys = ON` + 部分唯一索引），另提供 MySQL 8.0 InnoDB/utf8mb4 兼容建表脚本；应用启动时自动维护运行时辅助表 `fas_runtime_state`。

- **V2.0 向后兼容扩展（CR-02）**：保持 40 张业务表主体结构与全部 83 条外键稳定，重点对 4 张核心表增补 16 个字段：`fin_company`（+6 列多公司档案与自选池字段）、`fin_statement_header`（+6 列法定报告期与公开披露溯源字段）、`qa_session`（+2 列多公司问答范围字段）、`report_doc`（+2 列多公司研报范围字段）；`fin_account` 扩展至 38 个标准科目；`fin_indicator_def` 补齐至 14 项标准财务指标；`sys_user_scope` 预置 5 角色 × 5 真实上市公司 = 25 条授权记录。

- **预置 5 家真实上市公司（方案 A，全部 `is_demo=0`, `is_watchlist=1`, `data_provider='eastmoney'`）**：

| company_id | company_code | company_name | stock_code | exchange | industry_code | industry_name | market_segment |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | CATL | 宁德时代新能源科技股份有限公司 | 300750.SZ | SZ | POWER_EQUIP | 电力设备/动力电池 | 创业板 |
| 2 | BYD | 比亚迪股份有限公司 | 002594.SZ | SZ | AUTOMOTIVE | 汽车/新能源整车 | 深市主板 |
| 3 | MOUTAI | 贵州茅台酒股份有限公司 | 600519.SH | SH | FOOD_BEV | 食品饮料/白酒 | 沪市主板 |
| 4 | MIDEA | 美的集团股份有限公司 | 000333.SZ | SZ | HOME_APPL | 家用电器/智能制造 | 深市主板 |
| 5 | LONGI | 隆基绿能科技股份有限公司 | 601012.SH | SH | SOLAR_PV | 光伏设备/新能源 | 沪市主板 |

### 4.2 命名规范

| 规范项 | 约定 | 说明 |
| --- | --- | --- |
| 表名 | 小写 snake_case + 业务域前缀 | `org_` / `sys_` / `etl_` / `ai_` / `agent_` / `fin_` / `risk_` / `qa_` / `peer_` / `report_` |
| 主外键 | 业务对象 `_id`（统一 `BIGINT`） | `company_id`、`header_id`、`account_id`、`ind_def_id` |
| 业务编码 | `*_code` + 全局唯一约束 | `company_code`、`source_code`、`ind_code`、`rule_code` |
| 金额与比率精度 | `NUMERIC(18,2)` / `NUMERIC(18,4)` | 财务金额基准单位统一 `万元`，杜绝浮点误差 |
| 法定报告期 | `period VARCHAR(16)` + `report_type` | `2022-12`~`2025-12`（`FY`）、`2025-09`、`2026-09`（`Q3`） |
| 并发与业务版本 | `version` 业务版本 + `revision` 乐观锁 | 报表 `version` 字符串，报告 `version` 整数，`revision` 防并发覆盖 |

### 4.3 实体关系与关联设计

| 序号 | 主表 | 从表 | 外键字段→主键 | 关联类型 | 级联规则 | 约束名 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | org_department | org_department | parent_id → dept_id | 1 : 0..N | ON DELETE SET NULL | fk_org_department_parent_id |
| 2 | sys_role | sys_user | role_id → role_id | 1 : 0..N | ON DELETE RESTRICT | fk_sys_user_role_id |
| 3 | org_department | sys_user | dept_id → dept_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_user_dept_id |
| 4 | sys_user | sys_audit_log | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_audit_log_operator_id |
| 5 | fin_company | data_source | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_data_source_company_id |
| 6 | sys_user | data_source | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_data_source_operator_id |
| 7 | fin_company | sys_data_permission | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_sys_data_permission_company_id |
| 8 | data_source | sys_data_permission | source_id → source_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_data_permission_source_id |
| 9 | org_department | sys_data_permission | dept_id → dept_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_data_permission_dept_id |
| 10 | sys_user | sys_data_permission | updated_by → user_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_data_permission_updated_by |
| 11 | data_source | etl_batch | source_id → source_id | 1 : 0..N | ON DELETE RESTRICT | fk_etl_batch_source_id |
| 12 | sys_user | etl_batch | trigger_user_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_etl_batch_trigger_user_id |
| 13 | etl_batch | etl_batch | upstream_batch_id → batch_id | 1 : 0..N | ON DELETE SET NULL | fk_etl_batch_upstream_batch_id |
| 14 | etl_batch | etl_quality_issue | batch_id → batch_id | 1 : 0..N | ON DELETE CASCADE | fk_etl_quality_issue_batch_id |
| 15 | sys_user | etl_quality_issue | handler_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_etl_quality_issue_handler_id |
| 16 | ai_llm_config | ai_llm_config | fallback_llm_id → llm_id | 1 : 0..N | ON DELETE SET NULL | fk_ai_llm_config_fallback_llm_id |
| 17 | sys_user | ai_llm_config | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_ai_llm_config_operator_id |
| 18 | sys_user | ai_knowledge_base | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_ai_knowledge_base_operator_id |
| 19 | ai_llm_config | ai_agent | llm_id → llm_id | 1 : 0..N | ON DELETE SET NULL | fk_ai_agent_llm_id |
| 20 | ai_knowledge_base | ai_agent | kb_id → kb_id | 1 : 0..N | ON DELETE SET NULL | fk_ai_agent_kb_id |
| 21 | sys_user | ai_agent | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_ai_agent_operator_id |
| 22 | sys_user | agent_workflow | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_agent_workflow_operator_id |
| 23 | ai_agent | agent_task | agent_id → agent_id | 1 : 0..N | ON DELETE RESTRICT | fk_agent_task_agent_id |
| 24 | agent_workflow | agent_task | workflow_id → workflow_id | 1 : 0..N | ON DELETE SET NULL | fk_agent_task_workflow_id |
| 25 | agent_task | agent_task | parent_task_id → task_id | 1 : 0..N | ON DELETE SET NULL | fk_agent_task_parent_task_id |
| 26 | sys_user | agent_task | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_agent_task_operator_id |
| 27 | sys_user | fin_stmt_template | created_by → user_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_stmt_template_created_by |
| 28 | fin_stmt_template | fin_account_mapping | template_id → template_id | 1 : 0..N | ON DELETE CASCADE | fk_fin_account_mapping_template_id |
| 29 | fin_account | fin_account_mapping | std_account_id → account_id | 1 : 0..N | ON DELETE CASCADE | fk_fin_account_mapping_std_account_id |
| 30 | fin_company | fin_statement_header | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_fin_statement_header_company_id |
| 31 | fin_stmt_template | fin_statement_header | template_id → template_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_statement_header_template_id |
| 32 | etl_batch | fin_statement_header | batch_id → batch_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_statement_header_batch_id |
| 33 | sys_user | fin_statement_header | reviewer_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_statement_header_reviewer_id |
| 34 | sys_user | fin_statement_header | created_by → user_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_statement_header_created_by |
| 35 | fin_statement_header | fin_statement | header_id → header_id | 1 : 0..N | ON DELETE CASCADE | fk_fin_statement_header_id |
| 36 | fin_company | fin_statement | company_id → company_id | 1 : 0..N | ON DELETE CASCADE | fk_fin_statement_company_id |
| 37 | fin_account | fin_statement | account_id → account_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_statement_account_id |
| 38 | fin_company | fin_reconciliation | company_id → company_id | 1 : 0..N | ON DELETE CASCADE | fk_fin_reconciliation_company_id |
| 39 | fin_statement_header | fin_reconciliation | header_id → header_id | 1 : 0..N | ON DELETE CASCADE | fk_fin_reconciliation_header_id |
| 40 | sys_user | fin_reconciliation | reviewer_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_reconciliation_reviewer_id |
| 41 | sys_user | fin_indicator_def | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_indicator_def_operator_id |
| 42 | fin_company | fin_indicator | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_fin_indicator_company_id |
| 43 | fin_indicator_def | fin_indicator | ind_def_id → ind_def_id | 1 : 0..N | ON DELETE RESTRICT | fk_fin_indicator_ind_def_id |
| 44 | fin_statement | fin_indicator | source_stmt_id → stmt_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_indicator_source_stmt_id |
| 45 | fin_statement_header | fin_indicator | header_id → header_id | 1 : 0..N | ON DELETE SET NULL | fk_fin_indicator_header_id |
| 46 | sys_user | risk_alert_rule | owner_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_risk_alert_rule_owner_id |
| 47 | sys_user | risk_alert_rule | created_by → user_id | 1 : 0..N | ON DELETE SET NULL | fk_risk_alert_rule_created_by |
| 48 | risk_alert_rule | risk_alert | rule_id → rule_id | 1 : 0..N | ON DELETE RESTRICT | fk_risk_alert_rule_id |
| 49 | fin_company | risk_alert | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_risk_alert_company_id |
| 50 | sys_user | risk_alert | owner_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_risk_alert_owner_id |
| 51 | sys_user | risk_alert | confirmer_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_risk_alert_confirmer_id |
| 52 | fin_company | risk_score_record | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_risk_score_record_company_id |
| 53 | sys_user | qa_session | user_id → user_id | 1 : 0..N | ON DELETE RESTRICT | fk_qa_session_user_id |
| 54 | fin_company | qa_session | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_qa_session_company_id |
| 55 | qa_session | qa_message | session_id → session_id | 1 : 0..N | ON DELETE CASCADE | fk_qa_message_session_id |
| 56 | sys_user | qa_message | user_id → user_id | 1 : 0..N | ON DELETE CASCADE | fk_qa_message_user_id |
| 57 | ai_agent | qa_message | agent_id → agent_id | 1 : 0..N | ON DELETE SET NULL | fk_qa_message_agent_id |
| 58 | agent_task | qa_message | task_id → task_id | 1 : 0..N | ON DELETE SET NULL | fk_qa_message_task_id |
| 59 | sys_user | peer_company | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_peer_company_operator_id |
| 60 | sys_user | peer_company | auditor_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_peer_company_auditor_id |
| 61 | sys_user | report_template | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_report_template_operator_id |
| 62 | fin_company | report_doc | company_id → company_id | 1 : 0..N | ON DELETE RESTRICT | fk_report_doc_company_id |
| 63 | report_template | report_doc | template_id → template_id | 1 : 0..N | ON DELETE SET NULL | fk_report_doc_template_id |
| 64 | sys_user | report_doc | author_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_report_doc_author_id |
| 65 | sys_user | report_doc | reviewer_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_report_doc_reviewer_id |
| 66 | report_doc | report_review_log | report_id → report_id | 1 : 0..N | ON DELETE CASCADE | fk_report_review_log_report_id |
| 67 | sys_user | report_review_log | actor_id → user_id | 1 : 0..N | ON DELETE CASCADE | fk_report_review_log_actor_id |
| 68 | org_department | sys_announcement | target_dept_id → dept_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_announcement_target_dept_id |
| 69 | sys_user | sys_announcement | target_user_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_announcement_target_user_id |
| 70 | sys_user | sys_announcement | publisher_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_announcement_publisher_id |
| 71 | sys_user | sys_param | updated_by → user_id | 1 : 0..N | ON DELETE SET NULL | fk_sys_param_updated_by |
| 72 | sys_user | sys_user_scope | user_id → user_id | 1 : 0..N | ON DELETE CASCADE | fk_user_scope_user |
| 73 | fin_company | sys_user_scope | company_id → company_id | 1 : 0..N | ON DELETE CASCADE | fk_user_scope_company |
| 74 | org_department | sys_user_scope | dept_id → dept_id | 1 : 0..N | ON DELETE SET NULL | fk_user_scope_dept |
| 75 | sys_announcement | sys_announcement_read | notice_id → notice_id | 1 : 0..N | ON DELETE CASCADE | fk_notice_read_notice |
| 76 | sys_user | sys_announcement_read | user_id → user_id | 1 : 0..N | ON DELETE CASCADE | fk_notice_read_user |
| 77 | etl_batch | etl_archive_file | batch_id → batch_id | 1 : 0..N | ON DELETE CASCADE | fk_archive_batch |
| 78 | agent_workflow | agent_workflow_run | workflow_id → workflow_id | 1 : 0..N | ON DELETE RESTRICT | fk_wf_run_wf |
| 79 | sys_user | agent_workflow_run | operator_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_wf_run_op |
| 80 | risk_alert | risk_alert_event | alert_id → alert_id | 1 : 0..N | ON DELETE CASCADE | fk_alert_event_alert |
| 81 | sys_user | risk_alert_event | actor_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_alert_event_actor |
| 82 | fin_company | peer_disclosure_check | company_id → company_id | 1 : 0..N | ON DELETE CASCADE | fk_disc_check_company |
| 83 | sys_user | org_department | manager_id → user_id | 1 : 0..N | ON DELETE SET NULL | fk_org_department_manager_id |

![图4-1 系统概念实体关系图](../db_design/er/ai_fas_er_conceptual.png)

![图4-2 系统逻辑实体关系图（40张业务表）](diagrams/fig4_2_er_logical_40tables.png)

### 4.4 数据表清单（40 张业务表 + 1 张运行时辅助表）

| 序号 | 所属模块 | 表名 | 中文名 | 字段数 | V2.0 升级说明 |
| --- | --- | --- | --- | --- | --- |
| 1 | M1 用户与权限管理 | `org_department` | 组织架构表 | 10 | V2.0 多公司口径对齐 |
| 2 | M1 用户与权限管理 | `sys_role` | 角色权限表 | 8 | V2.0 多公司口径对齐 |
| 3 | M1 用户与权限管理 | `sys_user` | 用户表 | 18 | V2.0 多公司口径对齐 |
| 4 | M1 用户与权限管理 | `fin_company` | 上市公司主体与档案表 | 16 | **新增 6 列**：`exchange`, `industry_name`, `market_segment`, `is_watchlist`, `data_provider`, `company_profile` |
| 5 | M1 用户与权限管理 | `sys_audit_log` | 操作审计日志表 | 17 | V2.0 多公司口径对齐 |
| 6 | M2 财务数据采集与接入管理 | `data_source` | 数据源配置表 | 18 | V2.0 多公司口径对齐 |
| 7 | M1 用户与权限管理 | `sys_data_permission` | 数据源权限与脱敏策略表 | 12 | V2.0 多公司口径对齐 |
| 8 | M2 财务数据采集与接入管理 | `etl_batch` | 数据抽取与归档批次表 | 20 | V2.0 多公司口径对齐 |
| 9 | M2 财务数据采集与接入管理 | `etl_quality_issue` | 数据质量问题明细表 | 12 | V2.0 多公司口径对齐 |
| 10 | M3 AI智能体管理与编排 | `ai_llm_config` | 大模型服务配置表 | 14 | V2.0 多公司口径对齐 |
| 11 | M3 AI智能体管理与编排 | `ai_knowledge_base` | 领域知识库与文档表 | 14 | V2.0 多公司口径对齐 |
| 12 | M3 AI智能体管理与编排 | `ai_agent` | AI智能体表 | 17 | V2.0 多公司口径对齐 |
| 13 | M3 AI智能体管理与编排 | `agent_workflow` | 智能体编排工作流表 | 12 | V2.0 多公司口径对齐 |
| 14 | M3 AI智能体管理与编排 | `agent_task` | 智能体任务执行日志表 | 22 | V2.0 多公司口径对齐 |
| 15 | M4 财务报表智能解析 | `fin_account` | 会计科目表 | 11 | V2.0 多公司口径对齐 |
| 16 | M4 财务报表智能解析 | `fin_stmt_template` | 财务报表模板表 | 10 | V2.0 多公司口径对齐 |
| 17 | M4 财务报表智能解析 | `fin_account_mapping` | 报表科目映射表 | 8 | V2.0 多公司口径对齐 |
| 18 | M4 财务报表智能解析 | `fin_statement_header` | 财务报表版本头表 | 31 | **新增 6 列**：`report_type`, `report_date`, `disclosure_date`, `accounting_standard`, `source_name`, `source_url` |
| 19 | M4 财务报表智能解析 | `fin_statement` | 财务报表明细表 | 17 | V2.0 多公司口径对齐 |
| 20 | M4 财务报表智能解析 | `fin_reconciliation` | 三大报表勾稽校验表 | 18 | V2.0 多公司口径对齐 |
| 21 | M5 财务指标计算与比率分析 | `fin_indicator_def` | 财务指标定义与公式库表 | 13 | V2.0 多公司口径对齐 |
| 22 | M5 财务指标计算与比率分析 | `fin_indicator` | 财务指标计算结果表 | 18 | V2.0 多公司口径对齐 |
| 23 | M6 智能预警与风险识别 | `risk_alert_rule` | 预警规则配置表 | 13 | V2.0 多公司口径对齐 |
| 24 | M6 智能预警与风险识别 | `risk_alert` | 风险预警记录表 | 20 | V2.0 多公司口径对齐 |
| 25 | M6 智能预警与风险识别 | `risk_score_record` | 财务风险综合评分记录表 | 8 | V2.0 多公司口径对齐 |
| 26 | M7 智能财务问答与对话分析 | `qa_session` | 财务问答会话表 | 12 | **新增 2 列**：`scope_type`, `company_ids_json` |
| 27 | M7 智能财务问答与对话分析 | `qa_message` | 财务问答消息与溯源审计表 | 18 | V2.0 多公司口径对齐 |
| 28 | M8 行业对标与同业分析 | `peer_company` | 对标企业库表 | 15 | V2.0 多公司口径对齐 |
| 29 | M9 智能报告生成与解读 | `report_template` | 报告模板表 | 10 | V2.0 多公司口径对齐 |
| 30 | M9 智能报告生成与解读 | `report_doc` | 分析报告表 | 26 | **新增 2 列**：`scope_type`, `company_ids_json` |
| 31 | M9 智能报告生成与解读 | `report_review_log` | 报告审核链留痕表 | 8 | V2.0 多公司口径对齐 |
| 32 | M10 看板与系统参数 | `sys_announcement` | 公告与站内消息通知表 | 14 | V2.0 多公司口径对齐 |
| 33 | M10 看板与系统参数 | `sys_param` | 系统运行参数配置表 | 10 | V2.0 多公司口径对齐 |
| 34 | M10 看板与系统参数 | `sys_dict_item` | 统一数据字典表 | 9 | V2.0 多公司口径对齐 |
| 35 | M1 用户与权限管理 | `sys_user_scope` | 用户数据范围授权表 | 8 | V2.0 多公司口径对齐 |
| 36 | M10 看板与系统参数 | `sys_announcement_read` | 公告消息已读记录表 | 4 | V2.0 多公司口径对齐 |
| 37 | M2 财务数据采集与接入管理 | `etl_archive_file` | 原始数据归档元数据表 | 8 | V2.0 多公司口径对齐 |
| 38 | M3 AI智能体管理与编排 | `agent_workflow_run` | 工作流运行实例表 | 10 | V2.0 多公司口径对齐 |
| 39 | M6 智能预警与风险识别 | `risk_alert_event` | 风险预警处置事件表 | 8 | V2.0 多公司口径对齐 |
| 40 | M8 行业对标与同业分析 | `peer_disclosure_check` | 监管披露完整性核查表 | 10 | V2.0 多公司口径对齐 |
| 41 | 运行时支撑 | `fas_runtime_state` | 运行时状态辅助表 | 3 | 验证码、幂等键、知识索引、归档缓存与口径签名 |

### 4.5 数据表详细设计

#### 4.5.1 组织架构表（org_department）

组织架构表（FR-M1-03）：维护部门层级、编码与负责人归属，支撑组织数据隔离（SRS 4.2.2）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `dept_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 部门主键 |
| `dept_code` | VARCHAR(32) | NOT NULL | UQ | 部门编码 [全局唯一] |
| `dept_name` | VARCHAR(64) | NOT NULL | — | 部门名称 |
| `parent_id` | BIGINT | DEFAULT NULL | FK | 上级部门ID [自关联 org_department] |
| `manager_id` | BIGINT | DEFAULT NULL | — | 部门负责人ID [关联 sys_user.user_id] |
| `level` | SMALLINT | NOT NULL DEFAULT 1 | — | 组织层级 [1 总部，2 一级部门，3 二级部门] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 部门状态 [1 启用，0 停用（停用须先迁移下属用户）] |
| `is_deleted` | SMALLINT | NOT NULL DEFAULT 0 | — | 软删除标识 [0 正常，1 已删除] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.2 角色权限表（sys_role）

角色权限表（FR-M1-02）：RBAC五类角色定义与功能权限矩阵（P-03）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `role_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 角色主键 |
| `role_code` | VARCHAR(16) | NOT NULL | UQ | 角色编码 [analyst/cfo/ir/auditor/admin] |
| `role_name` | VARCHAR(32) | NOT NULL | — | 角色名称 [财务分析师/CFO/董秘IR/内审/管理员] |
| `description` | VARCHAR(255) | — | — | 角色职责描述 |
| `permissions` | JSONB | DEFAULT NULL | — | 功能权限矩阵JSON [模块与操作白名单] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.3 用户表（sys_user）

用户表（FR-M1-01,FR-M1-03）：系统账号、加盐密码哈希、角色与登录锁定控制（SRS 4.2.1）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `user_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 用户主键 |
| `username` | VARCHAR(64) | NOT NULL | UQ | 登录名/工号 [全局唯一] |
| `real_name` | VARCHAR(64) | NOT NULL | — | 真实姓名 |
| `email` | VARCHAR(128) | DEFAULT NULL | UQ | 邮箱 [可用于登录与找回密码] |
| `password_hash` | VARCHAR(128) | NOT NULL | — | 加盐哈希密码 [BCrypt/SHA-256加盐密文] |
| `salt` | VARCHAR(32) | NOT NULL | — | 密码盐值 |
| `role_id` | BIGINT | NOT NULL | FK | 角色ID [关联 sys_role] |
| `role_code` | VARCHAR(16) | NOT NULL | — | 角色编码冗余 [analyst/cfo/ir/auditor/admin] |
| `dept_id` | BIGINT | DEFAULT NULL | FK | 所属部门ID [关联 org_department] |
| `job_title` | VARCHAR(64) | — | — | 岗位名称 |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 账号状态 [1 正常，0 停用，2 冻结] |
| `fail_count` | SMALLINT | NOT NULL DEFAULT 0 | — | 连续登录失败次数 [达5次锁定15分钟] |
| `locked_until` | TIMESTAMP | DEFAULT NULL | — | 锁定截止时间 |
| `last_login_at` | TIMESTAMP | DEFAULT NULL | — | 最近登录时间 |
| `token_version` | INTEGER | NOT NULL DEFAULT 1 | — | 令牌版本号 [注销/改密/改角色递增使旧JWT失效] |
| `is_deleted` | SMALLINT | NOT NULL DEFAULT 0 | — | 软删除标识 [0 正常，1 已删除] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.4 上市公司主体与档案表（fin_company）

上市公司主体与档案表（FR-M1-02,FR-M4-02,CR-02）：维护多真实上市公司证券代码、交易所、板块、行业、自选状态与公开数据源，支撑多公司总览与上市公司主体授权隔离

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `company_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 上市公司主体主键 |
| `company_code` | VARCHAR(32) | NOT NULL | UQ | 公司简称编码 [如 CATL / BYD / MOUTAI / MIDEA / LONGI] |
| `company_name` | VARCHAR(128) | NOT NULL | — | 上市公司全称 [如 宁德时代新能源科技股份有限公司] |
| `stock_code` | VARCHAR(16) | — | — | 证券代码 [如 300750.SZ / 002594.SZ / 600519.SH] |
| `industry_code` | VARCHAR(32) | NOT NULL | — | 所属行业编码 [关联字典 industry，如 POWER_EQUIP] |
| `base_currency` | VARCHAR(8) | NOT NULL DEFAULT 'CNY' | — | 记账本位币 [默认 CNY] |
| `is_demo` | SMALLINT | NOT NULL DEFAULT 0 | — | 兼容演示标识 [V2.0 真实上市公司固定为 0] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `exchange` | VARCHAR(16) | DEFAULT NULL | — | **[V2.0新增]** 证券交易所代码 [SH 上交所 / SZ 深交所 / BJ 北交所] |
| `industry_name` | VARCHAR(64) | DEFAULT NULL | — | **[V2.0新增]** 所属行业中文名称 [如 电力设备/动力电池] |
| `market_segment` | VARCHAR(32) | DEFAULT NULL | — | **[V2.0新增]** 上市板块 [沪市主板 / 深市主板 / 创业板 / 科创板] |
| `is_watchlist` | SMALLINT | NOT NULL DEFAULT 1 | — | **[V2.0新增]** 是否纳入自选总览池 [1 纳入总览大盘，0 移出] |
| `data_provider` | VARCHAR(32) | NOT NULL DEFAULT 'eastmoney' | — | **[V2.0新增]** 主公开财报数据源 [默认 eastmoney 东方财富证券F10] |
| `company_profile` | TEXT | DEFAULT NULL | — | **[V2.0新增]** 上市公司主营业务与简介说明 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.5 操作审计日志表（sys_audit_log）

操作审计日志表（FR-M1-04）：只增不改不删，记录登录、接入、智能体调用、参数变更与报告发布（P-17）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `log_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 审计日志主键 |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 操作人ID [关联 sys_user] |
| `operator_name` | VARCHAR(64) | NOT NULL | — | 操作人账号/姓名 |
| `module_code` | VARCHAR(32) | NOT NULL | — | 模块标识 [login/ingest/agent/statement/report/param/auth] |
| `action_type` | VARCHAR(32) | NOT NULL | — | 操作类型 [login/create/update/publish/invoke/export] |
| `target_type` | VARCHAR(32) | — | — | 目标对象类型 |
| `target_id` | VARCHAR(64) | — | — | 目标对象ID |
| `target_name` | VARCHAR(128) | — | — | 目标对象名称 |
| `prompt_summary` | TEXT | DEFAULT NULL | — | 提示词摘要(智能体) [FR-M1-04强制留痕] |
| `output_summary` | TEXT | DEFAULT NULL | — | 输出摘要 |
| `before_val` | TEXT | DEFAULT NULL | — | 变更前值 |
| `after_val` | TEXT | DEFAULT NULL | — | 变更后值 |
| `change_reason` | VARCHAR(255) | — | — | 变更或操作原因 |
| `source_ip` | VARCHAR(64) | — | — | 来源IP地址 |
| `result_status` | SMALLINT | NOT NULL DEFAULT 1 | — | 执行结果 [1 成功，0 失败/拒绝] |
| `error_msg` | VARCHAR(512) | — | — | 失败原因 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 操作时间 |

#### 4.5.6 数据源配置表（data_source）

公开财报与文件数据源配置表（FR-M2-01,FR-M2-02,FR-M2-04,CR-02）：维护东方财富F10公开财报接口及公开财报文件上传源的连接、字段映射与调度计划

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `source_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 数据源主键 |
| `source_code` | VARCHAR(32) | NOT NULL | UQ | 数据源编码 [全局唯一，如 DS-EM-CATL / DS-FILE-PUBLIC] |
| `source_name` | VARCHAR(64) | NOT NULL | — | 数据源名称 |
| `source_type` | VARCHAR(32) | NOT NULL | — | 数据源类型 [public_api 公开财报接口 / file 财报文件上传] |
| `company_id` | BIGINT | NOT NULL | FK | 所属上市公司ID [关联 fin_company] |
| `conn_config` | TEXT | NOT NULL | — | 连接配置与凭证(加密) [含endpoint与加密token] |
| `extract_freq` | VARCHAR(32) | — | — | 调度Cron表达式 [如 0 2 * * *] |
| `retry_times` | SMALLINT | NOT NULL DEFAULT 3 | — | 失败重试次数 |
| `retry_interval_sec` | INTEGER | NOT NULL DEFAULT 60 | — | 重试间隔(秒) |
| `field_map` | JSONB | DEFAULT NULL | — | 字段映射与清洗规则JSON |
| `clean_strategy` | VARCHAR(64) | DEFAULT 'standard' | — | 清洗策略 [standard/isolate_missing/strict] |
| `status` | SMALLINT | NOT NULL DEFAULT 0 | — | 配置状态 [0 草稿，1 启用，2 停用] |
| `last_sync_at` | TIMESTAMP | DEFAULT NULL | — | 最近同步时间 |
| `quality_score` | NUMERIC(5,2) | DEFAULT NULL | — | 最近质量评分 [0~100] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 维护操作人ID [关联 sys_user] |
| `is_deleted` | SMALLINT | NOT NULL DEFAULT 0 | — | 软删除标识 [0 正常，1 已删除] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.7 数据源权限与脱敏策略表（sys_data_permission）

数据源权限与脱敏策略表（FR-M1-05）：配置不同角色对上市公司主体/数据源的访问范围及敏感字段脱敏规则（P-15）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `perm_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 策略主键 |
| `role_code` | VARCHAR(16) | NOT NULL | — | 授权角色编码 [analyst/cfo/ir/auditor/admin] |
| `company_id` | BIGINT | NOT NULL | FK | 授权上市公司ID [关联 fin_company] |
| `source_id` | BIGINT | DEFAULT NULL | FK | 数据源ID(空表示全源) [关联 data_source] |
| `dept_id` | BIGINT | DEFAULT NULL | FK | 数据隔离部门ID [关联 org_department] |
| `field_name` | VARCHAR(64) | NOT NULL | — | 受控字段名 [如 api_token / internal_note / valuation_note] |
| `mask_rule` | VARCHAR(64) | NOT NULL | — | 脱敏规则 [如 keep_last4 / full_mask / plain] |
| `access_scope` | VARCHAR(32) | NOT NULL DEFAULT 'read' | — | 访问范围 [read 只读 / export 可导出 / deny 拒绝] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 生效状态 [1 启用，0 停用] |
| `updated_by` | BIGINT | DEFAULT NULL | FK | 修改人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.8 数据抽取与归档批次表（etl_batch）

数据抽取与归档批次表（FR-M2-02,FR-M2-04,FR-M2-05）：按批次记录抽取清洗、上游依赖、质量评分、阻断状态与只读归档血缘（P-04/P-05）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `batch_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 批次主键 |
| `batch_no` | VARCHAR(32) | NOT NULL | UQ | 批次号 [如 B20261103-001] |
| `source_id` | BIGINT | NOT NULL | FK | 关联数据源ID [关联 data_source] |
| `trigger_type` | VARCHAR(16) | NOT NULL DEFAULT 'manual' | — | 触发方式 [schedule/manual/retry] |
| `trigger_user_id` | BIGINT | DEFAULT NULL | FK | 触发人ID [关联 sys_user] |
| `upstream_batch_id` | BIGINT | DEFAULT NULL | FK | 上游依赖批次ID [自关联 etl_batch] |
| `total_rows` | INTEGER | NOT NULL DEFAULT 0 | — | 抽取总行数 |
| `success_rows` | INTEGER | NOT NULL DEFAULT 0 | — | 清洗成功行数 |
| `error_rows` | INTEGER | NOT NULL DEFAULT 0 | — | 异常隔离行数 |
| `missing_rate` | NUMERIC(5,2) | NOT NULL DEFAULT 0.00 | — | 关键科目缺失率(%) [超阈值阻断后续分析] |
| `quality_score` | NUMERIC(5,2) | DEFAULT NULL | — | 批次质量评分 |
| `is_blocked` | SMALLINT | NOT NULL DEFAULT 0 | — | 是否质量阻断 [0 放行，1 阻断] |
| `archive_status` | SMALLINT | NOT NULL DEFAULT 1 | — | 归档状态 [1 只读归档，0 未归档] |
| `retain_until` | DATE | DEFAULT NULL | — | 保留到期日 [按参数 archive.retain_days] |
| `status` | SMALLINT | NOT NULL DEFAULT 0 | — | 执行状态 [0 排队/等待上游，1 运行中，2 成功，3 失败] |
| `started_at` | TIMESTAMP | DEFAULT NULL | — | 开始时间 |
| `finished_at` | TIMESTAMP | DEFAULT NULL | — | 结束时间 |
| `next_run_at` | TIMESTAMP | DEFAULT NULL | — | 下次调度时间 |
| `error_msg` | VARCHAR(512) | — | — | 失败原因 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |

#### 4.5.9 数据质量问题明细表（etl_quality_issue）

数据质量问题明细表（FR-M2-03,FR-M2-05）：记录质量校验异常行、原始报文血缘与修正处理状态（P-05）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `issue_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 问题主键 |
| `batch_id` | BIGINT | NOT NULL | FK | 所属批次ID [关联 etl_batch] |
| `row_no` | INTEGER | NOT NULL | — | 原始行号 |
| `account_name` | VARCHAR(128) | — | — | 涉及科目 |
| `raw_payload` | JSONB | DEFAULT NULL | — | 原始行数据快照(血缘) [只读原始记录] |
| `issue_type` | VARCHAR(32) | NOT NULL | — | 问题类型 [期初值缺失/金额类型错误/空值/勾稽异常] |
| `issue_desc` | VARCHAR(255) | NOT NULL | — | 问题描述 |
| `severity` | SMALLINT | NOT NULL DEFAULT 1 | — | 严重级别 [1 提示，2 阻断] |
| `handle_status` | SMALLINT | NOT NULL DEFAULT 0 | — | 处理状态 [0 待修正，1 已修正，2 已忽略] |
| `handler_id` | BIGINT | DEFAULT NULL | FK | 处理人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 检出时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.10 大模型服务配置表（ai_llm_config）

大模型服务配置表（FR-M3-05）：管理大模型服务商、加密API密钥、主备切换与规则引擎降级策略（P-06）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `llm_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 模型配置主键 |
| `provider_code` | VARCHAR(32) | NOT NULL | UQ | 服务商编码 [openai/qwen/ernie/rule_engine] |
| `provider_name` | VARCHAR(64) | NOT NULL | — | 服务商显示名 |
| `model_name` | VARCHAR(64) | NOT NULL | UQ | 模型名称 |
| `api_endpoint` | VARCHAR(255) | — | — | API端点地址 |
| `api_key_enc` | VARCHAR(512) | — | — | 加密API密钥 [不以明文展示] |
| `is_primary` | SMALLINT | NOT NULL DEFAULT 0 | — | 是否主用模型 [1 主用，0 备用/降级] |
| `fallback_llm_id` | BIGINT | DEFAULT NULL | FK | 降级备用模型ID [自关联 ai_llm_config] |
| `timeout_ms` | INTEGER | NOT NULL DEFAULT 30000 | — | 调用超时(毫秒) |
| `connectivity_status` | SMALLINT | NOT NULL DEFAULT 1 | — | 连通性状态 [1 连通，0 异常离线] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 配置人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.11 领域知识库与文档表（ai_knowledge_base）

领域知识库与文档表（FR-M3-03）：维护RAG领域知识文档、检索Top-K参数与向量索引生效状态（P-06）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `kb_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 知识库主键 |
| `kb_code` | VARCHAR(32) | NOT NULL | UQ | 知识库编码 |
| `kb_name` | VARCHAR(64) | NOT NULL | — | 知识库名称 |
| `doc_title` | VARCHAR(128) | NOT NULL | — | 知识文档标题 |
| `doc_file_name` | VARCHAR(255) | — | — | 上传文件名 |
| `doc_content` | TEXT | DEFAULT NULL | — | 文档正文内容 |
| `top_k` | SMALLINT | NOT NULL DEFAULT 5 | — | RAG检索Top-K [默认5] |
| `index_status` | SMALLINT | NOT NULL DEFAULT 0 | — | 向量索引状态 [0 待建索引，1 已生效] |
| `version` | VARCHAR(16) | NOT NULL DEFAULT 'V1.0' | — | 知识库版本 |
| `indexed_at` | TIMESTAMP | DEFAULT NULL | — | 最近索引时间 |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 维护人ID [关联 sys_user] |
| `is_deleted` | SMALLINT | NOT NULL DEFAULT 0 | — | 软删除标识 [0 正常，1 已删除] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.12 AI智能体表（ai_agent）

AI智能体表（FR-M3-01,FR-M3-03）：注册报表解析、指标计算、风险识别、报告生成与问答智能体（SRS 4.2.7）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `agent_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 智能体主键 |
| `agent_code` | VARCHAR(32) | NOT NULL | UQ | 智能体编码 |
| `agent_name` | VARCHAR(64) | NOT NULL | — | 智能体名称 |
| `agent_type` | VARCHAR(32) | NOT NULL | — | 智能体类型 [parse/calc/risk/report/qa（同类型至少启用一个）] |
| `llm_id` | BIGINT | DEFAULT NULL | FK | 绑定大模型ID [关联 ai_llm_config] |
| `model_provider` | VARCHAR(32) | — | — | 模型服务商 |
| `model_name` | VARCHAR(64) | — | — | 模型名称 |
| `tools` | JSONB | DEFAULT NULL | — | 白名单工具集JSON [仅允许白名单工具] |
| `prompt_tpl` | TEXT | DEFAULT NULL | — | 系统提示词模板 |
| `prompt_version` | VARCHAR(16) | NOT NULL DEFAULT 'V1.0' | — | 提示词/智能体版本 [供负反馈追溯] |
| `kb_id` | BIGINT | DEFAULT NULL | FK | 关联知识库ID [关联 ai_knowledge_base] |
| `status` | SMALLINT | NOT NULL DEFAULT 0 | — | 状态 [0 草稿，1 启用，2 停用] |
| `timeout_ms` | INTEGER | NOT NULL DEFAULT 60000 | — | 超时时间(毫秒) |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 操作人ID [关联 sys_user] |
| `is_deleted` | SMALLINT | NOT NULL DEFAULT 0 | — | 软删除标识 [0 正常，1 已删除] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.13 智能体编排工作流表（agent_workflow）

智能体编排工作流表（FR-M3-02）：定义多智能体有向无环图（DAG）节点依赖与触发条件（P-07）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `workflow_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 工作流主键 |
| `workflow_code` | VARCHAR(32) | NOT NULL | UQ | 工作流编码 |
| `workflow_name` | VARCHAR(64) | NOT NULL | — | 工作流名称 |
| `trigger_mode` | VARCHAR(32) | NOT NULL DEFAULT 'manual' | — | 触发条件 [manual/on_statement_active/cron] |
| `dag_nodes` | JSONB | NOT NULL | — | 编排节点列表JSON [绑定各阶段 agent_id] |
| `dag_edges` | JSONB | NOT NULL | — | 有向依赖边JSON [须通过无环校验] |
| `is_acyclic_verified` | SMALLINT | NOT NULL DEFAULT 0 | — | 无环校验标识 [1 已校验无环，0 未通过] |
| `revision` | INTEGER | NOT NULL DEFAULT 1 | — | 乐观锁版本号 [防并发覆盖] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 状态 [0 草稿，1 启用，2 停用] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 创建/维护人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.14 智能体任务执行日志表（agent_task）

智能体任务执行日志表（FR-M3-04）：记录智能体单步及工作流调用上下文、Token成本、耗时与可回放轨迹（SRS 4.2.8）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `task_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 任务主键 |
| `task_no` | VARCHAR(32) | NOT NULL | UQ | 任务流水号 [如 TASK-20261209-001] |
| `agent_id` | BIGINT | NOT NULL | FK | 关联智能体ID [关联 ai_agent] |
| `workflow_id` | BIGINT | DEFAULT NULL | FK | 关联工作流ID [关联 agent_workflow] |
| `run_id` | BIGINT | DEFAULT NULL | — | 关联工作流运行实例ID [关联 agent_workflow_run] |
| `node_id` | VARCHAR(64) | DEFAULT NULL | — | DAG节点标识 |
| `attempt_no` | SMALLINT | NOT NULL DEFAULT 1 | — | 重试序号 [默认1] |
| `parent_task_id` | BIGINT | DEFAULT NULL | FK | 父任务ID [自关联 agent_task] |
| `agent_version` | VARCHAR(16) | DEFAULT 'V1.0' | — | 执行时智能体版本 |
| `input_summary` | TEXT | DEFAULT NULL | — | 输入摘要(脱敏) |
| `output_summary` | TEXT | DEFAULT NULL | — | 输出摘要 |
| `status` | SMALLINT | NOT NULL DEFAULT 0 | — | 执行状态 [0 排队，1 运行，2 成功，3 失败] |
| `cost_tokens` | INTEGER | NOT NULL DEFAULT 0 | — | 消耗令牌数 |
| `elapsed_ms` | INTEGER | NOT NULL DEFAULT 0 | — | 执行耗时(毫秒) |
| `actual_model` | VARCHAR(64) | DEFAULT NULL | — | 实际执行模型名 [含降级后模型] |
| `exec_mode` | VARCHAR(16) | NOT NULL DEFAULT 'llm' | — | 执行模式 [llm/backup/rule_engine] |
| `fallback_reason` | VARCHAR(255) | DEFAULT NULL | — | 降级原因说明 |
| `error_msg` | VARCHAR(512) | — | — | 错误堆栈摘要 |
| `trace_log` | TEXT | DEFAULT NULL | — | 节点执行轨迹JSON/文本 [供执行回放] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 触发人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `finished_at` | TIMESTAMP | DEFAULT NULL | — | 完成时间 |

#### 4.5.15 会计科目表（fin_account）

会计科目表（FR-M4-01）：标准会计科目体系与借贷方向，指标取数与映射口径基础（SRS 4.2.5）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `account_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 科目主键 |
| `account_code` | VARCHAR(32) | NOT NULL | UQ | 科目编码 [如 6001 / 1122] |
| `account_name` | VARCHAR(128) | NOT NULL | — | 科目名称 |
| `std_code` | VARCHAR(32) | — | — | 标准科目编码 [如 REV/COGS/AR/INV/RETAINED] |
| `category` | VARCHAR(32) | — | — | 科目大类 [资产/负债/权益/损益/现金流] |
| `direction` | SMALLINT | NOT NULL DEFAULT 1 | — | 余额方向 [1 借，2 贷] |
| `is_leaf` | SMALLINT | NOT NULL DEFAULT 1 | — | 是否末级科目 [1 末级，0 非末级] |
| `parent_code` | VARCHAR(32) | — | — | 上级科目编码 |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.16 财务报表模板表（fin_stmt_template）

财务报表模板表（FR-M4-01）：维护三大报表标准模板与管理口径模板版本（P-08）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `template_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 报表模板主键 |
| `template_code` | VARCHAR(32) | NOT NULL | UQ | 模板编码 |
| `template_name` | VARCHAR(64) | NOT NULL | — | 模板名称 [如 三大报表标准模板 V1.0] |
| `stmt_type` | SMALLINT | NOT NULL DEFAULT 0 | — | 适用报表类型 [0 通用三大表，1 资产负债表，2 利润表，3 现金流量表] |
| `version` | VARCHAR(16) | NOT NULL DEFAULT 'V1.0' | — | 模板版本 |
| `structure_config` | JSONB | DEFAULT NULL | — |  |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `created_by` | BIGINT | DEFAULT NULL | FK | 创建人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.17 报表科目映射表（fin_account_mapping）

报表科目映射表（FR-M4-01）：维护模板内源科目到标准科目的映射关系，同一模板标准科目不冲突（P-08）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `mapping_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 映射主键 |
| `template_id` | BIGINT | NOT NULL | UQ/FK | 所属模板ID [关联 fin_stmt_template] |
| `source_account_name` | VARCHAR(128) | NOT NULL | — | 源报表科目名 [如 营业收入] |
| `std_account_id` | BIGINT | NOT NULL | FK | 标准科目ID [关联 fin_account] |
| `std_code` | VARCHAR(32) | NOT NULL | UQ | 标准科目编码 [如 REV，同模板唯一防冲突] |
| `map_status` | SMALLINT | NOT NULL DEFAULT 1 | — | 映射状态 [1 一致，0 冲突待核] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.18 财务报表版本头表（fin_statement_header）

财务报表版本头表（FR-M4-02,FR-M4-04,CR-01,CR-02）：按上市公司+法定报告期+报表类型管理多版本及公开披露溯源，复核勾稽后唯一生效

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `header_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 报表版本主键 |
| `company_id` | BIGINT | NOT NULL | UQ/FK | 所属主体ID [关联 fin_company] |
| `stmt_type` | SMALLINT | NOT NULL | UQ | 报表类型 [1 资产负债表，2 利润表，3 现金流量表] |
| `period` | VARCHAR(8) | NOT NULL | UQ | 法定报告期 [如 2022-12/2023-12/2024-12/2025-12/2025-09/2026-09] |
| `version` | VARCHAR(16) | NOT NULL DEFAULT 'V1.0' | UQ | 版本号文本 [如 V0.9 / V1.0 / V1.1] |
| `version_num` | SMALLINT | NOT NULL DEFAULT 1 | — | 版本序号 |
| `template_id` | BIGINT | DEFAULT NULL | FK | 使用模板ID [关联 fin_stmt_template] |
| `batch_id` | BIGINT | DEFAULT NULL | FK | 来源抽取批次ID [关联 etl_batch] |
| `source_file_name` | VARCHAR(255) | — | — | 上传原始文件名 |
| `currency` | VARCHAR(8) | NOT NULL DEFAULT 'CNY' | — | 币种 |
| `unit` | VARCHAR(16) | NOT NULL DEFAULT '万元' | — | 金额单位 |
| `is_reviewed` | SMALLINT | NOT NULL DEFAULT 0 | — | 人工复核状态 [0 待复核，1 已复核] |
| `review_note` | VARCHAR(255) | — | — | 复核说明 |
| `reviewer_id` | BIGINT | DEFAULT NULL | FK | 复核人ID [关联 sys_user] |
| `reviewed_at` | TIMESTAMP | DEFAULT NULL | — | 复核时间 |
| `is_reconciled` | SMALLINT | NOT NULL DEFAULT 0 | — | 勾稽校验状态 [0 未通过，1 已通过] |
| `parse_status` | VARCHAR(16) | NOT NULL DEFAULT 'parsed' | — | 解析状态 [parsed/reviewed/active/archived] |
| `is_active` | SMALLINT | NOT NULL DEFAULT 0 | — | 是否当前生效版本 [1 当前生效(同期间类型唯一)，0 候选/历史只读] |
| `revision` | INTEGER | NOT NULL DEFAULT 1 | — | 乐观锁并发版本号 [防多端并发激活冲突] |
| `activated_by` | BIGINT | DEFAULT NULL | — | 激活生效操作人ID |
| `activated_at` | TIMESTAMP | DEFAULT NULL | — | 激活生效时间 |
| `adjust_reason` | VARCHAR(255) | — | — | 版本/口径调整说明 [CR-01调整原因必填] |
| `created_by` | BIGINT | DEFAULT NULL | FK | 上传/创建人ID [关联 sys_user] |
| `report_type` | VARCHAR(16) | NOT NULL DEFAULT 'FY' | — | **[V2.0新增]** 法定报告期类型 [FY 年报 / Q3 三季报 / H1 半年报 / Q1 一季报] |
| `report_date` | VARCHAR(16) | DEFAULT NULL | — | **[V2.0新增]** 报告期截止日期 [如 2025-12-31 / 2026-09-30] |
| `disclosure_date` | VARCHAR(16) | DEFAULT NULL | — | **[V2.0新增]** 交易所公告披露日期 [如 2026-03-15] |
| `accounting_standard` | VARCHAR(32) | NOT NULL DEFAULT 'CAS' | — | **[V2.0新增]** 会计准则 [默认 CAS 中国企业会计准则合并报表] |
| `source_name` | VARCHAR(128) | DEFAULT NULL | — | **[V2.0新增]** 公开数据源名称 [如 东方财富证券F10公开财报] |
| `source_url` | VARCHAR(512) | DEFAULT NULL | — | **[V2.0新增]** 公开披露/接口溯源URL |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.19 财务报表明细表（fin_statement）

财务报表明细表（FR-M4-02,FR-M4-05）：存储解析后的三大报表结构化科目金额与置信度（SRS 4.2.4）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `stmt_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 报表明细主键 |
| `header_id` | BIGINT | NOT NULL | UQ/FK | 所属报表版本ID [关联 fin_statement_header] |
| `company_id` | BIGINT | NOT NULL | FK | 所属主体ID [关联 fin_company] |
| `stmt_type` | SMALLINT | NOT NULL | — | 报表类型 [1 资产负债表，2 利润表，3 现金流量表] |
| `period` | VARCHAR(8) | NOT NULL | — | 法定报告期 [如 2025-12 / 2026-09] |
| `account_id` | BIGINT | DEFAULT NULL | FK | 关联标准科目ID [关联 fin_account] |
| `account_code` | VARCHAR(32) | NOT NULL | UQ | 科目编码 |
| `account_name` | VARCHAR(128) | NOT NULL | — | 科目名称 |
| `amount` | NUMERIC(18,2) | NOT NULL DEFAULT 0.00 | — | 金额(万元) |
| `currency` | VARCHAR(8) | NOT NULL DEFAULT 'CNY' | — | 币种 |
| `version` | SMALLINT | NOT NULL DEFAULT 1 | — | 版本序号 |
| `is_active` | SMALLINT | NOT NULL DEFAULT 0 | — | 是否生效口径 [1 生效，0 历史/候选] |
| `parse_confidence` | NUMERIC(5,2) | DEFAULT 100.00 | — | 解析置信度(%) [低于阈值转人工复核] |
| `review_status` | SMALLINT | NOT NULL DEFAULT 1 | — | 行项目状态 [1 通过，0 待复核] |
| `line_no` | INTEGER | NOT NULL DEFAULT 0 | — | 报表行次 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.20 三大报表勾稽校验表（fin_reconciliation）

三大报表勾稽校验表（FR-M4-03）：记录表内与表间勾稽恒等校验结果、偏差金额与人工复核证据（P-08）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `recon_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 勾稽校验主键 |
| `company_id` | BIGINT | NOT NULL | FK | 所属主体ID [关联 fin_company] |
| `period` | VARCHAR(8) | NOT NULL | — | 会计期间 |
| `header_id` | BIGINT | NOT NULL | FK | 关联报表版本ID [关联 fin_statement_header] |
| `recon_run_id` | VARCHAR(64) | DEFAULT NULL | — | 单次勾稽校验批次号 |
| `related_headers` | JSONB | DEFAULT NULL | — | 参与表间勾稽的关联报表头ID列表JSON |
| `rule_code` | VARCHAR(32) | NOT NULL | — | 勾稽规则编码 |
| `rule_version` | VARCHAR(16) | NOT NULL DEFAULT 'V1.0' | — | 勾稽规则版本 [默认V1.0] |
| `rule_name` | VARCHAR(128) | NOT NULL | — | 校验项名称 [如 资产=负债+权益 / 未分配利润勾稽] |
| `left_value` | NUMERIC(18,2) | NOT NULL DEFAULT 0.00 | — | 左值(万元) |
| `right_value` | NUMERIC(18,2) | NOT NULL DEFAULT 0.00 | — | 右值(万元) |
| `diff_value` | NUMERIC(18,2) | NOT NULL DEFAULT 0.00 | — | 差异值(万元) |
| `threshold` | NUMERIC(18,2) | NOT NULL DEFAULT 0.01 | — | 允许误差阈值 |
| `check_status` | SMALLINT | NOT NULL DEFAULT 1 | — | 校验结果 [1 通过，0 存在差异] |
| `review_note` | VARCHAR(255) | — | — | 差异复核说明 |
| `reviewer_id` | BIGINT | DEFAULT NULL | FK | 复核人ID [关联 sys_user] |
| `checked_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 校验时间 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |

#### 4.5.21 财务指标定义与公式库表（fin_indicator_def）

财务指标定义与公式库表（FR-M5-01,FR-M9-04）：集中维护五类财务能力指标编码、计算公式、引用科目与对外IR可见口径（P-09）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `ind_def_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 指标定义主键 |
| `ind_code` | VARCHAR(32) | NOT NULL | UQ | 指标编码 [如 GROSS_MARGIN / CURRENT_RATIO] |
| `ind_name` | VARCHAR(64) | NOT NULL | — | 指标名称 |
| `ind_category` | VARCHAR(32) | NOT NULL | — | 指标类别 [solvency偿债/profitability盈利/operation营运/cashflow现金流/growth成长] |
| `formula_expr` | VARCHAR(255) | NOT NULL | — | 计算公式表达式 [引用标准科目编码] |
| `formula_desc` | VARCHAR(255) | — | — | 口径说明 |
| `ref_accounts` | JSONB | DEFAULT NULL | — | 依赖标准科目编码列表JSON [保存前校验科目须存在于映射表] |
| `unit` | VARCHAR(16) | NOT NULL DEFAULT '%' | — | 计量单位 [%/倍/次/万元/亿元] |
| `is_external_visible` | SMALLINT | NOT NULL DEFAULT 1 | — | 对外IR口径可见 [1 对外可见，0 仅内部] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 维护人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.22 财务指标计算结果表（fin_indicator）

财务指标计算结果表（FR-M5-02,FR-M5-03,FR-M5-04,FR-M5-05）：存储按生效报表计算的财务指标数值、同比环比、行业对标值与计算溯源（SRS 4.2.6）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `ind_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 指标结果主键 |
| `company_id` | BIGINT | NOT NULL | UQ/FK | 所属主体ID [关联 fin_company] |
| `ind_def_id` | BIGINT | NOT NULL | FK | 指标定义ID [关联 fin_indicator_def] |
| `ind_code` | VARCHAR(32) | NOT NULL | UQ | 指标编码 |
| `ind_name` | VARCHAR(64) | NOT NULL | — | 指标名称 |
| `period` | VARCHAR(8) | NOT NULL | UQ | 法定报告期 [如 2025-12 / 2026-09] |
| `value` | NUMERIC(18,4) | DEFAULT NULL | — | 指标数值 [分母为0或缺失时为NULL前端显示''—''] |
| `unit` | VARCHAR(16) | — | — | 单位 [%/倍/次/万元] |
| `formula` | VARCHAR(255) | — | — | 计算口径/公式 |
| `calc_detail` | JSONB | DEFAULT NULL | — | 计算明细与取数科目溯源JSON |
| `compare_yoy` | NUMERIC(10,4) | DEFAULT NULL | — | 同比增长率/差值 |
| `compare_mom` | NUMERIC(10,4) | DEFAULT NULL | — | 环比增长率/差值 |
| `benchmark` | NUMERIC(18,4) | DEFAULT NULL | — | 同业对标均值 |
| `calc_run_id` | VARCHAR(64) | DEFAULT NULL | — | 指标重算批次号 |
| `source_snapshot` | JSONB | DEFAULT NULL | — | 计算输入科目与版本快照JSON |
| `source_stmt_id` | BIGINT | DEFAULT NULL | FK | 主来源报表明细ID [关联 fin_statement] |
| `header_id` | BIGINT | DEFAULT NULL | FK | 来源报表生效版本ID [关联 fin_statement_header] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 计算时间 |

#### 4.5.23 预警规则配置表（risk_alert_rule）

预警规则配置表（FR-M6-01,FR-M6-04）：配置指标阈值、与/或组合条件、内控规则来源及默认责任人（P-10）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `rule_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 规则主键 |
| `rule_code` | VARCHAR(32) | NOT NULL | UQ | 规则编码 [如 RULE-CF-01 / R-01] |
| `rule_name` | VARCHAR(128) | NOT NULL | — | 规则名称 |
| `rule_category` | VARCHAR(32) | NOT NULL DEFAULT 'indicator' | — | 规则类别 [indicator指标异常 / compliance合规内控] |
| `ind_code` | VARCHAR(32) | — | — | 关联指标编码 [关联 fin_indicator_def] |
| `condition_expr` | VARCHAR(255) | NOT NULL | — | 触发条件表达式 [支持与/或组合，如 经营现金流<0 AND 连续期数>=2] |
| `alert_level` | SMALLINT | NOT NULL DEFAULT 2 | — | 默认预警级别 [1 提示，2 重要/中风险，3 严重/高风险] |
| `owner_id` | BIGINT | DEFAULT NULL | FK | 默认处置责任人ID [关联 sys_user] |
| `rule_source` | VARCHAR(64) | — | — | 规则依据来源 [如 教学内控规则R-01] |
| `is_active` | SMALLINT | NOT NULL DEFAULT 1 | — | 是否启用 [1 启用，0 停用] |
| `created_by` | BIGINT | DEFAULT NULL | FK | 创建人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.24 风险预警记录表（risk_alert）

风险预警记录表（FR-M6-02,FR-M6-04,FR-M6-05）：存储预警触发结果、重复合并次数、归因溯源与指派闭环状态（SRS 4.2.9 + P-10）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `alert_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 预警主键 |
| `alert_no` | VARCHAR(32) | NOT NULL | UQ | 预警编号 [如 ALT-001] |
| `rule_id` | BIGINT | NOT NULL | FK | 关联规则ID [关联 risk_alert_rule] |
| `company_id` | BIGINT | NOT NULL | FK | 所属主体ID [关联 fin_company] |
| `period` | VARCHAR(8) | NOT NULL | — | 法定报告期 [如 2025-12 / 2026-09] |
| `ind_code` | VARCHAR(32) | — | — | 关联指标编码 |
| `alert_level` | SMALLINT | NOT NULL DEFAULT 1 | — | 预警级别 [1 提示，2 重要/中风险，3 严重/高风险] |
| `deviation` | NUMERIC(10,4) | DEFAULT NULL | — | 偏离度 |
| `content` | VARCHAR(512) | NOT NULL | — | 预警内容描述 |
| `attribution` | TEXT | DEFAULT NULL | — | 成因归因与凭证溯源 |
| `trigger_count` | INTEGER | NOT NULL DEFAULT 1 | — | 重复触发合并次数 [未闭环前不重复刷屏] |
| `owner_id` | BIGINT | DEFAULT NULL | FK | 处置责任人ID [关联 sys_user] |
| `confirmer_id` | BIGINT | DEFAULT NULL | FK | 确认指派人ID(CFO) [关联 sys_user] |
| `status` | SMALLINT | NOT NULL DEFAULT 0 | — | 处置状态 [0 待处理，1 跟进中/处理中，2 已闭环] |
| `handle_note` | VARCHAR(255) | — | — | 处置与闭环说明 [关闭预警前必填] |
| `due_at` | TIMESTAMP | DEFAULT NULL | — | 处置截止时间 [超期触发升级提醒] |
| `escalated_at` | TIMESTAMP | DEFAULT NULL | — | 超期升级时间 |
| `closed_at` | TIMESTAMP | DEFAULT NULL | — | 闭环时间 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 生成时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.25 财务风险综合评分记录表（risk_score_record）

财务风险综合评分记录表（FR-M6-03）：基于多维财务指标按系统参数权重加权计算风险综合评分（P-10）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `score_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 评分主键 |
| `company_id` | BIGINT | NOT NULL | UQ/FK | 所属主体ID [关联 fin_company] |
| `period` | VARCHAR(8) | NOT NULL | UQ | 法定报告期 [如 2025-12 / 2026-09] |
| `total_score` | NUMERIC(5,2) | NOT NULL | — | 综合风险评分(0-100) [如 72.00] |
| `risk_level` | VARCHAR(16) | NOT NULL | — | 风险等级 [低风险/中风险/高风险] |
| `dimension_detail` | JSONB | NOT NULL | — | 分维度权重与得分JSON [五维权重: 偿债20%/盈利25%/营运15%/成长15%/现金流25%] |
| `formula_trace` | TEXT | DEFAULT NULL | — | 归一化与加权公式明细 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 评估时间 |

#### 4.5.26 财务问答会话表（qa_session）

财务问答会话表（FR-M7-01,FR-M7-04,CR-02）：支持单公司深度分析与多公司横向对比的多轮智能问答会话隔离

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `session_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 会话主键 |
| `session_code` | VARCHAR(32) | NOT NULL | UQ | 会话编号 |
| `user_id` | BIGINT | NOT NULL | FK | 所属用户ID [按用户隔离，关联 sys_user] |
| `company_id` | BIGINT | NOT NULL | FK | 授权上市公司ID [关联 fin_company] |
| `period` | VARCHAR(8) | — | — | 默认分析期间 |
| `title` | VARCHAR(128) | NOT NULL | — | 会话标题 |
| `context_summary` | TEXT | DEFAULT NULL | — | 超长上下文自动摘要 |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 会话状态 [1 活跃，0 已归档] |
| `scope_type` | VARCHAR(16) | NOT NULL DEFAULT 'single' | — | **[V2.0新增]** 问答分析范围类型 [single 单公司深度分析 / multi 多公司横向对比] |
| `company_ids_json` | JSONB | DEFAULT NULL | — | **[V2.0新增]** 多公司问答覆盖的上市公司ID列表JSON [如 [1,2,3,4,5]] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.27 财务问答消息与溯源审计表（qa_message）

财务问答消息与溯源审计表（FR-M7-01,FR-M7-02,FR-M7-03,FR-M7-05）：问答记录只增不删，保存受控查询、计算引用溯源、智能体版本与负反馈（P-11）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `msg_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 消息主键 |
| `msg_code` | VARCHAR(32) | NOT NULL | UQ | 问答记录编号 [如 QA-CATL-001] |
| `session_id` | BIGINT | NOT NULL | FK | 所属会话ID [关联 qa_session] |
| `user_id` | BIGINT | NOT NULL | FK | 提问用户ID [关联 sys_user] |
| `question_text` | TEXT | NOT NULL | — | 用户自然语言问题 [禁止原始SQL和写操作] |
| `intent_type` | VARCHAR(32) | — | — | 识别意图类型 [indicator_query/attribution/compare] |
| `controlled_query_spec` | JSONB | DEFAULT NULL | — | 受控查询结构化参数JSON [只读授权上市公司主体] |
| `answer_text` | TEXT | NOT NULL | — | 智能体解读回答 [须标注不构成投资建议] |
| `chart_data` | JSONB | DEFAULT NULL | — | 附带图表数据JSON |
| `citations` | JSONB | NOT NULL | — | 数据溯源引用树JSON [缺失引用视为无效结论] |
| `calc_process` | TEXT | DEFAULT NULL | — | 计算过程说明 |
| `agent_id` | BIGINT | DEFAULT NULL | FK | 执行智能体ID [关联 ai_agent] |
| `agent_version` | VARCHAR(16) | DEFAULT 'V1.0' | — | 执行智能体版本 [供问答审计与改进] |
| `task_id` | BIGINT | DEFAULT NULL | FK | 关联任务日志ID [关联 agent_task] |
| `feedback_score` | VARCHAR(16) | — | — | 用户反馈评分 [满意/一般/不满意] |
| `feedback_note` | VARCHAR(255) | — | — | 纠错反馈说明 |
| `feedback_at` | TIMESTAMP | DEFAULT NULL | — | 反馈时间 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 问答时间 |

#### 4.5.28 对标企业库表（peer_company）

同业对标企业库表（FR-M8-01..03,CR-02）：维护同行业真实上市公司对标样本、审核状态、公开财务摘要与估值信息

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `peer_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 对标企业主键 |
| `company_code` | VARCHAR(32) | NOT NULL | UQ | 企业编码 |
| `company_name` | VARCHAR(128) | NOT NULL | — | 企业名称 [教学虚构企业名] |
| `industry_code` | VARCHAR(32) | NOT NULL | — | 行业编码 [关联数据字典 industry] |
| `audit_status` | SMALLINT | NOT NULL DEFAULT 0 | — | 审核状态 [0 待审核，1 已审核（未审核不参与对标）] |
| `fin_summary` | JSONB | DEFAULT NULL | — | 关键财务指标摘要JSON [缺失项不补零] |
| `valuation_pe` | NUMERIC(10,2) | DEFAULT NULL | — | 市盈率PE(非实时) |
| `valuation_pb` | NUMERIC(10,2) | DEFAULT NULL | — | 市净率PB(非实时) |
| `valuation_date` | DATE | DEFAULT NULL | — | 估值数据时点 [标注非实时] |
| `source` | VARCHAR(64) | NOT NULL | — | 数据来源标注 [如 教学模拟数据] |
| `is_active` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 录入维护人ID [关联 sys_user] |
| `auditor_id` | BIGINT | DEFAULT NULL | FK | 审核人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.29 报告模板表（report_template）

报告模板表（FR-M9-01,FR-M9-04）：维护法定报告期分析报告、专项分析、同业对标与IR披露模板及内外口径隔离标识（P-13）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `template_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 报告模板主键 |
| `template_code` | VARCHAR(32) | NOT NULL | UQ | 模板编码 |
| `template_name` | VARCHAR(64) | NOT NULL | UQ | 模板名称 [全系统唯一] |
| `template_type` | VARCHAR(32) | NOT NULL | — | 模板类型 [monthly/special/ir/benchmark] |
| `sections_config` | JSONB | NOT NULL | — | 章节结构与数据绑定JSON [支持章节开关配置] |
| `is_external_caliber` | SMALLINT | NOT NULL DEFAULT 0 | — | 是否对外脱敏口径 [1 对外IR口径，0 内部口径] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 启用状态 [1 启用，0 停用] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 维护人ID [关联 sys_user] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.30 分析报告表（report_doc）

智能分析报告表（FR-M9-02..05,CR-02）：存储单公司及多公司横向对比分析报告草稿、审核流转状态与引用快照，发布后只读

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `report_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 报告主键 |
| `company_id` | BIGINT | NOT NULL | FK | 所属主体ID [关联 fin_company] |
| `report_type` | VARCHAR(32) | NOT NULL | — | 报告类型 [monthly/special/ir/benchmark] |
| `title` | VARCHAR(128) | NOT NULL | — | 报告标题 |
| `period` | VARCHAR(16) | — | — | 报告期间 |
| `scope_desc` | VARCHAR(255) | — | — | 专项分析范围 [FR-M9-03专项范围] |
| `template_id` | BIGINT | DEFAULT NULL | FK | 关联模板ID [关联 report_template] |
| `content` | TEXT | DEFAULT NULL | — | 报告正文与图表引用 |
| `citations` | JSONB | DEFAULT NULL | — | 数据来源引用清单JSON |
| `is_external_caliber` | SMALLINT | NOT NULL DEFAULT 0 | — | 是否对外脱敏口径 [1 对外材料(标注非最终稿/非实时/已脱敏)] |
| `series_id` | VARCHAR(64) | DEFAULT NULL | — | 报告系列标识 [串联多版本报告] |
| `parent_report_id` | BIGINT | DEFAULT NULL | — | 父版本报告ID |
| `version` | SMALLINT | NOT NULL DEFAULT 1 | — | 版本号 |
| `revision` | INTEGER | NOT NULL DEFAULT 1 | — | 乐观锁并发版本号 [审核状态流转控制] |
| `snapshot_meta` | JSONB | DEFAULT NULL | — | 报告生成时所引用报表与指标版本快照JSON |
| `status` | SMALLINT | NOT NULL DEFAULT 0 | — | 报告状态 [0 草稿，1 审核中，2 已审核，3 已发布(只读)，4 退回] |
| `author_id` | BIGINT | DEFAULT NULL | FK | 撰写/生成人ID [关联 sys_user] |
| `reviewer_id` | BIGINT | DEFAULT NULL | FK | 审核人ID [关联 sys_user] |
| `review_note` | VARCHAR(255) | — | — | 审核意见 [退回时必填] |
| `reviewed_at` | TIMESTAMP | DEFAULT NULL | — | 审核时间 |
| `published_at` | TIMESTAMP | DEFAULT NULL | — | 发布时间 |
| `is_deleted` | SMALLINT | NOT NULL DEFAULT 0 | — | 软删除标识 [0 正常，1 已删除] |
| `scope_type` | VARCHAR(16) | NOT NULL DEFAULT 'single' | — | **[V2.0新增]** 报告分析范围类型 [single 单公司分析 / multi 多公司横向对比总览] |
| `company_ids_json` | JSONB | DEFAULT NULL | — | **[V2.0新增]** 多公司报告覆盖的上市公司ID列表JSON [如 [1,2,3,4,5]] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.31 报告审核链留痕表（report_review_log）

报告审核链留痕表（FR-M9-05）：记录报告提交、审核通过、退回修改与发布全链路状态流转（P-13）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `review_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 审核记录主键 |
| `report_id` | BIGINT | NOT NULL | FK | 关联报告ID [关联 report_doc] |
| `action` | VARCHAR(16) | NOT NULL | — | 审核动作 [submit/approve/reject/publish] |
| `actor_id` | BIGINT | NOT NULL | FK | 操作人ID [关联 sys_user] |
| `from_status` | SMALLINT | NOT NULL | — | 原状态 |
| `to_status` | SMALLINT | NOT NULL | — | 新状态 |
| `review_note` | VARCHAR(255) | — | — | 审核意见/退回原因 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 操作时间 |

#### 4.5.32 公告与站内消息通知表（sys_announcement）

公告与站内消息通知表（FR-M10-02）：管理系统公告发布、过期下线与预警/任务站内消息已读状态（P-01/P-18）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `notice_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 公告消息主键 |
| `notice_type` | VARCHAR(32) | NOT NULL | — | 消息类型 [system系统公告/business业务公告/risk风险消息/task任务消息] |
| `title` | VARCHAR(128) | NOT NULL | — | 标题 |
| `content` | TEXT | NOT NULL | — | 正文内容 |
| `target_scope` | VARCHAR(16) | NOT NULL DEFAULT 'all' | — | 接收范围 [all全体/dept部门/user指定用户] |
| `target_dept_id` | BIGINT | DEFAULT NULL | FK | 接收部门ID [关联 org_department] |
| `target_user_id` | BIGINT | DEFAULT NULL | FK | 接收人ID [关联 sys_user] |
| `valid_from` | DATE | DEFAULT NULL | — | 生效开始日期 |
| `valid_to` | DATE | DEFAULT NULL | — | 失效日期(过期下线) |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 发布状态 [0 草稿，1 已发布，2 已下线] |
| `is_read` | SMALLINT | NOT NULL DEFAULT 0 | — | 已读状态 [0 未读，1 已读] |
| `publisher_id` | BIGINT | DEFAULT NULL | FK | 发布人ID [关联 sys_user] |
| `published_at` | TIMESTAMP | DEFAULT NULL | — | 发布时间 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |

#### 4.5.33 系统运行参数配置表（sys_param）

系统运行参数配置表（FR-M10-03）：外置抽取频率、缺失率阈值、风险评分权重与归档保留周期（P-15）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `param_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 参数主键 |
| `param_code` | VARCHAR(64) | NOT NULL | UQ | 参数编码 [如 quality.missing_threshold] |
| `param_name` | VARCHAR(64) | NOT NULL | — | 参数名称 |
| `param_value` | VARCHAR(255) | NOT NULL | — | 参数值 |
| `value_range` | VARCHAR(128) | — | — | 合法取值范围 [保存前校验范围] |
| `unit` | VARCHAR(16) | — | — | 单位 [% / 天 / cron] |
| `description` | VARCHAR(255) | — | — | 参数说明 |
| `updated_by` | BIGINT | DEFAULT NULL | FK | 最近修改人ID [变更记入 sys_audit_log] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.34 统一数据字典表（sys_dict_item）

统一数据字典表（FR-M10-04）：维护科目分类、行业分类、指标类型与用户状态等枚举，被引用项仅停用不物理删除（P-16）

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `dict_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 字典主键 |
| `dict_type` | VARCHAR(32) | NOT NULL | UQ | 字典类型 [account_cat/industry/ind_type/user_status] |
| `item_code` | VARCHAR(32) | NOT NULL | UQ | 字典项编码 [同类型唯一] |
| `item_name` | VARCHAR(64) | NOT NULL | — | 字典项名称 |
| `sort_order` | INTEGER | NOT NULL DEFAULT 10 | — | 排序值 |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 状态 [1 启用，0 停用（停用项不出现在新表单）] |
| `remark` | VARCHAR(255) | — | — | 备注说明 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |
| `updated_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 更新时间 |

#### 4.5.35 用户数据范围授权表（sys_user_scope）

用户数据范围授权表（FR-M1-02,FR-M1-05）：维护用户对多上市公司主体、部门、科目及指标的数据访问范围

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `scope_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 授权范围主键 |
| `user_id` | BIGINT | NOT NULL | UQ/FK | 用户ID [关联 sys_user] |
| `company_id` | BIGINT | NOT NULL | UQ/FK | 授权上市公司ID [关联 fin_company] |
| `dept_id` | BIGINT | DEFAULT NULL | FK | 归属部门ID [关联 org_department] |
| `account_scope` | VARCHAR(255) | DEFAULT '*' | — | 科目可见范围 [* 全量 / EXTERNAL 仅对外披露] |
| `indicator_scope` | VARCHAR(255) | DEFAULT '*' | — | 指标可见范围 [* 全量 / EXTERNAL 仅对外可见] |
| `status` | SMALLINT | NOT NULL DEFAULT 1 | — | 授权状态 [1 有效，0 停用] |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 创建时间 |

#### 4.5.36 公告消息已读记录表（sys_announcement_read）

公告消息已读记录表（FR-M10-02）：记录用户对系统公告与预警/任务站内消息的已读状态

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `read_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 已读记录主键 |
| `notice_id` | BIGINT | NOT NULL | UQ/FK | 公告消息ID [关联 sys_announcement] |
| `user_id` | BIGINT | NOT NULL | UQ/FK | 已读用户ID [关联 sys_user] |
| `read_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 已读时间 |

#### 4.5.37 原始数据归档元数据表（etl_archive_file）

原始数据归档元数据表（FR-M2-05）：记录公开财报采集与文件上传批次的原始归档文件摘要与保留期限

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `archive_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 归档文件主键 |
| `batch_id` | BIGINT | NOT NULL | FK | 所属抽取批次ID [关联 etl_batch] |
| `file_name` | VARCHAR(255) | NOT NULL | — | 归档文件名 |
| `storage_key` | VARCHAR(255) | NOT NULL | — | 归档存储相对键 |
| `file_hash` | VARCHAR(128) | NOT NULL | — | 内容摘要哈希(SHA-256) |
| `row_count` | INTEGER | NOT NULL DEFAULT 0 | — | 归档原始记录行数 |
| `retain_until` | DATE | DEFAULT NULL | — | 只读保留截止日期 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 归档创建时间 |

#### 4.5.38 工作流运行实例表（agent_workflow_run）

工作流运行实例表（FR-M3-02,FR-M3-04）：记录多智能体DAG每次试运行/正式执行的拓扑快照与执行模式

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `run_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 工作流运行实例主键 |
| `run_no` | VARCHAR(64) | NOT NULL | UQ | 运行实例流水号 [全局唯一] |
| `workflow_id` | BIGINT | NOT NULL | FK | 工作流ID [关联 agent_workflow] |
| `is_dry_run` | SMALLINT | NOT NULL DEFAULT 0 | — | 是否试运行 [1 试运行，0 正式执行] |
| `dag_snapshot` | JSONB | NOT NULL | — | 运行期DAG拓扑快照JSON |
| `status` | SMALLINT | NOT NULL DEFAULT 0 | — | 执行状态 [0 排队，1 运行，2 成功，3 失败] |
| `exec_mode` | VARCHAR(16) | NOT NULL DEFAULT 'llm' | — | 执行模式 [llm/backup/rule_engine] |
| `operator_id` | BIGINT | DEFAULT NULL | FK | 触发人ID [关联 sys_user] |
| `started_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 开始时间 |
| `finished_at` | TIMESTAMP | DEFAULT NULL | — | 完成时间 |

#### 4.5.39 风险预警处置事件表（risk_alert_event）

风险预警处置事件表（FR-M6-05）：记录多上市公司风险预警触发、指派、升级与闭环处置的全链路时间线

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `event_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 预警事件主键 |
| `alert_id` | BIGINT | NOT NULL | FK | 预警记录ID [关联 risk_alert] |
| `action` | VARCHAR(32) | NOT NULL | — | 事件动作 [trigger/assign/escalate/close] |
| `actor_id` | BIGINT | DEFAULT NULL | FK | 操作人ID [关联 sys_user] |
| `from_status` | SMALLINT | DEFAULT NULL | — | 变更前状态 |
| `to_status` | SMALLINT | DEFAULT NULL | — | 变更后状态 |
| `note` | VARCHAR(512) | — | — | 处置或升级说明 |
| `created_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 事件时间 |

#### 4.5.40 监管披露完整性核查表（peer_disclosure_check）

监管披露完整性核查表（FR-M8-05）：记录上市公司法定报告期公开披露项完整性检查结果与缺口等级

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `check_id` | BIGINT | GENERATED BY DEFAULT AS IDENTITY NOT NULL | PK | 核查记录主键 |
| `company_id` | BIGINT | NOT NULL | FK | 上市公司ID [关联 fin_company] |
| `period` | VARCHAR(16) | NOT NULL | — | 法定报告期 [如 2025-12 / 2026-09] |
| `item_code` | VARCHAR(32) | NOT NULL | — | 披露核查项编码 |
| `item_name` | VARCHAR(128) | NOT NULL | — | 披露核查项名称 |
| `is_available` | SMALLINT | NOT NULL DEFAULT 1 | — | 是否具备公开披露数据 [1 具备，0 缺失] |
| `gap_level` | VARCHAR(16) | NOT NULL DEFAULT 'none' | — | 缺口等级 [none/warning/major] |
| `evidence` | VARCHAR(512) | — | — | 核查依据与公开报表溯源说明 |
| `rule_version` | VARCHAR(32) | NOT NULL DEFAULT 'D-01-V1.0' | — | 核查规则版本 [默认 D-01-V2.0] |
| `checked_at` | TIMESTAMP | NOT NULL DEFAULT CURRENT_TIMESTAMP | — | 核查时间 |

#### 4.5.41 运行时状态辅助表（fas_runtime_state）

应用初始化自动创建，无业务外键，承载一次性验证码、会话心跳、幂等记录、知识库分块索引与报表口径签名。

| 字段 | 类型 | 约束 | 键 | 说明 |
| --- | --- | --- | --- | --- |
| `kind` | VARCHAR(40) | NOT NULL | PK | 命名空间 |
| `key` | VARCHAR(180) | NOT NULL | PK | 业务身份键 |
| `value` | JSON | NOT NULL | — | 结构化运行时载荷 |

### 4.6 核心状态机、索引与一致性保障

- **CR-01 报表多版本状态机**：公开同步/上传候选（`is_active=0`）→ 人工复核（`is_reviewed=1`）→ 三表勾稽校验（`is_reconciled=1` + 口径签名）→ 唯一生效激活（`uq_stmt_header_one_active` 部分唯一索引兜底，旧版置 `archived` 只读）。

- **M9 报告审核发布状态机**：`0 草稿` / `4 退回` → `submit` → `1 待审核` → `approve` → `2 已审核` → `publish` → `3 已发布（永久只读）`；`1 待审核` → `reject（意见必填）` → `4 退回`。

- **M6 多公司预警闭环状态机**：`0 待处理` → `assign（CFO指派）` → `1 处理中` → `close（CFO或责任人且原因必填）` → `2 已闭环`。

### 4.7 建库建表 SQL 交付物

完整 V2.0 建表 DDL 与干净基础元数据脚本交付于：

- `docs/db_design/sql/ai_fas_pg14.sql`（PostgreSQL 14 正式基准，40 表 + 完整中文注释 + 部分唯一索引）

- `docs/db_design/sql/ai_fas_mysql.sql / ai_fas_mysql_full.sql`（MySQL 8.0/5.7 InnoDB/utf8mb4，40 表）

- `docs/db_design/sql/ai_fas_sqlite.sql`（SQLite 3 本地交付建表脚本；另附全量业务导出 `docs/db_design/sql/ai_fas_mysql_full.sql`，已验证零错误执行通过 `integrity_check` 与 `foreign_key_check`）

- `docs/db_design/ai_fas_db_v2.xlsx`（41 页完整数据表结构说明书，含 `目录索引` + 40 张表 15 列规范字典）

## 5 接口设计

### 5.1 全局变量与系统约定

| 常量/配置 | 取值 | 说明 |
| --- | --- | --- |
| `DATABASE_URL` | 默认 `docs/db_design/db/ai_fas.db`，可切换 PostgreSQL 14 | 双引擎持久化切换（`backend/app/core/config.py`） |
| `JWT_SECRET` | 环境变量配置（未配启动生成） | HS256 令牌签名密钥，多进程部署须统一配置 |
| `CREDENTIAL_SECRET` | 环境变量 Fernet 密钥 | 数据源令牌与大模型 API Key 加密密钥 |
| `OUTBOUND_HOSTS` | 允许出站主机白名单 | 包含 `datacenter.eastmoney.com` 等公开财报数据源域名 |
| `DEMO_CAPTCHA` | `1`（演示支持 `1024`）/ `0`（随机 4 位） | 验证码模式控制，消费一次即失效 |
| `idle_seconds / token_seconds` | `1800s / 28800s` | 空闲 30 分钟超时 / 绝对 8 小时会话时效 |
| 登录失败锁定 | 连续 5 次锁定 15 分钟 | 命中返回 HTTP 429 并独立事务持久化失败计数 |
| 统一响应码 | `200`；失败 `400/401/403/404/409/422/429/500` | HTTP 状态码与 `Envelope.code` 严格一致，附 `X-Request-Id` |
| 勾稽容限 | `Decimal('0.01')` 万元 | 三大合并报表恒等校验允许四舍五入尾差上限 |
| 缺失值约定 | JSON `null` / 前端展示 `—` | 严禁以 `0` 替代缺失财务科目或零分母比率 |
| 法定报告期基准 | `2022-12, 2023-12, 2024-12, 2025-12 (FY)` + `2025-09, 2026-09 (Q3)` | 同比/增长率严格按同类型报告期对齐 |

### 5.2 模块间接口函数设计（全量 103 个 `/api/v1` 端点）

#### 5.2.1 M1 用户、多公司档案与权限管理

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `captcha` | `api/administration.py` | `GET /api/v1/auth/captcha` | 公开 | 无 | Envelope<{captcha_id, code_preview, expires_in}> | 生成120秒有效验证码并写入运行时状态。 演示模式DEMO_CAPTCHA=1支持1024；一次消费不可复用。 |
| `login` | `api/administration.py` | `POST /api/v1/auth/login` | 公开 | {username, password, captcha_id, captcha_code} | Envelope<{access_token, token_type, expires_in, user}> | 独立事务消费验证码并校验BCrypt密码签发JWT，user携带已授权5家公司company_ids。 连续5次失败锁定15分钟返回429；停用账号返回403。 |
| `register` | `api/administration.py` | `POST /api/v1/auth/register` | 公开 | {username, email?, real_name?, password, confirm_password, captcha_id, captcha_code} | Envelope<{user_id, username, role_code}> | 公开注册新账号，默认analyst角色并校验唯一性。 新注册用户须由管理员配置sys_user_scope后访问敏感配置。 |
| `logout` | `api/administration.py` | `POST /api/v1/auth/logout` | 已登录五角色 | 无 | Envelope<null> | 递增sys_user.token_version使现有JWT立即失效并记录注销审计。 注销后旧Token再访问统一返回401。 |
| `reset_password` | `api/administration.py` | `POST /api/v1/auth/reset-password` | 公开 | {email} | Envelope<{sent, note}> | 校验邮箱格式并返回人工/管理员密码重置指引。 教学实训环境不外发外部SMTP重置邮件。 |
| `me` | `api/administration.py` | `GET /api/v1/auth/me` | 已登录五角色 | 无 | Envelope<UserProfile> | 实时查询用户最新角色权限矩阵与已授权多上市公司company_ids。 每次校验token_version与账号状态。 |
| `list_companies` | `api/administration.py` | `GET /api/v1/companies` | 公开(自选池)/已登录 | ?industry_code=&exchange=&is_watchlist=&keyword= | Envelope<CompanyItem[]> | [V2.0新增] 查询真实上市公司档案列表，含交易所、板块、行业、自选标识、主数据源与最新报告期。 未登录返回is_watchlist=1公开基础档案；已登录按sys_user_scope过滤。 |
| `create_company` | `api/administration.py` | `POST /api/v1/companies` | admin/cfo | {company_code, company_name, stock_code, exchange, industry_code, industry_name, market_segment, is_watchlist?, data_provider?, company_profile?, auto_init_source?} | Envelope<CompanyItem> | [V2.0新增] 新增上市公司档案，可选自动初始化东方财富F10数据源及全角色授权范围。 company_code或stock_code冲突返回409；默认is_demo=0。 |
| `update_company` | `api/administration.py` | `PUT /api/v1/companies/{company_id}` | admin/cfo | {company_name?, industry_code?, industry_name?, market_segment?, is_watchlist?, data_provider?, company_profile?, status?} | Envelope<CompanyItem> | [V2.0新增] 更新上市公司基础档案、自选大盘监控状态与主数据源配置。 目标公司不存在返回404；变更记录审计日志前后值。 |
| `users` | `api/administration.py` | `GET /api/v1/users` | admin/cfo/auditor | ?dept_id=&keyword=&page=&page_size= | Envelope<Page<UserItem>> | 分页检索用户目录，自动剔除密码哈希与盐值。 单页上限100条。 |
| `add_user` | `api/administration.py` | `POST /api/v1/users` | admin | {username, real_name, email?, role_code, dept_id, job_title?, password?} | Envelope<UserItem> | 新增系统用户并使用BCrypt加盐存储密码。 用户名或邮箱重复返回409。 |
| `import_users` | `api/administration.py` | `POST /api/v1/users/import` | admin | {rows: [...]} | Envelope<{created_count, skipped}> | 批量导入用户，逐行校验部门与角色编码。 错误行记入skipped不中断有效行入库。 |
| `user_status` | `api/administration.py` | `PUT /api/v1/users/{id}/status` | admin | {status: 1/0} | Envelope<{user_id, status}> | 启用或停用账号，停用同步递增token_version踢线。 目标不存在返回404。 |
| `user_role` | `api/administration.py` | `PUT /api/v1/users/{id}/role` | admin | {role_code, company_ids?: number[]} | Envelope<{user_id, role_code, company_ids}> | 变更角色并同步更新sys_user_scope多公司授权记录。 不存在的company_id返回400；变更后旧JWT失效。 |
| `departments` | `api/administration.py` | `GET /api/v1/departments` | 已登录五角色 | 无 | Envelope<DeptItem[]> | 查询部门树与层级目录。 供用户归属与数据隔离筛选使用。 |
| `add_department` | `api/administration.py` | `POST /api/v1/departments` | admin | {dept_code, dept_name, parent_id?, level?} | Envelope<DeptItem> | 新增部门节点并校验dept_code唯一性。 编码冲突返回409。 |
| `department_status` | `api/administration.py` | `PUT /api/v1/departments/{id}/status` | admin | {status} | Envelope<DeptItem> | 启用或停用部门节点。 存在在职用户时拦截返回400。 |
| `roles` | `api/administration.py` | `GET /api/v1/roles` | admin/cfo/auditor | 无 | Envelope<RoleItem[]> | 返回系统五类固定角色与功能权限矩阵。 用于权限审计与配置。 |
| `role_permissions` | `api/administration.py` | `PUT /api/v1/roles/{role_code}` | admin | {permissions: object} | Envelope<RoleItem> | 更新角色功能权限矩阵并写入变更前后值审计。 非法结构返回422。 |
| `permissions` | `api/administration.py` | `GET /api/v1/data-permissions` | admin/auditor | ?role_code= | Envelope<DataPermItem[]> | 查询数据源访问与字段脱敏策略清单。 仅治理与审计角色可读。 |
| `add_permission` | `api/administration.py` | `POST /api/v1/data-permissions` | admin | {role_code, company_id, source_id?, dept_id?, field_name, mask_rule, access_scope} | Envelope<DataPermPreview> | 保存脱敏策略并返回脱敏前后预览示例。 保存后实时作用于后续接口响应。 |
| `audit_logs` | `api/administration.py` | `GET /api/v1/audit-logs` | admin/cfo/auditor | ?operator=&module_code=&start_at=&end_at=&page=&page_size= | Envelope<Page<AuditLog>> | 分页查询操作审计日志，含智能体提示词摘要与变更前后值。 审计表只增不改不删。 |
| `export_audit` | `api/administration.py` | `GET /api/v1/audit-logs/export` | admin/auditor | 同audit_logs筛选参数 | Envelope<{filename, content}> | 导出审计证据（CSV/TXT）。 导出操作自身再次写入审计日志。 |

#### 5.2.2 M2 公开财报数据采集与质量管理

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `list_sources` | `api/sources.py` | `GET /api/v1/data-sources` | admin/analyst/auditor | ?company_id=&source_type= | Envelope<SourceItem[]> | 查询各上市公司公开财报数据源与文件上传源配置，敏感凭证自动掩码。 按用户授权company_ids过滤。 |
| `save_source` | `api/sources.py` | `POST /api/v1/data-sources` | admin | {source_code, source_name, source_type, company_id, endpoint, token?, ...} | Envelope<SourceItem> | 新增或更新public_api/file数据源配置，校验主机白名单与唯一编码。 非空凭证经Fernet加密存储。 |
| `test_source` | `api/sources.py` | `POST /api/v1/data-sources/{id}/test` | admin | 无 | Envelope<{connected, latency_ms, message}> | 通过adapters/outbound执行受控连通性探测。 受OUTBOUND_HOSTS白名单限制。 |
| `extract` | `api/sources.py` | `POST /api/v1/data-sources/{id}/extract` | admin/analyst | {idempotency_key?} | Envelope<BatchResult> | 对指定数据源执行单次幂等抽取、清洗与质量评分。 重复idempotency_key幂等返回不重复建批。 |
| `sync_public` | `api/sources.py` | `POST /api/v1/data-sources/sync-public` | admin/analyst/cfo | {company_ids?, periods?, provider?, auto_reconcile?, auto_calc_indicators?, idempotency_key?} | Envelope<PublicSyncResult> | [V2.0新增] 一键从东方财富F10公开接口拉取指定多公司与法定报告期三大合并报表，写入溯源字段并可选自动勾稽与重算14项指标。 单公司锁+幂等保护；拉取原始JSON同步归档etl_archive_file。 |
| `schedule` | `api/sources.py` | `PUT /api/v1/data-sources/{id}/schedule` | admin | {extract_freq, retry_times, retry_interval_sec} | Envelope<SourceScheduleOut> | 保存公开财报定期巡检Cron表达式与重试策略。 ETL_SCHEDULER_SECONDS>0时启用后台调度。 |
| `batches` | `api/sources.py` | `GET /api/v1/etl-batches` | admin/analyst/auditor/cfo | ?source_id=&page=&page_size= | Envelope<Page<BatchItem>> | 分页查询采集与同步批次、缺失率、质量评分及阻断状态。 阻断批次会拦截下游指标重算。 |
| `validate` | `api/sources.py` | `POST /api/v1/etl-batches/{id}/validate` | admin/analyst | 无 | Envelope<BatchValidation> | 重扫归档报文重新校验质量评分并更新阻断标志。 质量问题解决后调用本接口解除阻断。 |
| `issues` | `api/sources.py` | `GET /api/v1/quality-issues` | admin/analyst/auditor | ?batch_id=&handle_status= | Envelope<QualityIssue[]> | 查询质量异常行与原始报文快照。 原始报文经脱敏后返回。 |
| `resolve` | `api/sources.py` | `POST /api/v1/quality-issues/{id}/resolve` | admin/analyst | {handle_status, note?} | Envelope<QualityIssueResolved> | 人工修正或忽略异常并自动联动重算所属批次评分。 不存在的问题返回404。 |
| `archives` | `api/sources.py` | `GET /api/v1/archives` | admin/analyst/auditor | ?batch_no= | Envelope<ArchiveLineage> | 只读查询原始公开财报归档清单、SHA-256摘要及上下游血缘。 历史归档禁止普通用户删除或修改。 |

#### 5.2.3 M3 AI智能体管理与编排

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `agents` | `api/agents.py` | `GET /api/v1/agents` | admin/analyst/cfo/auditor | ?agent_type= | Envelope<AgentItem[]> | 查询五类智能体目录、工具白名单、绑定模型与知识库。 按类型筛选。 |
| `save_agent` | `api/agents.py` | `POST /api/v1/agents` | admin | {agent_code, agent_name, agent_type, llm_id, tools, prompt_tpl, kb_id?, timeout_ms?} | Envelope<AgentItem> | 注册或更新智能体配置并校验工具白名单与外键有效性。 agent_code全局唯一。 |
| `status` | `api/agents.py` | `PUT /api/v1/agents/{id}/status` | admin | {status} | Envelope<AgentItem> | 启停智能体。 同类型最后一个启用智能体禁止停用（返回400）。 |
| `prompt` | `api/agents.py` | `PUT /api/v1/agents/{id}/prompt` | admin | {prompt_tpl, prompt_version} | Envelope<AgentItem> | 更新提示词并在运行时表与审计日志保留前后版本。 供负反馈追溯。 |
| `knowledge` | `api/agents.py` | `GET /api/v1/knowledge-bases` | admin/analyst | 无 | Envelope<KnowledgeBase[]> | 查询CAS会计准则与披露规范知识库列表。 含index_status与Top-K。 |
| `save_knowledge` | `api/agents.py` | `POST /api/v1/knowledge-bases` | admin | {kb_code, kb_name, doc_title, doc_file_name?, doc_content, top_k} | Envelope<KnowledgeBase> | 新增或更新知识文档。 kb_code重复返回409。 |
| `reindex` | `api/agents.py` | `POST /api/v1/knowledge-bases/{id}/reindex` | admin | 无 | Envelope<{kb_id, index_status, indexed_at}> | 对知识文档分块重建运行时检索索引并置为生效。 立即生效于M7问答RAG检索。 |
| `models` | `api/agents.py` | `GET /api/v1/llm-configs` | admin/analyst | 无 | Envelope<LlmConfig[]> | 查询大模型主备配置列表，API密钥脱敏返回。 绝不返回明文api_key。 |
| `save_model` | `api/agents.py` | `POST /api/v1/llm-configs` | admin | {provider_code, provider_name, model_name, api_endpoint?, api_key?, is_primary, fallback_llm_id?, timeout_ms} | Envelope<LlmConfig> | 保存模型配置并加密存储密钥。 检测fallback自引用或环路返回400/409。 |
| `test_fallback` | `api/agents.py` | `POST /api/v1/llm-configs/test-fallback` | admin/analyst | {simulate_primary_fail?, simulate_all_fail?} | Envelope<FallbackResult> | 演练主模型超时切换备用模型及全失败降级rule_engine。 返回逐级步骤与最终exec_mode。 |
| `workflows` | `api/agents.py` | `GET /api/v1/workflows` | analyst/admin/cfo | 无 | Envelope<WorkflowItem[]> | 查询多智能体编排工作流定义列表。 含无环校验状态与revision。 |
| `save_workflow` | `api/agents.py` | `POST /api/v1/workflows` | admin/analyst | {workflow_code, workflow_name, trigger_mode, dag_nodes, dag_edges, revision?} | Envelope<WorkflowItem> | 校验DAG无环与节点依赖合法性后保存工作流。 存在环路或非法节点返回400。 |
| `run_workflow` | `api/agents.py` | `POST /api/v1/workflows/{id}/runs` | admin/analyst | {is_dry_run, company_id?, company_ids?, period?} | Envelope<WorkflowRunOut> | 按拓扑顺序执行或试运行工作流，支持单公司或多公司列表批量分析。 生成agent_workflow_run与逐节点agent_task。 |
| `tasks` | `api/agents.py` | `GET /api/v1/agent-tasks` | analyst/admin/auditor | ?status=&workflow_id=&page=&page_size= | Envelope<Page<AgentTask>> | 分页查询智能体任务日志与trace_log回放证据。 含actual_model与exec_mode。 |

#### 5.2.4 M4 财务报表智能解析与CR-01版本口径

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `templates` | `api/statements.py` | `GET /api/v1/statement-templates` | analyst/admin/cfo | 无 | Envelope<StmtTemplate[]> | 查询三大报表CAS标准模板与导入模板清单。 含适用报表类型与版本。 |
| `mappings` | `api/statements.py` | `GET /api/v1/account-mappings` | analyst/admin | ?template_id= | Envelope<AccountMapping[]> | 查询模板源科目名到38个标准科目的映射规则。 按模板过滤。 |
| `add_mapping` | `api/statements.py` | `POST /api/v1/account-mappings` | analyst/admin | {template_id, source_account_name, std_code} | Envelope<AccountMapping> | 新增科目映射并校验标准科目冲突。 冲突返回409。 |
| `versions` | `api/statements.py` | `GET /api/v1/statement-versions` | analyst/cfo/auditor/ir | ?company_id=&period=&stmt_type=&report_type= | Envelope<StmtHeaderV2[]> | [V2.0升级] 按公司、法定报告期与报表类型查询多版本头，完整返回report_type、report_date、disclosure_date、accounting_standard、source_name、source_url。 未授权公司返回403。 |
| `detail` | `api/statements.py` | `GET /api/v1/statement-versions/{header_id}` | analyst/cfo/auditor/ir | 无 | Envelope<{header, lines}> | [V2.0升级] 返回指定版本完整溯源头信息与明细科目行。 缺失占位行自动还原为null。 |
| `diff` | `api/statements.py` | `GET /api/v1/statement-versions/diff` | analyst/cfo/auditor | ?left_header_id=&right_header_id= | Envelope<VersionDiff> | 对比同公司同期间两个版本各科目金额差异。 跨公司或跨期间对比返回400。 |
| `multi_period` | `api/statements.py` | `GET /api/v1/statement-versions/multi-period` | analyst/cfo/ir | ?company_id=&stmt_type=&periods=2022-12,2023-12,2024-12,2025-12 | Envelope<MultiPeriodStmt> | 跨多法定报告期对比生效报表金额并计算同比/变动率。 绝对波动>=20%自动标记alert_flag。 |
| `precheck` | `api/statements.py` | `POST /api/v1/statement-versions/precheck` | analyst | {company_id, stmt_type, period} | Envelope<{exists, existing_versions}> | 上传前检查同公司同期间是否已存在版本（CR-01）。 仅提示不加锁，不替代上传时并发校验。 |
| `upload` | `api/statements.py` | `POST /api/v1/statement-versions/upload` | analyst | multipart/form-data: file, company_id, stmt_type, period, report_type?, template_id, confirm_new_version | Envelope<UploadResult> | 解析CSV/XLSX/文本PDF创建候选版本并标注低置信度行。 已存在且confirm_new_version=false返回409。 |
| `correct` | `api/statements.py` | `PUT /api/v1/statement-versions/{header_id}/lines/{stmt_id}` | analyst | {amount, revision} | Envelope<LineCorrected> | 修正候选版本金额并重置is_reviewed/is_reconciled。 已生效或历史版本只读拒绝（400）。 |
| `review` | `api/statements.py` | `POST /api/v1/statement-versions/{header_id}/reviews` | analyst/cfo | {review_note, approved, revision} | Envelope<StmtHeaderV2> | 提交人工复核意见并递增revision。 激活前置条件之一。 |
| `reconcile` | `api/statements.py` | `POST /api/v1/statement-versions/{header_id}/reconcile` | analyst | {revision} | Envelope<ReconcileResult> | 执行表内资产=负债+权益及表间勾稽校验（容限0.01万元）。 生成口径签名并落库fin_reconciliation。 |
| `activate` | `api/statements.py` | `POST /api/v1/statement-versions/{header_id}/activate` | analyst/cfo | {revision, adjust_reason?} | Envelope<ActivationResult> | 在公司期间锁与uq_stmt_header_one_active保护下归档旧版并原子激活新版。 未复核/未勾稽返回400；revision冲突返回409。 |

#### 5.2.5 M5 财务指标计算与比率分析

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `definitions` | `api/finance.py` | `GET /api/v1/indicator-definitions` | 已登录五角色 | ?category= | Envelope<IndicatorDef[]> | 查询14项标准财务指标定义、公式与引用标准科目。 支持按五大能力分类筛选。 |
| `save_definition` | `api/finance.py` | `POST /api/v1/indicator-definitions` | analyst/admin | {ind_code, ind_name, ind_category, formula_expr, formula_desc, unit, is_external_visible} | Envelope<IndicatorDef> | 新增或更新指标公式，通过AST白名单校验语法与科目合法性。 非法表达式或未知科目拦截返回400。 |
| `indicators` | `api/finance.py` | `GET /api/v1/indicators` | 已登录五角色 | ?company_id=&period=&category= | Envelope<IndicatorQueryOut> | [V2.0升级] 查询指定公司法定报告期指标值、计算过程、同口径同比（FY/Q3严格匹配）与行业均值。 IR角色仅返回is_external_visible=1指标；缺失返回null。 |
| `run_indicators` | `api/finance.py` | `POST /api/v1/indicator-runs` | analyst/cfo | {company_id, period} 或 {company_ids, period} | Envelope<IndicatorRunOut> | [V2.0升级] 基于生效法定报告期报表触发单公司或多公司指标重算并记录source_snapshot。 关联批次质量阻断或报表未勾稽返回400。 |

#### 5.2.6 M6 多公司智能预警与风险识别

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `rules` | `api/finance.py` | `GET /api/v1/alert-rules` | cfo/analyst/auditor/admin | 无 | Envelope<AlertRule[]> | 查询全部指标阈值与披露合规预警规则。 含规则来源、预警等级与默认责任人。 |
| `add_rule` | `api/finance.py` | `POST /api/v1/alert-rules` | cfo/admin | {rule_code, rule_name, rule_category, ind_code, condition_expr, alert_level, owner_id, rule_source} | Envelope<AlertRule> | 新增预警规则并校验条件表达式及编码唯一性。 rule_code重复返回409。 |
| `evaluate` | `api/finance.py` | `POST /api/v1/alerts/evaluate` | analyst/cfo | {company_id?, company_ids?, period} | Envelope<AlertEvalOut> | [V2.0升级] 对单公司或全部自选上市公司运行规则扫描，去重生成/合并预警。 不传company_id时默认扫描当前用户授权的全部自选池公司。 |
| `alerts` | `api/finance.py` | `GET /api/v1/alerts` | cfo/analyst/auditor | ?company_id=&status=&alert_level=&period=&page=&page_size= | Envelope<AlertOverviewPage> | [V2.0升级] 查询单公司或全公司预警总览列表、处置时间线及按公司汇总统计。 不传company_id返回全公司预警大盘。 |
| `assign` | `api/finance.py` | `POST /api/v1/alerts/{id}/assign` | cfo | {owner_id, note?} | Envelope<AlertItem> | 由CFO指派处置责任人并触发站内通知。 仅CFO可操作；写risk_alert_event。 |
| `close` | `api/finance.py` | `POST /api/v1/alerts/{id}/close` | analyst/cfo | {handle_note} | Envelope<AlertItem> | 关闭预警并记录闭环原因。 仅CFO或当前责任人可关闭；handle_note为空返回400。 |
| `risk_scores` | `api/finance.py` | `GET /api/v1/risk-scores` | cfo/analyst/auditor | ?company_id=&period= | Envelope<RiskScoreOut> | [V2.0升级] 查询单公司风险评分拆解，默认五维20/25/15/15/25并保留2位小数及formula_trace；支持在P-15自定义5维度权重合计100；admin无此接口与评分区权限（仅管预警规则）。 |

#### 5.2.7 M7 单/多公司智能财务问答与对话分析

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `sessions` | `api/intelligence.py` | `GET /api/v1/qa-sessions` | 已登录五角色 | ?scope_type= | Envelope<QaSession[]> | 查询当前用户历史单/多公司问答会话列表。 严格按user_id隔离。 |
| `create_session` | `api/intelligence.py` | `POST /api/v1/qa-sessions` | 已登录五角色 | {company_id, scope_type?: 'single'/'multi', company_ids?: number[], period, title?} | Envelope<QaSession> | [V2.0升级] 新建单公司或多公司对比问答会话，持久化scope_type与company_ids_json。 逐一校验授权范围，越权返回403。 |
| `messages` | `api/intelligence.py` | `GET /api/v1/qa-sessions/{id}/messages` | 已登录五角色 | 无 | Envelope<QaMessage[]> | 查询会话消息、跨公司图表数据、citations溯源与calc_process。 仅本人或有范围权限的auditor可读。 |
| `send_message` | `api/intelligence.py` | `POST /api/v1/qa-sessions/{id}/messages` | 已登录五角色 | {question_text, scope_type?, company_ids?, idempotency_key?, simulate_offline?} | Envelope<QaAnswerOut> | [V2.0升级] 提交单/多公司财务提问，返回文字解读、横向对比chart_data与逐公司公开报表引用。 拦截SQL/写操作返回403；附固定免责声明。 |
| `feedback` | `api/intelligence.py` | `POST /api/v1/qa-messages/{msg_id}/feedback` | 已登录五角色 | {feedback_score, feedback_note?} | Envelope<QaMessage> | 提交问答满意度反馈并关联agent_version与task_id。 同步写入审计日志。 |

#### 5.2.8 M8 跨公司横向对比与行业对标分析

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `comparisons` | `api/intelligence.py` | `GET /api/v1/comparisons` | 公开(自选池)/已登录 | ?company_ids=1,2,3,4,5&periods=2024-12,2025-12&indicators=...&accounts=... | Envelope<ComparisonMatrix> | [V2.0新增] 跨公司横向对比核心接口，返回多公司指标矩阵、科目规模对比、自动排名、多期趋势序列与数据来源清单。 支持自由勾选2~N家公司；缺失值保持null不以0替代。 |
| `peers` | `api/intelligence.py` | `GET /api/v1/peers` | ir/cfo/analyst/auditor | ?industry_code=&audit_status= | Envelope<PeerCompany[]> | 查询真实同业对标样本库。 按行业与审核状态筛选。 |
| `add_peer` | `api/intelligence.py` | `POST /api/v1/peers` | ir/analyst | {company_code, company_name, industry_code, fin_summary?, valuation_pe?, valuation_pb?, source} | Envelope<PeerCompany> | 新增对标企业样本，默认audit_status=0待审核。 company_code冲突返回409。 |
| `approve_peer` | `api/intelligence.py` | `POST /api/v1/peers/{id}/approve` | cfo | {approved: bool} | Envelope<PeerCompany> | CFO审批对标样本准入。 仅审核通过样本参与peer_avg计算。 |
| `benchmarks` | `api/intelligence.py` | `GET /api/v1/benchmarks` | ir/cfo/analyst | ?company_id=&period=&industry_code= | Envelope<BenchmarkOut> | 对比指定上市公司生效指标与已审核同业均值及估值。 标注30天估值时效。 |
| `disclosure_checks` | `api/intelligence.py` | `GET /api/v1/disclosure-checks` | ir/cfo/auditor | ?company_id=&period= | Envelope<{items, gap_count}> | 查询监管披露完整性检查项与缺口统计。 按公司和法定报告期过滤。 |
| `run_disclosure` | `api/intelligence.py` | `POST /api/v1/disclosure-checks/run` | ir/cfo | {company_id, period} | Envelope<DisclosureRunOut> | 基于生效报表重新运行披露完整性核查（D-01-V2.0）。 更新peer_disclosure_check。 |

#### 5.2.9 M9 单/多公司智能报告生成与审核流

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `templates` | `api/intelligence.py` | `GET /api/v1/report-templates` | 已登录五角色 | 无 | Envelope<ReportTemplate[]> | 查询报告模板，IR角色自动隐藏内部口径模板。 含单公司与多公司对比模板。 |
| `add_template` | `api/intelligence.py` | `POST /api/v1/report-templates` | admin/cfo/ir | {template_code, template_name, template_type, sections_config, is_external_caliber} | Envelope<ReportTemplate> | 新增报告模板。 编码或名称重复返回409。 |
| `reports` | `api/intelligence.py` | `GET /api/v1/reports` | 已登录五角色 | ?report_type=&scope_type=&status= | Envelope<ReportDoc[]> | 查询单/多公司报告清单及审核链记录。 IR角色仅可见外部口径报告。 |
| `generate_report` | `api/intelligence.py` | `POST /api/v1/reports/generate` | analyst/ir/cfo | {company_id, scope_type?, company_ids?, report_type, period, template_id, title?, scope_desc?} | Envelope<ReportDoc> | [V2.0升级] 支持单公司或多公司（scope_type='multi'）横向对比研报草稿生成，自动汇总各公司公开披露引用。 IR报告自动脱敏并加注合规水印。 |
| `submit_report` | `api/intelligence.py` | `POST /api/v1/reports/{id}/submit` | analyst/ir | {revision} | Envelope<ReportDoc> | 将草稿或退回报告提交CFO审核。 revision冲突返回409。 |
| `approve_report` | `api/intelligence.py` | `POST /api/v1/reports/{id}/approve` | cfo | {review_note?, revision} | Envelope<ReportDoc> | CFO审批通过报告。 仅CFO可调用；写report_review_log。 |
| `reject_report` | `api/intelligence.py` | `POST /api/v1/reports/{id}/reject` | cfo | {review_note, revision} | Envelope<ReportDoc> | CFO退回待审核报告要求修订。 review_note必填否则返回400。 |
| `publish_report` | `api/intelligence.py` | `POST /api/v1/reports/{id}/publish` | cfo | {revision} | Envelope<ReportDoc> | CFO正式发布已审核报告，发布后永久只读。 同步写入操作审计日志。 |
| `export_report` | `api/intelligence.py` | `GET /api/v1/reports/{id}/export` | 已登录五角色 | 无 | Envelope<{filename, content}> | 导出报告Markdown文本与标准文件名。 按角色口径执行脱敏过滤。 |

#### 5.2.10 M10 多公司总览大盘、驾驶舱与系统参数

| 函数名 | 文件名 | 接口路径 | 权限 | 请求参数 | 返回值 | 功能说明与注意事项 |
| --- | --- | --- | --- | --- | --- | --- |
| `overview` | `api/portal.py` | `GET /api/v1/overview` | 公开(自选池)/已登录 | ?period=&report_type=&industry_code=&only_watchlist=true | Envelope<MultiCompanyOverview> | [V2.0新增] 多上市公司财务报表总览大盘核心接口，汇总自选池全部真实公司核心规模、关键比率、风险概况、行业分布与公开披露日期。 默认展示最新有效法定报告期（如2025-12），支持切换全部6个法定报告期。 |
| `dashboard` | `api/portal.py` | `GET /api/v1/dashboard` | 公开(自选公司)/已登录 | ?company_id=&period= | Envelope<CompanyDashboardV2> | [V2.0升级] 单公司财务驾驶舱，已移除is_demo限制，支持多真实上市公司下拉切换并返回公开财报溯源信息。 无数据期间返回has_data=false不报错。 |
| `announcements` | `api/portal.py` | `GET /api/v1/announcements` | 公开/已登录 | 无 | Envelope<AnnouncementItem[]> | 查询有效期内公告与个人预警/任务消息，附当前用户is_read状态。 按target_scope与有效期过滤。 |
| `publish` | `api/portal.py` | `POST /api/v1/announcements` | admin/cfo | {notice_type, title, content, target_scope, valid_from?, valid_to?} | Envelope<AnnouncementItem> | 发布全员或定向部门/用户公告。 目标部门或用户不存在返回400。 |
| `read_all` | `api/portal.py` | `POST /api/v1/notifications/read-all` | 已登录五角色 | 无 | Envelope<{marked_count}> | 将当前用户所有未读消息在sys_announcement_read中标记已读。 用户级独立隔离。 |
| `parameters` | `api/portal.py` | `GET /api/v1/parameters` | admin/cfo/auditor | 无 | Envelope<SysParam[]> | 查询系统运行参数清单。 仅治理与审计角色可读。 |
| `update_parameter` | `api/portal.py` | `PUT /api/v1/parameters/{param_code}` | admin/cfo | {param_value, change_reason} | Envelope<SysParam> | 校验区间与类型后更新系统参数并写前后值审计。 change_reason必填；越界返回400。 |
| `dictionaries` | `api/portal.py` | `GET /api/v1/dictionaries` | 已登录五角色 | ?dict_type=&only_active= | Envelope<DictItem[]> | 查询行业（5大真实行业）、科目大类、指标分类与报告期类型字典。 按sort_order升序返回。 |
| `save_dictionary` | `api/portal.py` | `POST /api/v1/dictionaries` | admin | {dict_type, item_code, item_name, sort_order, status, remark?} | Envelope<DictItem> | 新增或编辑字典项。 同类型编码或名称冲突返回409。 |
| `dictionary_status` | `api/portal.py` | `PUT /api/v1/dictionaries/{id}/status` | admin | {status} | Envelope<DictItem> | 启停字典项。 被公司/科目/指标引用时禁止停用（返回400）。 |
